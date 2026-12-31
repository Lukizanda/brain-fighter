--!strict

----------------------------------------------------------------------
-- pootunia_bombs — one bomb, from the plant to the end of its cloud
----------------------------------------------------------------------
-- Each lane's plant fires its first bomb at 2 s, to land at 3.6 s, with a cloud
-- until 7.6 s. Something happens in between.
--
--   steps_out   out of the circle before it lands: nothing
--   edge        still inside it: hurt
--   shielded    the shield takes it, all of it
--   plants      the rival's own plant under it is unhurt
--   outlives    its plant destroyed, or its caster dead: it lands all the same
--   removed     its caster gone or elsewhere, the round over, the arena
--               closed: no blast, and no bomb left
--   wound_up    its plant destroyed while it swells for the shot: no shot
--   the cloud   hurts whoever stays, once a second; whoever walks in, at once,
--               but not again for stepping out and back; nobody who left. It
--               outlives its plant and caster, and goes when the round is over
--   always      cover is told of no hit, so it takes none
----------------------------------------------------------------------

local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")
local ServerStorage = game:GetService("ServerStorage")

local Arena = require(ReplicatedStorage.Shared.GameMode.Arena)
local C = require(ReplicatedStorage.Shared.Vfx.PootuniaConstants)
local SkillBuffs = require(ReplicatedStorage.Shared.Skills.SkillBuffs)
local ArenaLifecycle = require(ServerScriptService.Server.Arena.ArenaLifecycle)
local plantFixture = require(ServerStorage.Tests.Helpers.plantFixture)

local roundEndedEvent = ServerScriptService.Server.GameMode.Events.RoundEnded :: BindableEvent
local worldImpactEvent = ReplicatedStorage.Shared.Skills.SkillEvents.WorldImpact :: BindableEvent
local aoeImpactEvent = ReplicatedStorage.Shared.Skills.SkillEvents.AoeImpact :: BindableEvent

local ORIGIN = Vector3.new(-900, 900, 2100)
local DUEL = "PvPDuel"
local DAMAGE = 10
local BEAT = 3
local BEATS = 4
local SHIELD = 25
local FIRST_SHOT_SEC = 2
-- In the wind-up for it.
local WINDING_SEC = 1.7
local IN_AIR_SEC = 2.4
local JUST_BEFORE_SEC = 3.4
local LANDED_SEC = 3.9
-- Before the next bomb lands, and after the first one's cloud.
local CLOUD_LATE_SEC = 7.4
local CLOUD_OVER_SEC = 7.9
local OUT = Vector3.new(8.5, 0, 0)
local EDGE = Vector3.new(6.5, 0, 0)
local FRAMES_SEC = 0.15
local SKILL_NAME = "Pootunia"

type Ctx = { stage: plantFixture.Stage?, connections: { RBXScriptConnection }, problems: { string } }

