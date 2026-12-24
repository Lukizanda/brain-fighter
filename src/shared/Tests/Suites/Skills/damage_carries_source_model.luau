--!strict

----------------------------------------------------------------------
-- damage_carries_source_model — who dealt the hit
----------------------------------------------------------------------
-- A damage result names the Model that dealt it, so an attacker that is
-- not a Player (a server-owned rig) can be identified. A player's hit
-- still reports the Player, plus their character as that Model.
----------------------------------------------------------------------

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")

local SkillEffects = require(ReplicatedStorage.Shared.Skills.SkillEffects)

local START_HEALTH = 100
local HIT_AMOUNT = 10
-- Well clear of the arena.
local TEST_ALTITUDE_Y = 600
-- Long enough for the BindableEvent to be delivered.
local SETTLE_SEC = 0.15

type Hit = {
	sourcePlayer: Player?,
	sourceModel: Model?,
}

type Ctx = {
	rigs: { Model },
	rigSource: Model?,
	playerSource: Model?,
	player: Player?,
	rigHit: Hit?,
	playerHit: Hit?,
}

local function makeRig(name: string): (Model, Humanoid)
	local model = Instance.new("Model")
	model.Name = name
	local hum = Instance.new("Humanoid")
	hum.MaxHealth = START_HEALTH
	hum.Health = START_HEALTH
	hum.Parent = model
	local hrp = Instance.new("Part")
	hrp.Name = "HumanoidRootPart"
	hrp.Anchored = true
	hrp.CanCollide = false
	hrp.Transparency = 1
	hrp.CFrame = CFrame.new(0, TEST_ALTITUDE_Y, 0)
	hrp.Parent = model
	model.Parent = workspace
	return model, hum
end

-- Hit a fresh stub rig from `source` and report what the sink announced.
local function hitFrom(source: Model, ctx: Ctx): Hit?
	local targetModel, targetHum = makeRig("SourceModel_Target")
	table.insert(ctx.rigs, targetModel)

	local hit: Hit? = nil
	local damagedEvent = ServerScriptService.Server.Health.Events.PlayerDamaged :: BindableEvent
	local conn = damagedEvent.Event:Connect(function(sourcePlayer: Player?, hum: Humanoid, result: any)
		if hum == targetHum then
			hit = { sourcePlayer = sourcePlayer, sourceModel = result.sourceModel }
		end
	end)

	SkillEffects.apply({ kind = "damage", amount = HIT_AMOUNT } :: any, targetHum, source, "damage_carries_source_model")

	task.wait(SETTLE_SEC)
	conn:Disconnect()
	return hit
end

return {
	name = "damage_carries_source_model",

	setup = function(ctx: Ctx)
		ctx.rigs = {}

		local rigSource = makeRig("SourceModel_Rig")
		table.insert(ctx.rigs, rigSource)
		ctx.rigSource = rigSource
		ctx.rigHit = hitFrom(rigSource, ctx)

		local player = Players:GetPlayers()[1]
		ctx.player = player
		ctx.playerSource = player and player.Character
		if ctx.playerSource then
			ctx.playerHit = hitFrom(ctx.playerSource :: Model, ctx)
		end
	end,

	verify = function(ctx: Ctx): (boolean, string?)
		local rigHit = ctx.rigHit
		if not rigHit then
			return false, "rig-sourced hit never reached PlayerDamaged"
		end
		if rigHit.sourceModel ~= ctx.rigSource then
			return false, "rig-sourced hit reported sourceModel = " .. tostring(rigHit.sourceModel)
		end
		if rigHit.sourcePlayer ~= nil then
			return false, "rig-sourced hit reported a source player"
		end

		if not ctx.playerSource then
			return false, "no player character to source a hit from"
		end
		local playerHit = ctx.playerHit
		if not playerHit then
			return false, "player-sourced hit never reached PlayerDamaged"
		end
		if playerHit.sourcePlayer ~= ctx.player then
			return false, "player-sourced hit reported source player = " .. tostring(playerHit.sourcePlayer)
		end
		if playerHit.sourceModel ~= ctx.playerSource then
			return false, "player-sourced hit reported sourceModel = " .. tostring(playerHit.sourceModel)
		end

		return true, "rig hit carried its Model; player hit carried the Player and character"
	end,

	teardown = function(ctx: Ctx)
		for _, rig in ctx.rigs or {} do
			rig:Destroy()
		end
	end,
}
