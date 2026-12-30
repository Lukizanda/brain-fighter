--!strict

----------------------------------------------------------------------
-- bot_duel_rig_lifecycle — the bot's body over one round
----------------------------------------------------------------------
-- Spawns on round start with its attributes, tags and `Character`; dies to
-- a lethal hit; is replaced, protected, after the respawn delay; is gone
-- after the round ends. A second arena with no bot pad checks the fallback
-- to the duel pad farthest from the human.
----------------------------------------------------------------------

local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerStorage = game:GetService("ServerStorage")

local Arena = require(ReplicatedStorage.Shared.GameMode.Arena)
local Logger = require(ReplicatedStorage.Shared.Core.Logger)
local BotDuelTags = require(ReplicatedStorage.Shared.BotDuel.BotDuelTags)
local NPCConstants = require(ReplicatedStorage.Shared.NPC.NPCConstants)
local Protection = require(ReplicatedStorage.Shared.Health.Protection)
local SkillEffects = require(ReplicatedStorage.Shared.Skills.SkillEffects)
local fixture = require(ServerStorage.Tests.Helpers.botDuelFixture)

local log = Logger.new("BotDuelTest")

local ARENA = "BotDuelTestLife"
local FALLBACK_ARENA = "BotDuelTestFallback"
-- Long enough for a dead rig to have fallen, short of the respawn.
local DEATH_SETTLE_SEC = 1.5
local TIMEOUT_SEC = 8
local ON_PAD_STUDS = 3

type Ctx = {
	player: Player?,
	duel: fixture.Duel?,
	fallback: fixture.Duel?,
	problems: { string },
}

local function horizontal(a: Vector3, b: Vector3): number
	return ((a - b) * Vector3.new(1, 0, 1)).Magnitude
end

return {
	name = "bot_duel_rig_lifecycle",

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

		local duel = fixture.open(ARENA, player)
		ctx.duel = duel
		local combatant = duel.combatant
		local first: Model = combatant.Character
		if not first then
			check(false, "no rig after the round started")
			return
		end
		local humanoid = first:FindFirstChildOfClass("Humanoid") :: Humanoid
		local root = first:FindFirstChild("HumanoidRootPart") :: BasePart

		check(first:IsDescendantOf(workspace), "rig not in workspace")
		check(first:GetAttribute(Arena.ID_ATTRIBUTE) == ARENA, "wrong ArenaId")
		check(first:GetAttribute(BotDuelTags.ACTOR_ID_ATTRIBUTE) == combatant.UserId, "wrong ActorId")
		check(CollectionService:HasTag(first, BotDuelTags.RIG_TAG), "no DuelBot tag")
		check(CollectionService:HasTag(first, NPCConstants.TAG_NPC), "no NPC tag")
		check(humanoid.MaxHealth == 100 and humanoid.Health == 100, "health is not 100/100")
		check(not humanoid.BreakJointsOnDeath, "BreakJointsOnDeath is set")
		check(root:GetNetworkOwner() == nil, "server does not own the rig")
		check(not Protection.isActive(first), "first rig is protected")
		local botPad = duel.botPad :: BasePart
		check(horizontal(root.Position, botPad.Position) < ON_PAD_STUDS, "rig is not on the bot pad")

		local character = player.Character :: Model
		SkillEffects.apply({ kind = "damage", fractionOfMaxHP = 1 }, first, character)
		task.wait(DEATH_SETTLE_SEC)
		check(humanoid.Health <= 0, "lethal hit did not kill the rig")
		check(combatant.Character == first and first.Parent ~= nil, "dead rig was removed before its replacement")
		local score = duel.session:getScoreTracker():getScore(player)
		check(score and score.kills == 1, "human was not credited")
		log:info(string.format("dead rig after %.1fs: upY=%.2f rootHeight=%.1f",
			DEATH_SETTLE_SEC, root.CFrame.UpVector.Y, root.Position.Y - botPad.Position.Y))

		fixture.waitUntil(function()
			return combatant.Character ~= first
		end, TIMEOUT_SEC)
		local second: Model = combatant.Character
		if not second or second == first then
			check(false, "rig was not replaced")
			return
		end
		check(first.Parent == nil, "old rig left behind")
		check(second:IsDescendantOf(workspace), "replacement not in workspace")
		check(Protection.isActive(second), "replacement is not protected")
		check((second:FindFirstChildOfClass("Humanoid") :: Humanoid).Health == 100, "replacement not at full health")

		duel.endRound = true
		fixture.waitUntil(function()
			return second.Parent == nil
		end, TIMEOUT_SEC)
		check(second.Parent == nil, "rig still there after the round ended")
		check(combatant.Character == nil, "Character still set after the round ended")

		fixture.close(duel)
		ctx.duel = nil

		local fallback = fixture.open(FALLBACK_ARENA, player, { noBotPad = true })
		ctx.fallback = fallback
		local rig: Model = fallback.combatant.Character
		if not rig then
			check(false, "no rig in an arena without a bot pad")
			return
		end
		local humanAt = (player.Character :: Model):GetPivot().Position
		local far, near = fallback.humanPads[1], fallback.humanPads[2]
		if (near.Position - humanAt).Magnitude > (far.Position - humanAt).Magnitude then
			far, near = near, far
		end
		check(horizontal(rig:GetPivot().Position, far.Position) < ON_PAD_STUDS,
			"fallback did not use the duel pad farthest from the human")
	end,

	teardown = function(ctx: Ctx)
		fixture.close(ctx.duel)
		fixture.close(ctx.fallback)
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