return {
	name = "pootunia_bombs",

	setup = function(ctx: Ctx)
		ctx.connections = {}
		ctx.problems = {}
	end,

	run = function(ctx: Ctx)
		local function check(condition: any, message: string)
			if not condition then
				table.insert(ctx.problems, message)
			end
		end
		local stage = plantFixture.open(ORIGIN)
		ctx.stage = stage
		local REMOVED = { "gone", "leaves", "round", "closes" }
		local HURT = { "edge", "destroyed", "dies", "plants" }
		for _, names in { REMOVED, HURT, { "steps_out", "shielded", "wound_up" } } do
			for _, name in names do
				stage:lane(name, DUEL)
			end
		end
		task.wait(plantFixture.SETTLE_SEC)
		local lanes = stage.lanes

		-- Shots and slams tell the world what they hit; a bomb must not.
		local coverTold = 0
		table.insert(ctx.connections, worldImpactEvent.Event:Connect(function(_part: any, _at: any, skillName: any)
			coverTold += if skillName == SKILL_NAME then 1 else 0
		end))
		table.insert(ctx.connections, aoeImpactEvent.Event:Connect(function(_at: any, _radius: any, skillName: any)
			coverTold += if skillName == SKILL_NAME then 1 else 0
		end))

		local function bombsAt(lane: plantFixture.Lane): number
			local count = 0
			for _, bomb in CollectionService:GetTagged(C.BOMB_TAG) do
				if bomb:IsA("BasePart") and bomb:IsDescendantOf(workspace)
					and (bomb.Position - lane.at - plantFixture.RIVAL_OFFSET).Magnitude < plantFixture.LANE_STUDS / 2 then
					count += 1
				end
			end
			return count
		end

		SkillBuffs.grantShield(lanes.shielded.rival.humanoid, SHIELD)
		local startedAt = os.clock()
		local plants: { [string]: Model } = {}
		for name, lane in lanes do
			plants[name] = stage:plant(lane.caster)
		end
		local rivalsPlant = stage:plant(lanes.plants.rival)
		local function waitUntil(sec: number)
			while os.clock() - startedAt < sec do
				task.wait()
			end
		end

		waitUntil(WINDING_SEC)
		local shotAt: { [string]: number? } = {}
		for name, plant in plants do
			local marker = plant:FindFirstChild(C.MARKER_NAME) :: BasePart
			local stamp = marker:GetAttribute(C.Attribute.SHOT_AT) :: number?
			shotAt[name] = stamp
			local left = FIRST_SHOT_SEC - (os.clock() - startedAt)
			check(stamp and math.abs(stamp - workspace:GetServerTimeNow() - left) < FRAMES_SEC,
				name .. ": the shot is not announced ahead")
			check(bombsAt(lanes[name]) == 0, name .. ": a bomb left during the wind-up")
		end
		(plants.wound_up:FindFirstChildOfClass("Humanoid") :: Humanoid).Health = 0

		waitUntil(IN_AIR_SEC)
		check(bombsAt(lanes.wound_up) == 0, "a plant destroyed in its wind-up still fired")
		for name, lane in lanes do
			-- In "plants" the other one is at the caster, a lane's half away.
			check(name == "wound_up" or bombsAt(lane) >= 1, name .. ": no bomb in the air")
			check(lane.rival.humanoid.Health == 100, name .. ": hurt before it landed")
		end
		for _, bomb in CollectionService:GetTagged(C.BOMB_TAG) do
			if bomb:IsA("BasePart") and (bomb.Position - lanes.edge.rival.root.Position).Magnitude < plantFixture.LANE_STUDS / 2 then
				check(bomb:GetAttribute(C.BombAttribute.FIRED_AT) == shotAt.edge, "the bomb's stamp is not the plant's")
			end
		end
		(plants.destroyed:FindFirstChildOfClass("Humanoid") :: Humanoid).Health = 0
		lanes.dies.caster.humanoid.Health = 0
		lanes.gone.caster.model:Destroy()
		lanes.leaves.caster.model:SetAttribute(Arena.ID_ATTRIBUTE, "Plant_elsewhere")
		roundEndedEvent:Fire(nil, nil, lanes.round.arenaId)
		ArenaLifecycle.closing(lanes.closes.arenaId)
		task.wait(FRAMES_SEC)
		for _, name in REMOVED do
			check(bombsAt(lanes[name]) == 0, name .. ": the bomb is still in the air")
		end

		waitUntil(JUST_BEFORE_SEC)
		for name, lane in lanes do
			check(lane.rival.humanoid.Health == 100, name .. ": hurt before it landed")
		end
		local out, edge = lanes.steps_out, lanes.edge
		out.rival.model:PivotTo(CFrame.new(out.rival.root.Position + OUT))
		edge.rival.model:PivotTo(CFrame.new(edge.rival.root.Position + EDGE))

		waitUntil(LANDED_SEC)
		local lost: { [string]: number } = {}
		for name, lane in lanes do
			lost[name] = 100 - lane.rival.humanoid.Health
		end
		for _, name in { "edge", "destroyed", "dies", "shielded", "steps_out" } do
			check(bombsAt(lanes[name]) == 1, name .. ": no cloud where it landed")
		end
		-- Beside its own plant, so a heal tick or two has landed since.
		check(lost.plants > 0, "nothing hurt the rival beside their plant")
		lost.plants = DAMAGE
		for _, name in HURT do
			check(math.abs(lost[name] - DAMAGE) < 0.1, name .. " cost " .. lost[name])
		end
		for _, name in REMOVED do
			check(lost[name] == 0, name .. ": it went off, for " .. lost[name])
		end
		check(lost.wound_up == 0, "no shot, yet it cost " .. lost.wound_up)
		check(lost.steps_out == 0, "stepping out still cost " .. lost.steps_out)
		check(lost.shielded == 0 and math.abs(SkillBuffs.getShield(lanes.shielded.rival.humanoid) - (SHIELD - DAMAGE)) < 0.1,
			"shield left: " .. SkillBuffs.getShield(lanes.shielded.rival.humanoid))
		local rivals = rivalsPlant:FindFirstChildOfClass("Humanoid")
		check(rivals and rivals.Health == rivals.MaxHealth, "a bomb hurt the rival's plant")

		-- The cloud. `out` walks in, out and in again within a beat.
		local inside = out.rival.root.Position - OUT
		local outside = inside + OUT
		local function lostBy(lane: plantFixture.Lane): number
			return 100 - lane.rival.humanoid.Health
		end
		roundEndedEvent:Fire(nil, nil, lanes.shielded.arenaId)
		edge.rival.model:PivotTo(CFrame.new(edge.rival.root.Position + OUT))
		for _, at in { inside, outside, inside, outside } do
			out.rival.model:PivotTo(CFrame.new(at))
			task.wait(FRAMES_SEC)
		end
		check(math.abs(lostBy(out) - BEAT) < 0.1, "in and out of the cloud cost " .. lostBy(out))
		check(bombsAt(lanes.shielded) == 0, "the round is over and its cloud is still there")
		waitUntil(CLOUD_LATE_SEC)
		check(math.abs(lostBy(edge) - DAMAGE) < 0.1, "leaving the cloud still cost " .. lostBy(edge) - DAMAGE)
		waitUntil(CLOUD_OVER_SEC)
		for _, name in { "destroyed", "dies" } do
			check(math.abs(lostBy(lanes[name]) - DAMAGE - BEATS * BEAT) < 0.1, name .. ": staying in the cloud cost " .. lostBy(lanes[name]))
			check(bombsAt(lanes[name]) == 0, name .. ": the cloud outlived its time")
		end
		check(coverTold == 0, "cover was told of a hit")
	end,

	teardown = function(ctx: Ctx)
		for _, connection in ctx.connections do
			connection:Disconnect()
		end
		if ctx.stage then
			ctx.stage:close()
		end
	end,

	verify = function(ctx: Ctx): (boolean, string?)
		if #ctx.problems > 0 then
			return false, table.concat(ctx.problems, "; ")
		end
		return true, "lands once, where it was aimed; its cloud hurts by the second; both outlive the plant, not the round"
	end,
}
