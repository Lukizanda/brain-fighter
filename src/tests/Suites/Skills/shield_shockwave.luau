--!strict

----------------------------------------------------------------------
-- shield_shockwave — whom Shield pushes, and where to
----------------------------------------------------------------------
-- Real casts through `CastPipeline`, with the pushes recorded instead of made:
--   * in a duel, an opponent in reach and in sight is pushed straight away;
--   * not one beyond reach, behind cover, or a rig that is no duelist;
--   * nobody in a boss arena or an arena with no slot, nor from a predicted run;
--   * with nobody near, Shield still casts and shields.
-- Then the movement itself: the path stops short of a wall and a ledge, and a
-- server-owned body really travels about the distance.
----------------------------------------------------------------------

local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")

local Arena = require(ReplicatedStorage.Shared.GameMode.Arena)
local BotDuelTags = require(ReplicatedStorage.Shared.BotDuel.BotDuelTags)
local HealthConstants = require(ReplicatedStorage.Shared.Health.HealthConstants)
local Shove = require(ReplicatedStorage.Shared.Skills.Shove)
local SkillBuffs = require(ReplicatedStorage.Shared.Skills.SkillBuffs)
local SpellExecutor = require(ReplicatedStorage.Shared.SpellExecutor)
local SpellRegistry = require(ReplicatedStorage.Shared.SpellRegistry)
local CastPipeline = require(ServerScriptService.Server.SpellCast.CastPipeline)
local EnergyLedger = require(ServerScriptService.Server.Economy.EnergyLedger)

local ACTOR_ID = -2000041
-- Its own spot, well above the shipped arenas.
local ORIGIN = Vector3.new(-1200, 900, 0)
local LANE_STUDS = 80
local SETTLE_SEC = 0.2
local FULL_HEALTH = 100
local IN_REACH = 14
local OUT_OF_REACH = 16
local PUSH = 20
local TOLERANCE = 0.01
local WALL_SIZE = Vector3.new(30, 30, 1)
-- The moving body: its root's height over the floor, and how close to PUSH it
-- has to end.
local HIP_HEIGHT = 2
local ROOT_SIZE = Vector3.new(2, 2, 1)
local STAND_HEIGHT = HIP_HEIGHT + ROOT_SIZE.Y / 2
local LAND_SEC = 1
local TRAVEL_SEC = 1
local TRAVEL_SLACK = 3

local DUEL, BOSS = "PvPBotDuel", "PvEBoss"

type Case = { label: string, mode: string?, distance: number?, pushed: boolean, cover: boolean?, npc: boolean? }

local CASES: { Case } = {
	{ label = "in reach", mode = DUEL, distance = IN_REACH, pushed = true },
	{ label = "beyond reach", mode = DUEL, distance = OUT_OF_REACH, pushed = false },
	{ label = "behind cover", mode = DUEL, distance = IN_REACH, pushed = false, cover = true },
	{ label = "no duelist", mode = DUEL, distance = IN_REACH, pushed = false, npc = true },
	{ label = "nobody near", mode = DUEL, pushed = false },
	{ label = "boss fight teammate", mode = BOSS, distance = IN_REACH, pushed = false },
	{ label = "no slot", mode = nil, distance = IN_REACH, pushed = false },
}

type Push = { model: Model, direction: Vector3, studs: number }
type Ctx = { made: { Instance }, problems: { string }, realDeliver: any }

