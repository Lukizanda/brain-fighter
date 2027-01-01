--!strict

----------------------------------------------------------------------
-- boss_attack_pacing — how long the boss rests, and an attack taken back
----------------------------------------------------------------------
-- MODULE LEVEL: BossStates run by hand on a stand-in boss.
--   * the rest after an attack is the phase's own for that attack when it has
--     one (attackCooldownAfter), else its attackCooldown;
--   * a boss frozen in its windup takes the attack back: the published intent
--     is cleared and the attack does not happen, and a lob is owed;
--   * the Brain's second phase rests less than its first.
----------------------------------------------------------------------

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")
local ServerStorage = game:GetService("ServerStorage")

local BossConfig = require(ReplicatedStorage.Shared.Boss.BossConfig)
local BossConstants = require(ReplicatedStorage.Shared.Boss.BossConstants)
local SkillConstants = require(ReplicatedStorage.Shared.Skills.SkillConstants)
local hungerFixture = require(ServerStorage.Tests.Helpers.hungerFixture)
local BossStates = require(ServerScriptService.Server.Boss.Scripts.BossStates)

local ARENA_ID = "BossPacing"
local NEAR_STUDS = 10
local REST_SEC = 4
local LOB_REST_SEC = 9
-- Seconds ago the rest began: past the first, short of the second.
local RESTED_SEC = 6
local S = BossStates.State

return {
	name = "boss_attack_pacing",

	setup = function(ctx: any)
		ctx.hf = hungerFixture.new(ARENA_ID)
	end,

	run = function(ctx: any)
		local boss, humanoid, root = ctx.hf:fakeBoss()
		local states, transitions = BossStates.build()
		local lobs, owed = 0, 0
		local bb: any = {
			npc = boss,
			humanoid = humanoid,
			humanoidRootPart = root,
			targetRootPart = root,
			nearestPlayer = true,
			distanceToNearest = NEAR_STUDS,
			bossTypeSpec = BossConfig.BOSS_TYPES.Brain,
			currentPhaseSpec = {
				availableAttacks = { BossConstants.EYE_LASER_ATTACK },
				attackCooldown = REST_SEC,
				attackCooldownAfter = { [BossConstants.BOMB_LOB_ATTACK] = LOB_REST_SEC },
			},
			animations = {},
			bombs = {
				replacesVolley = function()
					return true
				end,
				takeBackLob = function()
					owed += 1
				end,
				beginLob = function()
					lobs += 1
					return true
				end,
			},
			cooldownStart = os.clock() - RESTED_SEC,
		}

		local function attacksAgain(after: string): boolean
			bb.selectedAttack = after
			for _, rule in transitions[S.Cooldown] do
				if rule.to == S.AttackPrep then
					return rule.condition(bb)
				end
			end
			return false
		end
		assert(attacksAgain(BossConstants.EYE_LASER_ATTACK), "the laser's rest is not the phase's attackCooldown")
		assert(not attacksAgain(BossConstants.BOMB_LOB_ATTACK), "the lob's own rest is not used")

		local prep, attack = states[S.AttackPrep] :: any, states[S.Attack] :: any
		prep.onEnter(bb)
		assert(boss:GetAttribute(BossConstants.PENDING_ATTACK_ATTRIBUTE) == BossConstants.BOMB_LOB_ATTACK, "no lob announced")
		boss:SetAttribute(SkillConstants.FROZEN_ATTRIBUTE, true)
		prep.update(bb)
		assert(boss:GetAttribute(BossConstants.PENDING_ATTACK_ATTRIBUTE) == nil, "a frozen boss still announces its attack")
		assert(boss:GetAttribute(BossConstants.WINDUP_ENDS_AT_ATTRIBUTE) == nil, "a frozen boss still says when it lands")
		prep.update(bb)
		assert(owed == 1, "a lob taken back is not owed exactly once")
		boss:SetAttribute(SkillConstants.FROZEN_ATTRIBUTE, nil)
		attack.onEnter(bb)
		assert(lobs == 0 and bb.attackComplete, "the attack taken back still happened")

		local phases = BossConfig.BOSS_TYPES.Brain.phases
		for _, name in { BossConstants.EYE_LASER_ATTACK, BossConstants.BOMB_LOB_ATTACK, BossConstants.GROUND_SLAM_ATTACK } do
			assert(
				BossStates.restSecAfter(phases[2], name) < BossStates.restSecAfter(phases[1], name),
				"phase 2 does not rest less than phase 1 after " .. name
			)
		end
	end,

	teardown = function(ctx: any)
		ctx.hf:destroy()
	end,
}
