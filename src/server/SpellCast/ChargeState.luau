--!strict

----------------------------------------------------------------------
-- ChargeState
----------------------------------------------------------------------
-- The writer of the two charge attributes `ChargeShroudController` draws
-- from. Takes a Model, so a player's character and a server-owned rig
-- show a charge the same way. Validation is the caller's:
-- ChargeStateService checks a client's payload before calling.
--
-- It also remembers, per model, how long the latest charge was held: for
-- the duel warning while it is open (`current`), and for CastPipeline's
-- hold check, open or finished (`heldFor` / `spend`).
----------------------------------------------------------------------

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local SkillConstants = require(ReplicatedStorage.Shared.Skills.SkillConstants)

local COLOR_ATTR = SkillConstants.CHARGE_COLOR_ATTR
local TIER_ATTR  = SkillConstants.CHARGE_TIER_ATTR

type Hold = {
	color: string,
	tier: number,
	startedAt: number,
	-- Nil while the charge is open.
	endedAt: number?,
	-- When its holder was last seen unable to pay for the spell warned of.
	unpaidAt: number?,
	-- A cast has been paid for with it.
	spent: boolean,
	destroying: RBXScriptConnection,
}

local holds: { [Model]: Hold } = {}

local ChargeState = {}

-- Drop what is remembered about `model`'s latest charge, so the next `set`
-- starts a new one. The attributes are not touched.
function ChargeState.forget(model: Model)
	local hold = holds[model]
	if hold then
		hold.destroying:Disconnect()
		holds[model] = nil
	end
end

-- `model` is winding up `color` and has reached `tier` (0 = not yet T1).
function ChargeState.set(model: Model, color: string, tier: number)
	local hold = holds[model]
	if hold and hold.endedAt == nil and hold.color == color then
		hold.tier = tier
	else
		ChargeState.forget(model)
		holds[model] = {
			color = color,
			tier = tier,
			startedAt = os.clock(),
			spent = false,
			destroying = model.Destroying:Connect(function()
				ChargeState.forget(model)
			end),
		}
	end
	model:SetAttribute(COLOR_ATTR, color)
	model:SetAttribute(TIER_ATTR, tier)
end

-- End the charge. `finalTier` is the tier released (0 = cancelled); nil
-- removes it too, for a model that died or is leaving.
--
-- Tier first, colour second, and the order is load-bearing:
-- ChargeShroudController reads the tier on the frame the colour clears to
-- decide between the release flash and a quiet collapse. Clearing the
-- colour first would leave it reading a tier that is already gone, and
-- every cast would look like a cancel.
function ChargeState.finish(model: Model, finalTier: number?)
	if finalTier == nil then
		ChargeState.forget(model)
	else
		local hold = holds[model]
		if hold and hold.endedAt == nil then
			hold.endedAt = os.clock()
		end
	end
	model:SetAttribute(TIER_ATTR, finalTier)
	model:SetAttribute(COLOR_ATTR, nil)
end

-- The open charge on `model`, or nil. `startedAt` is this server's os.clock().
function ChargeState.current(model: Model): { color: string, tier: number, startedAt: number }?
	local hold = holds[model]
	if not hold or hold.endedAt ~= nil then
		return nil
	end
	return { color = hold.color, tier = hold.tier, startedAt = hold.startedAt }
end

-- How long `model`'s latest charge of `color` was held, and how long ago it
-- ended (0 while open). Nil when there is none, or a cast already used it.
function ChargeState.heldFor(model: Model, color: string): (number?, number)
	local hold = holds[model]
	if not hold or hold.spent or hold.color ~= color then
		return nil, 0
	end
	local now = os.clock()
	local endedAt = hold.endedAt or now
	return endedAt - hold.startedAt, now - endedAt
end

-- The open charge's holder cannot pay for the warned spell now (ChargeWarning).
function ChargeState.markUnpaid(model: Model)
	local hold = holds[model]
	if hold and hold.endedAt == nil then
		hold.unpaidAt = os.clock()
	end
end

-- How much of the latest charge was held with the mana for the warned spell.
-- `math.huge` when the holder was never seen without it.
function ChargeState.paidFor(model: Model): number
	local hold = holds[model]
	if not hold or not hold.unpaidAt then
		return math.huge
	end
	return (hold.endedAt or os.clock()) - hold.unpaidAt
end

-- A cast was paid for with the latest charge: it pays for no other.
function ChargeState.spend(model: Model)
	local hold = holds[model]
	if hold then
		hold.spent = true
	end
end

-- Test seam: the latest charge began `seconds` earlier than it did.
function ChargeState.devBackdate(model: Model, seconds: number)
	local hold = holds[model]
	if hold then
		hold.startedAt -= seconds
	end
end

return ChargeState
