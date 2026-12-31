--!strict

----------------------------------------------------------------------
-- charging_wall — Stone Wall in a duel, and unchanged outside one
----------------------------------------------------------------------
-- Real casts through `CastPipeline`, one arena each, all on one clock. The
-- caster faces away from the rival, so a wall that is not aimed fails.
--
--   duel      hits the rival for the plan's 25
--   dodged    the rival steps aside during the shake: nothing
--   covered   a cabinet stands between: nothing, and the cabinet is reported
--   broken    one rival Fireball during the stand ends it: nothing
--   ownshot   the caster's own Fireball does not: it still hits
--   boss      a plain Stone Wall: still standing, still in place, no harm
--   noslot    the same in an arena with no mode, as the hub is
--   duelput   put to one side by its caster: rises there, still hits
--   bossput   a plain Stone Wall put there: stands there, across their line
----------------------------------------------------------------------

local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")

local Arena = require(ReplicatedStorage.Shared.GameMode.Arena)
local DamageBasis = require(ReplicatedStorage.Shared.Health.DamageBasis)
local HealthConstants = require(ReplicatedStorage.Shared.Health.HealthConstants)
local SkillConstants = require(ReplicatedStorage.Shared.Skills.SkillConstants)
local SkillDelivery = require(ReplicatedStorage.Shared.Skills.SkillDelivery)
local SpellRegistry = require(ReplicatedStorage.Shared.SpellRegistry)
local CastPipeline = require(ServerScriptService.Server.SpellCast.CastPipeline)
local EnergyLedger = require(ServerScriptService.Server.Economy.EnergyLedger)

local worldImpactEvent = ReplicatedStorage.Shared.Skills.SkillEvents.WorldImpact :: BindableEvent

local ACTOR_ID = -2000031
local ORIGIN = Vector3.new(-600, 900, 0)
local LANE_STUDS = 80
local RIVAL_OFFSET = Vector3.new(0, 0, 40)
local COVER_OFFSET = Vector3.new(0, 1, 28)
local COVER_SIZE = Vector3.new(24, 8, 4)
local FLOOR_SIZE = Vector3.new(60, 1, 140)
local ROOT_HEIGHT = 3
-- Where a caster puts theirs, from their root: to one side, 12 studs off.
local SPOT = Vector3.new(7, -ROOT_HEIGHT, 9)
local SPOT_NEAR = 0.1
-- Off the lane: half the wall, a body and some.
local DODGE = Vector3.new(14, 0, 0)
local FULL_HEALTH = 100
local EXPECTED_DAMAGE = 25
local TOLERANCE = 0.01
local SETTLE_SEC = 0.2
-- Risen, not yet shaking.
local STANDING_SEC = 1.2
-- Past the lock, before the launch.
local SHAKING_SEC = 2.3
-- Past a full-reach charge (4.35 s) and short of a plain wall's 6 s.
local AFTER_SEC = 4.8

type Lane = {
	name: string, mode: string?, damage: number,
	caster: Model, rival: Model, humanoid: Humanoid, cover: Part?, slab: BasePart?,
	stoodAt: Vector3?,
}

type Ctx = { made: { Instance }, connections: { RBXScriptConnection }, problems: { string } }

