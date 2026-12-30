--!strict

----------------------------------------------------------------------
-- CastRequest
----------------------------------------------------------------------
-- One SpellCastServer fire, from the rate limit to the reply. Every refusal
-- is answered: the caster's client has already drained its reservoir and
-- drawn the cast, so it is told why, and whether the ledger kept the cost.
--
-- In a module, with the remote and the limiter passed in, so a test can read
-- the reply a client would get (SpellCastService is a Script).
----------------------------------------------------------------------

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local SkillConstants = require(ReplicatedStorage.Shared.Skills.SkillConstants)
local CastPipeline = require(script.Parent.CastPipeline)

export type Request = {
	actorId: number,
	character: Model?,
	-- Untrusted, as they came off the wire.
	color: any,
	tier: any,
	target: any,
	-- The player whose client predicted this cast.
	predictedBy: Player?,
}

export type Hooks = {
	-- Spends a rate-limit token; false when there is none.
	allow: () -> boolean,
	-- Sends the refusal to the casting client.
	-- `balance` is the ledger's amount of that colour, sent only when the
	-- refusal shows the client's prediction has drifted from it.
	reply: (color: string, tier: number, reason: string, debited: boolean, balance: number?) -> (),
	-- Logs a refusal that is not ordinary play.
	report: (reason: string) -> (),
}

local CastRequest = {}

function CastRequest.handle(request: Request, hooks: Hooks)
	local ok: boolean, reason: string?, quiet: boolean?, debited: boolean?, balance: number? =
		false, nil, false, false, nil
	if hooks.allow() then
		ok, reason, quiet, debited, balance = CastPipeline.cast(
			request.actorId,
			request.character,
			request.color,
			request.tier,
			request.target,
			request.predictedBy
		)
	else
		reason = SkillConstants.RATE_LIMIT_REFUSAL_REASON
	end
	if ok then
		return
	end

	local said = reason or SkillConstants.CAST_FAILED_REFUSAL_REASON
	if not quiet then
		hooks.report(said)
	end
	-- A color or tier of the wrong type came from no client of ours, and names
	-- nothing to refund.
	if typeof(request.color) == "string" and typeof(request.tier) == "number" then
		hooks.reply(request.color, request.tier, said, debited == true, balance)
	end
end

return CastRequest
