--!strict

----------------------------------------------------------------------
-- rescale_keeps_health_fraction — a new max health is not a hit
----------------------------------------------------------------------
-- `applyDamage.rescale` changes max health and keeps the health fraction,
-- raising or lowering, without announcing damage or a kill. A dead or
-- missing target and a nonsense max are refused.
----------------------------------------------------------------------

local ServerScriptService = game:GetService("ServerScriptService")

local applyDamage = require(ServerScriptService.Server.Health.Scripts.HealthService.applyDamage)

local START_MAX = 200
local START_HEALTH = 50
local RAISED_MAX = 600
local LOWERED_MAX = 100
local TOLERANCE = 0.01
-- Long enough for a BindableEvent to be delivered.
local SETTLE_SEC = 0.15

type Ctx = {
	instances: { Instance },
	connections: { RBXScriptConnection },
	failures: { string },
}

local function makeRig(ctx: Ctx): Humanoid
	local model = Instance.new("Model")
	model.Name = "Rescale_Rig"
	local humanoid = Instance.new("Humanoid")
	humanoid.MaxHealth = START_MAX
	humanoid.Health = START_HEALTH
	humanoid.Parent = model
	model.Parent = workspace
	table.insert(ctx.instances, model)
	return humanoid
end

local function expect(ctx: Ctx, condition: boolean, message: string)
	if not condition then
		table.insert(ctx.failures, message)
	end
end

local function near(actual: number, expected: number): boolean
	return math.abs(actual - expected) <= TOLERANCE
end

return {
	name = "rescale_keeps_health_fraction",

	setup = function(ctx: Ctx)
		ctx.instances = {}
		ctx.connections = {}
		ctx.failures = {}
	end,

	run = function(ctx: Ctx)
		local humanoid = makeRig(ctx)
		local announced = 0
		local lowestHealth = humanoid.Health
		local events = ServerScriptService.Server.Health.Events
		for _, event in { events.PlayerDamaged :: BindableEvent, events.PlayerEliminated :: BindableEvent } do
			table.insert(ctx.connections, event.Event:Connect(function(_, target: Humanoid)
				if target == humanoid then
					announced += 1
				end
			end))
		end
		table.insert(ctx.connections, humanoid.HealthChanged:Connect(function(health: number)
			lowestHealth = math.min(lowestHealth, health)
		end))

		local raised = applyDamage.rescale({ targetHumanoid = humanoid, maxHealth = RAISED_MAX })
		task.wait(SETTLE_SEC)
		expect(ctx, raised ~= nil, "raise was refused")
		expect(ctx, humanoid.MaxHealth == RAISED_MAX, "raise left max at " .. humanoid.MaxHealth)
		expect(ctx, near(humanoid.Health, RAISED_MAX * START_HEALTH / START_MAX), "raise left health at " .. humanoid.Health)
		expect(ctx, lowestHealth >= START_HEALTH, "health dipped to " .. lowestHealth .. " during a raise")

		applyDamage.rescale({ targetHumanoid = humanoid, maxHealth = LOWERED_MAX })
		task.wait(SETTLE_SEC)
		expect(ctx, humanoid.MaxHealth == LOWERED_MAX, "lowering left max at " .. humanoid.MaxHealth)
		expect(ctx, near(humanoid.Health, LOWERED_MAX * START_HEALTH / START_MAX), "lowering left health at " .. humanoid.Health)

		expect(ctx, announced == 0, "rescale announced damage or a kill " .. announced .. " time(s)")

		for _, badMax in { 0, -LOWERED_MAX, 0 / 0, math.huge } do
			local result = applyDamage.rescale({ targetHumanoid = humanoid, maxHealth = badMax })
			expect(ctx, result == nil and humanoid.MaxHealth == LOWERED_MAX, "accepted max health " .. tostring(badMax))
		end

		expect(ctx, applyDamage.rescale({ targetHumanoid = nil, maxHealth = RAISED_MAX }) == nil, "accepted a nil target")

		local removed = makeRig(ctx)
		removed.Parent = nil
		expect(ctx, applyDamage.rescale({ targetHumanoid = removed, maxHealth = RAISED_MAX }) == nil, "accepted a removed target")

		local dead = makeRig(ctx)
		dead.Health = 0
		expect(ctx, applyDamage.rescale({ targetHumanoid = dead, maxHealth = RAISED_MAX }) == nil, "accepted a dead target")
		expect(ctx, dead.Health == 0 and dead.MaxHealth == START_MAX, "changed a dead target")
	end,

	verify = function(ctx: Ctx): (boolean, string?)
		if #ctx.failures > 0 then
			return false, table.concat(ctx.failures, "; ")
		end
		return true, "fraction kept both ways, nothing announced, bad targets refused"
	end,

	teardown = function(ctx: Ctx)
		for _, connection in ctx.connections or {} do
			connection:Disconnect()
		end
		for _, instance in ctx.instances or {} do
			instance:Destroy()
		end
	end,
}