return {
	name = "shield_shockwave",

	setup = function(ctx: Ctx)
		ctx.made = {}
		ctx.problems = {}
		ctx.realDeliver = Shove.deliver
	end,

	run = function(ctx: Ctx)
		local function check(condition: any, message: string)
			if not condition then
				table.insert(ctx.problems, message)
			end
		end
		local function part(size: Vector3, at: Vector3): Part
			local made = Instance.new("Part")
			made.Anchored = true
			made.Size = size
			made.Position = at
			made.Parent = workspace
			table.insert(ctx.made, made)
			return made
		end
		local function rig(at: Vector3, arenaId: string, tag: string?): (Model, Humanoid, Part)
			local model = Instance.new("Model")
			model.Name = "ShockwaveRig"
			model:SetAttribute(Arena.ID_ATTRIBUTE, arenaId)
			local humanoid = Instance.new("Humanoid")
			humanoid.MaxHealth = FULL_HEALTH
			humanoid.Health = FULL_HEALTH
			humanoid.RigType = Enum.HumanoidRigType.R15
			humanoid.RequiresNeck = false
			humanoid.HipHeight = HIP_HEIGHT
			humanoid.Parent = model
			local root = Instance.new("Part")
			root.Name = "HumanoidRootPart"
			root.Size = ROOT_SIZE
			root.Anchored = true
			root.Position = at
			root.Parent = model
			model.PrimaryPart = root
			model:SetAttribute(HealthConstants.MAX_HEALTH_ATTRIBUTE, FULL_HEALTH)
			if tag then
				CollectionService:AddTag(model, HealthConstants.DAMAGEABLE_TAG)
				CollectionService:AddTag(model, tag)
			end
			model.Parent = workspace
			table.insert(ctx.made, model)
			return model, humanoid, root
		end

		local pushes: { Push } = {}
		Shove.deliver = function(model: Model, direction: Vector3, studs: number)
			table.insert(pushes, { model = model, direction = direction, studs = studs })
		end

		for index, case in CASES do
			local arenaId = "Shockwave" .. index
			if case.mode then
				local slot = Instance.new("Model")
				slot:SetAttribute(Arena.ID_ATTRIBUTE, arenaId)
				slot:SetAttribute(Arena.MODE_ATTRIBUTE, case.mode)
				CollectionService:AddTag(slot, Arena.SLOT_TAG)
				slot.Parent = workspace
				table.insert(ctx.made, slot)
			end
			local at = ORIGIN + Vector3.new(index * LANE_STUDS, 0, 0)
			local caster, humanoid = rig(at, arenaId, BotDuelTags.RIG_TAG)
			local opponent: Model? = nil
			if case.distance then
				local offset = Vector3.new(0, 0, case.distance)
				opponent = rig(at + offset, arenaId, if case.npc then "NPC" else BotDuelTags.RIG_TAG)
				if case.cover then
					part(WALL_SIZE, at + offset / 2)
				end
			end
			task.wait(SETTLE_SEC)

			table.clear(pushes)
			local spec = SpellRegistry.getSpell("blue", 1)
			SpellExecutor.cast(spec, caster, nil, { mode = "predicted" })
			check(#pushes == 0, case.label .. ": a predicted run pushed")

			EnergyLedger.devSetCeiling(ACTOR_ID, "blue", spec.cost)
			local ok, reason = CastPipeline.cast(ACTOR_ID, caster, "blue", 1, nil, nil)
			check(ok, case.label .. ": refused: " .. tostring(reason))
			check(SkillBuffs.getShield(humanoid) == SpellRegistry.SHIELD_TAP_ABSORB, case.label .. ": no shield")
			check(#pushes == (if case.pushed then 1 else 0), string.format("%s: %d pushes", case.label, #pushes))
			local push = pushes[1]
			if case.pushed and push then
				check(push.model == opponent, case.label .. ": pushed the wrong rig")
				check((push.direction - Vector3.zAxis).Magnitude < TOLERANCE, case.label .. ": not straight away")
				check(push.studs == PUSH, case.label .. ": pushed " .. push.studs)
			end
		end
		Shove.deliver = ctx.realDeliver

		-- The path, from a body standing on a floor that ends 30 studs ahead.
		local base = ORIGIN - Vector3.new(0, 0, LANE_STUDS * 3)
		part(Vector3.new(40, 1, 40), base + Vector3.new(0, -STAND_HEIGHT - 0.5, 10))
		local body, _, root = rig(base, "ShockwavePath", nil)
		local open = Shove.clearDistance(body, Vector3.zAxis, PUSH)
		check(open == PUSH, "open floor: clear for " .. open)
		-- The floor runs from z -10 to 30.
		local ledge = Shove.clearDistance(body, -Vector3.zAxis, PUSH)
		check(ledge <= 10 and ledge >= 8, "ledge 10 studs off: clear for " .. ledge)
		local wall = part(WALL_SIZE, base + Vector3.new(0, 0, 8))
		local walled = Shove.clearDistance(body, Vector3.zAxis, PUSH)
		check(walled < 7.5 and walled > 4, "wall 7.5 studs off: clear for " .. walled)
		wall:Destroy()

		-- The real movement of a server-owned body.
		root.Anchored = false
		root:SetNetworkOwner(nil)
		task.wait(LAND_SEC)
		local from = root.Position
		Shove.deliver(body, Vector3.zAxis, PUSH)
		task.wait(TRAVEL_SEC)
		local moved = root.Position - from
		check(math.abs(moved.Z - PUSH) <= TRAVEL_SLACK, string.format("travelled %.1f studs", moved.Z))
		check(math.abs(moved.X) < 1 and math.abs(moved.Y) < 1, "left the line: " .. tostring(moved))
		check(root:FindFirstChildOfClass("LinearVelocity") == nil, "the drive was left on the body")
	end,

	teardown = function(ctx: Ctx)
		Shove.deliver = ctx.realDeliver
		for _, instance in ctx.made do
			instance:Destroy()
		end
		EnergyLedger.forget(ACTOR_ID)
		CastPipeline.forget(ACTOR_ID)
	end,

	verify = function(ctx: Ctx): (boolean, string?)
		if #ctx.problems > 0 then
			return false, table.concat(ctx.problems, "; ")
		end
		return true, "pushes opponents in reach and sight, only in duels, short of walls and ledges"
	end,
}
