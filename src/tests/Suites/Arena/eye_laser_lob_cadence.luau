--!strict

----------------------------------------------------------------------
-- eye_laser_lob_cadence — a due lob takes the laser's place, and a lob starts no laser
----------------------------------------------------------------------
-- MODULE LEVEL: BossStates' AttackPrep and Attack run by hand on a stand-in
-- boss, with a real BossBombs for the count and a recording stand-in for the
-- laser. The phase offers only EyeLaser, so the selection is not random.
----------------------------------------------------------------------

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")
local ServerStorage = game:GetService("ServerStorage")

local BossConstants = require(ReplicatedStorage.Shared.Boss.BossConstants)
local bombFixture = require(ServerStorage.Tests.Helpers.bombFixture)
local hungerFixture = require(ServerStorage.Tests.Helpers.hungerFixture)
local BossBombs = require(ServerScriptService.Server.Boss.Scripts.BossBombs)
local BossStates = require(ServerScriptService.Server.Boss.Scripts.BossStates)

local ARENA_ID = "EyeLaserSelect"
local NEAR_STUDS = 10
local SELECTIONS = 6

return {
	name = "eye_laser_lob_cadence",

	setup = function(ctx: any)
		ctx.hf = hungerFixture.new(ARENA_ID)
	end,

	run = function(ctx: any)
		local boss, humanoid, root = ctx.hf:fakeBoss()
		local spec = bombFixture.spec()
		local bombs = BossBombs.new(boss, humanoid, root, spec)
		if not bombs then
			return
		end
		ctx.bombs = bombs

		local charges = 0
		local onDone: (() -> ())? = nil
		local eyeLaser = {
			beginCharge = function()
				charges += 1
			end,
			fire = function(_self: any, done: () -> ())
				onDone = done
			end,
		}
		local states = BossStates.build()
		local bb: any = {
			npc = boss,
			humanoid = humanoid,
			humanoidRootPart = root,
			bossTypeSpec = spec,
			currentPhaseSpec = { availableAttacks = { BossConstants.EYE_LASER_ATTACK } },
			distanceToNearest = NEAR_STUDS,
			animations = {},
			bombs = bombs,
			eyeLaser = eyeLaser,
		}
		local selected: { string } = {}
		for _ = 1, SELECTIONS do
			(states[BossStates.State.AttackPrep] :: any).onEnter(bb)
			table.insert(selected, tostring(bb.selectedAttack))
		end
		ctx.selected = selected
		ctx.charges = charges

		bb.selectedAttack = BossConstants.EYE_LASER_ATTACK
		;(states[BossStates.State.Attack] :: any).onEnter(bb)
		ctx.completeEarly = bb.attackComplete
		if onDone then
			onDone()
		end
		ctx.completeAfter = bb.attackComplete
	end,

	verify = function(ctx: any): (boolean, string?)
		if not ctx.selected then
			return false, "BossBombs.new returned nil"
		end
		for index, name in ctx.selected do
			local expected = if index % 2 == 1 then BossConstants.EYE_LASER_ATTACK else BossConstants.BOMB_LOB_ATTACK
			if name ~= expected then
				return false, "selections were " .. table.concat(ctx.selected, ",") .. ", expected laser and lob alternating"
			end
		end
		if ctx.charges ~= SELECTIONS / 2 then
			return false, string.format("%d charges for %d lasers", ctx.charges, SELECTIONS / 2)
		end
		if ctx.completeEarly or not ctx.completeAfter then
			return false, "Attack did not complete with the laser's callback"
		end
		return true, nil
	end,

	teardown = function(ctx: any)
		if ctx.bombs then
			ctx.bombs:destroy()
		end
		ctx.hf:destroy()
	end,
}
