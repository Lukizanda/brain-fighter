--!strict

----------------------------------------------------------------------
-- botBrainFixture
----------------------------------------------------------------------
-- A `botDuelFixture` duel plus a `DuelBot` of the test's own, driven with a
-- clock the test owns. The fixture arena has no Model, so the service makes
-- no brain of its own to compete with it.
----------------------------------------------------------------------

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")
local ServerStorage = game:GetService("ServerStorage")

local PlaytestPersonas = require(ReplicatedStorage.Shared.Playtest.PlaytestPersonas)
local Protection = require(ReplicatedStorage.Shared.Health.Protection)
local fixture = require(ServerStorage.Tests.Helpers.botDuelFixture)

-- Outlasts any arrival protection on the human.
local UNPROTECTED_TIMEOUT_SEC = 15

local brainFixture = {}

export type Brain = {
	duel: fixture.Duel,
	brain: any,
	body: { model: Model, humanoid: Humanoid, root: BasePart },
}

function brainFixture.energy(): any
	return require(ServerScriptService.Server.Economy.EnergyLedger)
end

function brainFixture.open(arenaId: string, human: Player): Brain
	local DuelBot = require(ServerScriptService.Server.BotDuel.DuelBot) :: any
	local duel = fixture.open(arenaId, human)
	local rig: Model = duel.combatant.Character
	assert(rig, "no rig")
	return {
		duel = duel,
		brain = DuelBot.new({
			arenaId = arenaId,
			session = duel.session,
			combatant = duel.combatant,
			persona = PlaytestPersonas.byName("Average"),
			frame = CFrame.new(fixture.ORIGIN),
			rng = Random.new(1),
		}),
		body = {
			model = rig,
			humanoid = rig:FindFirstChildOfClass("Humanoid") :: Humanoid,
			root = rig:FindFirstChild("HumanoidRootPart") :: BasePart,
		},
	}
end

-- Wait out the human's arrival protection, so a hit can land.
function brainFixture.waitUnprotected(human: Player)
	fixture.waitUntil(function()
		local character = human.Character
		return character ~= nil and not Protection.isActive(character)
	end, UNPROTECTED_TIMEOUT_SEC)
end

function brainFixture.close(opened: Brain?)
	if opened then
		opened.brain:destroy()
		fixture.close(opened.duel)
	end
end

return brainFixture