return {
	name = "charging_wall",

	setup = function(ctx: Ctx)
		ctx.made = {}
		ctx.connections = {}
		ctx.problems = {}
	end,

	run = function(ctx: Ctx)
		local function check(condition: any, message: string)
			if not condition then
				table.insert(ctx.problems, message)
			end
		end
		local function keep(instance: Instance)
			instance.Parent = workspace
			table.insert(ctx.made, instance)
		end

		local function block(size: Vector3, at: Vector3): Part
			local part = Instance.new("Part")
			part.Anchored = true
			part.Size = size
			part.Position = at
			keep(part)
			return part
		end

		local function rig(at: Vector3, arenaId: string): (Model, Humanoid)
			local model = Instance.new("Model")
			model.Name = "ChargingWallRig"
			model:SetAttribute(Arena.ID_ATTRIBUTE, arenaId)
			local humanoid = Instance.new("Humanoid")
			humanoid.Parent = model
			local root = Instance.new("Part")
			root.Name = "HumanoidRootPart"
			root.Anchored = true
			root.CanCollide = false
			-- An unrotated root looks along -Z; the rival is at +Z.
			root.Position = at
			root.Parent = model
			model.PrimaryPart = root
			model:SetAttribute(HealthConstants.MAX_HEALTH_ATTRIBUTE, FULL_HEALTH)
			DamageBasis.set(model, FULL_HEALTH)
			keep(model)
			return model, humanoid
		end

		local lanes: { [string]: Lane } = {}
		local count = 0
		local function lane(name: string, mode: string?, damage: number): Lane
			local arenaId = "ChargingWall_" .. name
			if mode then
				local slot = Instance.new("Model")
				slot:SetAttribute(Arena.ID_ATTRIBUTE, arenaId)
				slot:SetAttribute(Arena.MODE_ATTRIBUTE, mode)
				CollectionService:AddTag(slot, Arena.SLOT_TAG)
				keep(slot)
			end
			local at = ORIGIN + Vector3.new(count * LANE_STUDS, 0, 0)
			count += 1
			block(FLOOR_SIZE, at - Vector3.new(0, ROOT_HEIGHT + FLOOR_SIZE.Y / 2, 0))
			local caster = rig(at, arenaId)
			local rival, humanoid = rig(at + RIVAL_OFFSET, arenaId)
			CollectionService:AddTag(rival, HealthConstants.DAMAGEABLE_TAG)
			local made: Lane = { name = name, mode = mode, damage = damage, caster = caster, rival = rival, humanoid = humanoid }
			lanes[name] = made
			return made
		end

		lane("duel", "PvPDuel", EXPECTED_DAMAGE)
		lane("dodged", "PvPDuel", 0)
		local covered = lane("covered", "PvPBotDuel", 0)
		covered.cover = block(COVER_SIZE, (covered.caster.PrimaryPart :: BasePart).Position + COVER_OFFSET)
		lane("broken", "PvPDuel", 0)
		lane("ownshot", "PvPDuel", EXPECTED_DAMAGE)
		lane("boss", "PvEBoss", 0)
		lane("noslot", nil, 0)
		lane("duelput", "PvPDuel", EXPECTED_DAMAGE)
		lane("bossput", "PvEBoss", 0)
		local function isPut(name: string): boolean
			return name == "duelput" or name == "bossput"
		end
		task.wait(SETTLE_SEC)

		local coverHits = 0
		table.insert(ctx.connections, worldImpactEvent.Event:Connect(function(hit: any, _position: any, skillName: any)
			if hit == covered.cover and skillName == "Stone Wall" then
				coverHits += 1
			end
		end))

		-- The slab in this lane, if one is up.
		local function slabOf(of: Lane): BasePart?
			local x = (of.caster.PrimaryPart :: BasePart).Position.X
			for _, slab in CollectionService:GetTagged(SkillConstants.BARRIER_TAG) do
				if slab:IsA("BasePart") and slab:IsDescendantOf(workspace) and math.abs(slab.Position.X - x) < LANE_STUDS / 2
					and math.abs(slab.Position.Y - ORIGIN.Y) < LANE_STUDS then
					return slab
				end
			end
			return nil
		end

		-- A predicted run places nothing.
		local duelSpec = SpellRegistry.getSpell("green", 2)
		SkillDelivery.deliver(duelSpec.duelSkill :: any, {
			origin = CFrame.new(ORIGIN), source = lanes.duel.caster, mode = "predicted",
		} :: any)
		check(slabOf(lanes.duel) == nil, "the predicted run placed a wall")

		local startedAt = os.clock()
		local function waitUntil(sec: number)
			while os.clock() - startedAt < sec do
				task.wait()
			end
		end
		for name, each in lanes do
			EnergyLedger.devSetCeiling(ACTOR_ID, "green", duelSpec.cost)
			local spot = if isPut(name) then each.caster:GetPivot().Position + SPOT else nil
			local ok, reason = CastPipeline.cast(ACTOR_ID, each.caster, "green", 2, spot, nil)
			check(ok, name .. " refused: " .. tostring(reason))
		end

		waitUntil(STANDING_SEC)
		for name, each in lanes do
			local slab = slabOf(each)
			each.slab = slab
			if not slab then
				check(false, name .. ": no wall stands")
				continue
			end
			each.stoodAt = slab.Position
			if isPut(name) then
				local off = (slab.Position - each.caster:GetPivot().Position - SPOT) * Vector3.new(1, 0, 1)
				check(off.Magnitude < SPOT_NEAR, `{name}: it stands {off.Magnitude} studs off its spot`)
				local across = math.abs(slab.CFrame.LookVector:Dot((SPOT * Vector3.new(1, 0, 1)).Unit))
				check(across > 1 - SPOT_NEAR, `{name}: it does not face its caster`)
				continue
			end
			local ahead = slab.Position.Z - (each.caster.PrimaryPart :: BasePart).Position.Z
			local isDuel = each.mode ~= nil and each.mode ~= "PvEBoss"
			-- In a duel toward the rival; otherwise ahead of the caster.
			check((ahead > 0) == isDuel, string.format("%s: the wall stands at %.1f", name, ahead))
		end
		local broken, own = lanes.broken, lanes.ownshot
		if broken.slab and own.slab then
			worldImpactEvent:Fire(broken.slab, broken.slab.Position, "Fireball", broken.rival)
			worldImpactEvent:Fire(own.slab, own.slab.Position, "Fireball", own.caster)
			task.wait(SETTLE_SEC)
			check(broken.slab.Parent == nil, "a rival's Fireball did not break it")
			check(own.slab.Parent ~= nil, "the caster's own Fireball broke it")
		end

		waitUntil(SHAKING_SEC)
		lanes.dodged.rival:PivotTo(lanes.dodged.rival:GetPivot() + DODGE)

		waitUntil(AFTER_SEC)
		for name, each in lanes do
			local dealt = FULL_HEALTH - each.humanoid.Health
			check(math.abs(dealt - each.damage) <= TOLERANCE,
				string.format("%s: expected %d damage, dealt %.2f", name, each.damage, dealt))
			local slab = each.slab
			if name == "boss" or name == "noslot" or name == "bossput" then
				check(slab and slab.Parent and each.stoodAt and (slab.Position - each.stoodAt).Magnitude <= TOLERANCE,
					name .. ": the plain wall moved or left early")
			else
				check(slab == nil or slab.Parent == nil, name .. ": the charging wall is still there")
			end
			check(lanes[name].caster:FindFirstChildOfClass("Humanoid").Health == FULL_HEALTH, name .. ": hurt its caster")
		end
		check(coverHits == 1, "the cabinet was hit " .. coverHits .. " times")
	end,

	teardown = function(ctx: Ctx)
		for _, connection in ctx.connections or {} do
			connection:Disconnect()
		end
		for _, instance in ctx.made or {} do
			instance:Destroy()
		end
		EnergyLedger.forget(ACTOR_ID)
		CastPipeline.forget(ACTOR_ID)
	end,

	verify = function(ctx: Ctx): (boolean, string?)
		if #ctx.problems > 0 then
			return false, table.concat(ctx.problems, "; ")
		end
		return true, "charges in a duel, stands still outside one"
	end,
}
