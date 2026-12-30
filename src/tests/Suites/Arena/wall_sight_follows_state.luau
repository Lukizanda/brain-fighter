--!strict

----------------------------------------------------------------------
-- wall_sight_follows_state
----------------------------------------------------------------------
-- What a spell may cross, what the duel bot sees and where it may walk all
-- follow the wall's state: closed while it stands, open once broken, closed
-- again when it returns. Checked on a wall that is itself invisible, because
-- duel cover is: its art is what players see.
----------------------------------------------------------------------

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")
local ServerStorage = game:GetService("ServerStorage")

local C = require(ReplicatedStorage.Shared.Arena.BreakableWallConstants)
local LineOfSight = require(ReplicatedStorage.Shared.Skills.LineOfSight)
local SkillConstants = require(ReplicatedStorage.Shared.Skills.SkillConstants)
local breakableWallFixture = require(ServerStorage.Tests.Helpers.breakableWallFixture)
local BotMovement = require(ServerScriptService.Server.BotDuel.BotMovement)
local BotSenses = require(ServerScriptService.Server.BotDuel.BotSenses)

local TEST_ARENA = "BreakableWallTestSight"
local MAX_HEALTH = 1
local REGEN_SEC = 1
local SIDE = Vector3.new(0, 0, 12)
local RESEAL_WAIT_SEC = REGEN_SEC + C.REGEN_RETRY_SEC

type Ctx = {
	bwFixture: breakableWallFixture.Fixture?,
	bwFailure: string?,
}

return {
	name = "wall_sight_follows_state",

	setup = function(ctx: Ctx)
		ctx.bwFixture = breakableWallFixture.new(TEST_ARENA)
	end,

	run = function(ctx: Ctx)
		local fixture = ctx.bwFixture :: breakableWallFixture.Fixture
		local wall = fixture:wall("SightWall", { maxHealth = MAX_HEALTH, regenSec = REGEN_SEC })
		wall.Transparency = 1
		wall:SetAttribute(SkillConstants.BLOCKS_SIGHT_ATTRIBUTE, true)
		local a = fixture:character(wall.Position - SIDE)
		local b = fixture:character(wall.Position + SIDE)
		local rigs: { Instance } = { a, b }
		fixture:settle()

		local function expect(label: string, open: boolean): boolean
			local from, to = a:GetPivot().Position, b:GetPivot().Position
			local seen = {
				spellForward = LineOfSight.canSee(a, b),
				spellBack = LineOfSight.canSee(b, a),
				botSight = BotSenses.hasLine(from, to, rigs),
				botPath = BotMovement.isClear(from, to, rigs),
			}
			for name, value in seen do
				if value ~= open then
					ctx.bwFailure = string.format("%s: %s=%s, expected %s", label, name, tostring(value), tostring(open))
					return false
				end
			end
			return true
		end

		if not expect("standing", false) then
			return
		end
		fixture:fireballs(wall, fixture:boss(), MAX_HEALTH)
		if not expect("broken", true) then
			return
		end
		task.wait(RESEAL_WAIT_SEC)
		expect("returned", false)
	end,

	verify = function(ctx: Ctx): (boolean, string?)
		return ctx.bwFailure == nil, ctx.bwFailure
	end,

	teardown = function(ctx: Ctx)
		if ctx.bwFixture then
			ctx.bwFixture:destroy()
		end
	end,
}
