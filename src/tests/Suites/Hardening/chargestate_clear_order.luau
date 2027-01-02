--!strict

----------------------------------------------------------------------
-- chargestate_clear_order — the charge attributes on any Model
----------------------------------------------------------------------
-- `ChargeState.finish` must write the tier BEFORE it clears the colour:
-- ChargeShroudController reads the tier on the frame the colour clears, and
-- the other order makes every release look like a cancel. Asserted on the
-- order of AttributeChanged, for a release (tier stays readable) and for
-- a clear (`set` then `finish` leaves no charge attribute behind).
----------------------------------------------------------------------

local ReplicatedStorage   = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")

local SkillConstants = require(ReplicatedStorage.Shared.Skills.SkillConstants)
local ChargeState    = require(ServerScriptService.Server.SpellCast.ChargeState)

local COLOR_ATTR = SkillConstants.CHARGE_COLOR_ATTR
local TIER_ATTR  = SkillConstants.CHARGE_TIER_ATTR

local COLOR = "red"
local HELD_TIER = 1
-- Differs from the held tier, so the release write raises its own change.
local RELEASED_TIER = 2
local SETTLE_SEC = 0.15

type Result = {
	setColor: any,
	setTier: any,
	order: { string },
	color: any,
	tier: any,
}

type Ctx = {
	models: { Model },
	release: Result,
	clear: Result,
}

local function runFinish(ctx: Ctx, finalTier: number?): Result
	local model = Instance.new("Model")
	model.Name = "HardeningChargeRig"
	model.Parent = workspace
	table.insert(ctx.models, model)

	ChargeState.set(model, COLOR, HELD_TIER)
	local setColor, setTier = model:GetAttribute(COLOR_ATTR), model:GetAttribute(TIER_ATTR)
	-- Let the set's own changes be delivered before listening.
	task.wait(SETTLE_SEC)

	local order: { string } = {}
	local conn = model.AttributeChanged:Connect(function(name: string)
		table.insert(order, name)
	end)
	ChargeState.finish(model, finalTier)
	task.wait(SETTLE_SEC)
	conn:Disconnect()

	return {
		setColor = setColor,
		setTier = setTier,
		order = order,
		color = model:GetAttribute(COLOR_ATTR),
		tier = model:GetAttribute(TIER_ATTR),
	}
end

return {
	name = "chargestate_clear_order",

	setup = function(ctx: Ctx)
		ctx.models = {}
	end,

	run = function(ctx: Ctx)
		ctx.release = runFinish(ctx, RELEASED_TIER)
		ctx.clear = runFinish(ctx, nil)
	end,

	verify = function(ctx: Ctx): (boolean, string?)
		for label, result in { release = ctx.release, clear = ctx.clear } do
			if result.setColor ~= COLOR or result.setTier ~= HELD_TIER then
				return false, string.format("%s: set wrote color=%s tier=%s",
					label, tostring(result.setColor), tostring(result.setTier))
			end
			if result.order[1] ~= TIER_ATTR or result.order[2] ~= COLOR_ATTR then
				return false, string.format("%s: finish changed [%s], expected tier then colour",
					label, table.concat(result.order, ", "))
			end
			if result.color ~= nil then
				return false, string.format("%s: colour still %s after finish", label, tostring(result.color))
			end
		end
		if ctx.release.tier ~= RELEASED_TIER then
			return false, "released tier not left readable: " .. tostring(ctx.release.tier)
		end
		if ctx.clear.tier ~= nil then
			return false, "finish with no tier left tier=" .. tostring(ctx.clear.tier)
		end
		return true, "tier written before colour cleared; a clear leaves no charge attributes"
	end,

	teardown = function(ctx: Ctx)
		for _, model in ctx.models or {} do
			model:Destroy()
		end
	end,
}
