--!strict

----------------------------------------------------------------------
-- ChargeStateService
----------------------------------------------------------------------
-- Publishes "this player is winding up a spell" to everyone else.
--
-- The client that is charging tells the server which colour it is holding
-- and which tier it has reached; this service validates that and, through
-- ChargeState, writes it as two attributes on the character Model. Because the
-- character is server-owned, those writes replicate to every client for
-- free, and `client/Vfx/ChargeShroudController` on each of them draws the
-- shroud. No fan-out RemoteEvent, no per-frame traffic — see
-- SkillConstants.CHARGE_COLOR_ATTR for the full argument, and
-- wiki/systems/ChargeCast.md for the shape of the gesture.
--
-- **Its own file, not a branch in SpellCastService.** Different remote,
-- different lifecycle, and a different trust posture: a cast changes
-- health and mana and is validated accordingly, whereas a charge state
-- moves nothing but pixels. Folding a purely cosmetic broadcast into the
-- handler that debits the energy ledger would put the two on one rate
-- limit and one rejection path for no reason.
--
-- **Trust.** A client that lies about its charge draws a wrong-sized ball
-- over its own head; the spell it eventually casts is priced by
-- SpellCastService against EnergyLedger as before. In a duel the time a
-- charge was open also counts: CastPipeline refuses a held spell that was
-- not charged, and ChargeWarning (run from here) warns the caster's rival.
-- Both are timed on this server, from when `start` arrived. What is enforced
-- here is that the payload is well-formed — a real colour, a real tier for that colour —
-- so a malformed fire can't write junk onto a replicated character.
--
-- Every rejection drops the request and logs; nothing throws, so one bad
-- payload can never take the handler down for other players.
----------------------------------------------------------------------

local Players           = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService        = game:GetService("RunService")

local ChargeWarningConstants = require(ReplicatedStorage.Shared.SpellCast.ChargeWarningConstants)
local Logger           = require(ReplicatedStorage.Shared.Core.Logger)
local Colors           = require(ReplicatedStorage.Shared.Core.Colors)
local SkillConstants   = require(ReplicatedStorage.Shared.Skills.SkillConstants)

local SpellCastConstants = require(script.Parent.SpellCastConstants)
local SpellCastValidation = require(script.Parent.SpellCastValidation)
local RateLimiter        = require(script.Parent.Parent.Utility.RateLimiter)
local RejectionLog       = require(script.Parent.Parent.Utility.RejectionLog)
local ChargeState        = require(script.Parent.ChargeState)
local ChargeWarning      = require(script.Parent.ChargeWarning)

local log = Logger.new("ChargeStateService")

local chargeRemote = ReplicatedStorage.Shared.SpellCast.Remotes.ChargeState :: RemoteEvent

local COLOR_ATTR = SkillConstants.CHARGE_COLOR_ATTR

local VALID_PHASES: { [string]: true } = { start = true, tier = true, ["end"] = true }

local chargeLimiter = RateLimiter.new(
	SpellCastConstants.CHARGE_BURST_CAPACITY,
	SpellCastConstants.CHARGE_REFILL_PER_SEC
)

local rejectionLog = RejectionLog.new()

local function reject(player: Player, reason: string)
	if rejectionLog:allows(player.UserId, reason) then
		log:warn(string.format("rejected ChargeState from %s — %s", player.Name, reason))
	end
end

chargeRemote.OnServerEvent:Connect(function(player: Player, phase: any, color: any, tier: any)
	if not chargeLimiter:consume(player) then
		reject(player, "rate limit")
		return
	end

	if typeof(phase) ~= "string" or not VALID_PHASES[phase :: string] then
		reject(player, "invalid phase")
		return
	end

	local character = player.Character
	if not character then
		-- Ordinary during the respawn gap — a charge in flight when the
		-- caster dies arrives with nothing to write to. Silent.
		return
	end

	if phase == "end" then
		-- A bad tier still ends the charge, as a cancel: dropping the whole
		-- message would leave the shroud up.
		local finalTier = SpellCastValidation.chargeTier(nil, tier)
		if finalTier == nil then
			reject(player, "invalid end tier")
		end
		ChargeState.finish(character, finalTier or 0)
		return
	end

	if typeof(color) ~= "string" or not Colors.isSpellColor(color :: string) then
		reject(player, "invalid color")
		return
	end
	local validatedColor = color :: string

	local validatedTier = SpellCastValidation.chargeTier(validatedColor :: any, tier)
	if validatedTier == nil then
		reject(player, "invalid tier")
		return
	end

	if phase == "start" then
		-- A new press is a new hold, even if the last one's `end` was lost.
		ChargeState.forget(character)
		ChargeState.set(character, validatedColor, validatedTier)
		return
	end

	-- phase == "tier". A tier update for a colour nobody is holding is an
	-- out-of-order fire (or a client skipping `start`); drop it rather than
	-- inventing a charge from a mid-sequence message.
	if character:GetAttribute(COLOR_ATTR) ~= validatedColor then
		reject(player, "tier update without an open charge")
		return
	end
	ChargeState.set(character, validatedColor, validatedTier)
end)

-- A dead or despawning player must never leave a shroud behind. The
-- character being destroyed takes its attributes with it, but a *death*
-- does not — the rig stays in the workspace, and without this the shroud
-- would hang over the corpse until respawn.
local function bindCharacter(character: Model)
	local humanoid = character:FindFirstChildOfClass("Humanoid")
	if humanoid then
		humanoid.Died:Connect(function()
			ChargeState.finish(character)
		end)
	end
end

local function bindPlayer(player: Player)
	player.CharacterAdded:Connect(bindCharacter)
	player.CharacterRemoving:Connect(function(character: Model)
		ChargeState.finish(character)
	end)
	if player.Character then
		bindCharacter(player.Character)
	end
end

for _, player in Players:GetPlayers() do
	bindPlayer(player)
end
Players.PlayerAdded:Connect(bindPlayer)
Players.PlayerRemoving:Connect(function(player: Player)
	chargeLimiter:forget(player)
	rejectionLog:forget(player.UserId)
	if player.Character then
		ChargeState.finish(player.Character)
	end
end)

local sinceWarningCheck = 0
RunService.Heartbeat:Connect(function(dt: number)
	sinceWarningCheck += dt
	if sinceWarningCheck >= ChargeWarningConstants.CHECK_INTERVAL_SEC then
		sinceWarningCheck = 0
		ChargeWarning.update()
	end
end)

log:info("ChargeStateService ready — charge shroud state replicating via character attributes")
