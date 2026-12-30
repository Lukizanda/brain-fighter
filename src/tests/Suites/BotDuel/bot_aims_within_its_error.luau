--!strict

----------------------------------------------------------------------
-- bot_aims_within_its_error — shots are off a little, instant spells are not
----------------------------------------------------------------------

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")
local ServerStorage = game:GetService("ServerStorage")

local PlaytestPersonas = require(ReplicatedStorage.Shared.Playtest.PlaytestPersonas)
local brainFixture = require(ServerStorage.Tests.Helpers.botBrainFixture)
local fixture = require(ServerStorage.Tests.Helpers.botDuelFixture)

local ARENA = "BT_aims"
local ENERGY = 60
local SHOTS = 20
-- Float slack on the radius.
local EPSILON = 0.01

type Ctx = {
	player: Player?,
	opened: brainFixture.Brain?,
	problems: { string },
}

return {
	name = "bot_aims_within_its_error",

	setup = function(ctx: Ctx)
		ctx.problems = {}
	end,

	run = function(ctx: Ctx)
		local player = ctx.player
		if not player then
			return
		end
		local function check(condition: any, message: string)
			if not condition then
				table.insert(ctx.problems, message)
			end
		end

		local DuelBot = require(ServerScriptService.Server.BotDuel.DuelBot) :: any
		local Constants = require(ServerScriptService.Server.BotDuel.BotDuelConstants) :: any
		local opened = brainFixture.open(ARENA, player)
		ctx.opened = opened
		local duel, body = opened.duel, opened.body

		-- A brain whose casts are only recorded.
		local aims: { [number]: any } = {}
		local count = 0
		opened.brain:destroy()
		opened.brain = DuelBot.new({
			arenaId = ARENA,
			session = duel.session,
			combatant = duel.combatant,
			persona = PlaytestPersonas.byName("Average"),
			frame = CFrame.new(fixture.ORIGIN),
			rng = Random.new(1),
			cast = function(_id, _character, _color, _tier, _target, _predictedBy, aimPoint)
				count += 1
				aims[count] = aimPoint or false
				return true
			end,
		})
		brainFixture.waitUnprotected(player)
		brainFixture.energy().devSetCeiling(duel.combatant.UserId, "red", ENERGY)
		local root = (player.Character :: Model):FindFirstChild("HumanoidRootPart") :: BasePart

		local offCentre = false
		for _ = 1, SHOTS do
			check(opened.brain:cast(body, "red", 1, os.clock()), "projectile refused")
			local aim = aims[count]
			if typeof(aim) ~= "Vector3" then
				check(false, "a projectile went out with no aim point")
				return
			end
			local off = aim - root.Position
			check(Vector3.new(off.X, 0, off.Z).Magnitude <= Constants.AIM_ERROR_STUDS + EPSILON, "aim outside the radius")
			offCentre = offCentre or off.Magnitude > EPSILON
		end
		check(offCentre, "every shot was dead centre")

		brainFixture.energy().devSetCeiling(duel.combatant.UserId, "blue", ENERGY)
		check(opened.brain:cast(body, "blue", 2, os.clock()), "instant refused")
		check(aims[count] == false, "an instant spell was given an aim point")
	end,

	teardown = function(ctx: Ctx)
		brainFixture.close(ctx.opened)
	end,

	verify = function(ctx: Ctx): (boolean, string?)
		if not ctx.player then
			return false, "no player on the server"
		end
		if #ctx.problems > 0 then
			return false, table.concat(ctx.problems, "; ")
		end
		return true, nil
	end,
}
