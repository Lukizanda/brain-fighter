--!strict

----------------------------------------------------------------------
-- SpellCastController
----------------------------------------------------------------------
-- The client's cast path: turns a (color, tier) request from the spell
-- menu into a predicted cast and the relay that asks the server to run
-- the authoritative one.
--
--   1. Look the spell up — whether an enemy lock is needed depends on
--      the spell, not the colour (blue Shield is a self-buff).
--   2. Resolve the target, at release rather than at press: a 3 s T3
--      charge is long enough for the world to move.
--   2b. An instant spell needs line of sight (LineOfSight, the server's own
--       test). Out of sight: nothing is drained or relayed and the orb
--       breaks with "Blocked". While charging, the orb dims to say so.
--   3. CastAction.castSpecific — validates, drains the client reservoir,
--      runs the predicted executor pass and fires `SpellResolved`.
--   4. Relay every accepted cast over SpellCastServer. The server is the
--      only VM that applies damage, grants shields or places a wall; the
--      predicted run here draws the cast cue and nothing else.
--
-- The HUD (SpellMenuGui) owns the gesture, the charge orb and the
-- feedback (fired flash, fizzle sound). It hands the cast here through
-- the `RequestCast` BindableFunction and reads the result back, so the
-- coordinator never resolves a target or touches a remote itself.
----------------------------------------------------------------------

local CollectionService = game:GetService("CollectionService")
local Players           = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService        = game:GetService("RunService")
local SoundService      = game:GetService("SoundService")

local Logger        = require(ReplicatedStorage.Shared.Core.Logger)
local CastAction    = require(ReplicatedStorage.Shared.CastAction)
local SpellRegistry = require(ReplicatedStorage.Shared.SpellRegistry)
local NPCConstants  = require(ReplicatedStorage.Shared.NPC.NPCConstants)
local HealthConstants = require(ReplicatedStorage.Shared.Health.HealthConstants)
local LineOfSight = require(ReplicatedStorage.Shared.Skills.LineOfSight)
local SkillConstants = require(ReplicatedStorage.Shared.Skills.SkillConstants)
local VfxConfig = require(ReplicatedStorage.Shared.Vfx.VfxConfig)
local ChargeOrbVfx = require(ReplicatedStorage.Shared.Vfx.StatusVisuals.ChargeOrbVfx)
local PlayerSession = require(script.Parent.PlayerSession)

local spellCastRemote = ReplicatedStorage.Shared.SpellCast.Remotes.SpellCastServer :: RemoteEvent
local requestCast     = script:WaitForChild("RequestCast") :: BindableFunction

local log     = Logger.new("SpellCastController")
local player  = Players.LocalPlayer
local session = PlayerSession.get()

-- The Boss-system boss is named this in workspace and is not tagged NPC.
local BOSS_MODEL_NAME = "Boss"

-- How often the charging orb re-tests sight to the target.
local SIGHT_CHECK_INTERVAL_SEC = 0.1

-- For a refusal that only the server saw; a local one is played by the
-- spell menu, which reads the failed result.
local blockedSound = Instance.new("Sound")
blockedSound.SoundId = VfxConfig.SFX.fizzle
blockedSound.PlaybackSpeed = VfxConfig.SFX.FIZZLE_PLAYBACK_SPEED
blockedSound.Parent = SoundService

-- What the menu gets back from a request. `name` is the spell that went
-- out; `reason` is why one didn't.
export type CastRequestResult = {
	ok: boolean,
	name: string?,
	reason: string?,
}

-- The enemy to lock: a living Model within
-- SpellRegistry.AUTO_TARGET_RANGE_STUDS of the character, or nil. With
-- `needsSight`, the nearest one the caster can see; when none is visible,
-- the nearest hidden one with `seen = false`, so the caller can say
-- "Blocked". Otherwise simply the nearest. Candidates: NPC-tagged models,
-- Damageable-tagged models (the lobby's TargetDummy — it was never a
-- candidate before 2026-09-09, so attack spells fizzled in the lobby), and
-- the Boss-system boss, which is neither tagged.
local function findAutoTarget(character: Model, needsSight: boolean): (Model?, boolean)
	local hrp = character:FindFirstChild("HumanoidRootPart")
	if not hrp or not hrp:IsA("BasePart") then
		return nil, false
	end
	local origin = (hrp :: BasePart).Position

	local candidates: { { model: Model, distance: number } } = {}
	local listed: { [Instance]: true } = {}

	local function consider(model: Instance)
		if listed[model] or not model:IsA("Model") or model == character then
			return
		end
		listed[model] = true
		local h = model:FindFirstChildOfClass("Humanoid")
		if not h or h.Health <= 0 then
			return
		end
		local dist = (model:GetPivot().Position - origin).Magnitude
		if dist < SpellRegistry.AUTO_TARGET_RANGE_STUDS then
			table.insert(candidates, { model = model, distance = dist })
		end
	end

	for _, npc in CollectionService:GetTagged(NPCConstants.TAG_NPC) do
		consider(npc)
	end

	for _, damageable in CollectionService:GetTagged(HealthConstants.DAMAGEABLE_TAG) do
		consider(damageable)
	end

	local boss = workspace:FindFirstChild(BOSS_MODEL_NAME)
	if boss then
		consider(boss)
	end

	table.sort(candidates, function(a, b)
		return a.distance < b.distance
	end)
	local nearest = candidates[1]
	if not nearest then
		return nil, false
	end
	if not needsSight then
		return nearest.model, true
	end
	for _, candidate in candidates do
		if LineOfSight.canSee(character, candidate.model) then
			return candidate.model, true
		end
	end
	return nearest.model, false
end

local function castSpell(color: string, tier: number): CastRequestResult
	local character = player.Character
	if not character then
		log:warn("cast requested but no character")
		return { ok = false, reason = "no character" }
	end

	local lookupOk, specOrErr = pcall(SpellRegistry.getSpell, color :: SpellRegistry.Color, tier)
	if not lookupOk then
		log:warn(string.format("cast fizzle (%s t%d) — %s", color, tier, tostring(specOrErr)))
		return { ok = false, reason = tostring(specOrErr) }
	end
	local spec = specOrErr :: SpellRegistry.Spec

	local target: Model? = nil
	if SpellRegistry.needsEnemyTarget(spec) then
		local needsSight = LineOfSight.requiresSight(spec)
		local found, seen = findAutoTarget(character, needsSight)
		target = found
		if not target then
			log:info(string.format("cast fizzle (%s) — no target in range", spec.name))
			return { ok = false, reason = "no target in range" }
		end
		if needsSight and not seen then
			log:info(string.format("cast fizzle (%s) — no line of sight to %s", spec.name, target.Name))
			ChargeOrbVfx.showBlocked(character)
			return { ok = false, reason = SkillConstants.SIGHT_REFUSAL_REASON }
		end
	end

	local result = CastAction.castSpecific(
		color :: CastAction.Color,
		tier,
		session.energyReservoirs,
		character,
		target
	)
	if not result.ok then
		log:info(string.format("cast fizzle: %s", result.reason or "?"))
		return { ok = false, reason = result.reason }
	end

	-- Relay every accepted cast. Offensive spells need it because the
	-- server owns every rig's Health; self-buffs because the shield pool
	-- is read by applyDamage server-side; Stone Wall because a
	-- client-spawned Part can't block the server-owned boss.
	if result.cast then
		spellCastRemote:FireServer(result.cast.color, result.cast.tier, target)
	end
	local name = if result.cast then result.cast.name else spec.name
	log:info(string.format("cast: %s (t%d) -> %s", name, tier, if target then target.Name else "self"))
	return { ok = true, name = name }
end

requestCast.OnInvoke = function(color: any, tier: any): CastRequestResult
	if typeof(color) ~= "string" or typeof(tier) ~= "number" then
		return { ok = false, reason = "malformed cast request" }
	end
	return castSpell(color, tier)
end

-- The server refused a cast this client had predicted.
local refusalConnection = spellCastRemote.OnClientEvent:Connect(function(color: any, tier: any, reason: any)
	if reason ~= SkillConstants.SIGHT_REFUSAL_REASON then
		return
	end
	log:info(string.format("server refused %s t%s — no line of sight; refunding", tostring(color), tostring(tier)))
	CastAction.refund(color, tier, session.energyReservoirs)
	blockedSound:Play()
	if player.Character then
		-- A round trip has passed: an orb live now belongs to a later charge.
		ChargeOrbVfx.showBlocked(player.Character, true)
	end
end)

-- While an instant spell charges, show on the orb that its target is out of
-- sight. The spell menu owns the orb's life; this only marks it.
local sinceSightCheck = 0
local sightConnection = RunService.Heartbeat:Connect(function(dt: number)
	sinceSightCheck += dt
	if sinceSightCheck < SIGHT_CHECK_INTERVAL_SEC then
		return
	end
	sinceSightCheck = 0

	local character = player.Character
	if not character then
		return
	end
	local color, tier = ChargeOrbVfx.current(character)
	if not color or tier < 1 then
		return
	end
	local ok, spec = pcall(SpellRegistry.getSpell, color :: SpellRegistry.Color, tier)
	if not ok or not spec then
		return
	end
	local blocked = false
	if LineOfSight.requiresSight(spec :: SpellRegistry.Spec) then
		local target, seen = findAutoTarget(character, true)
		blocked = target ~= nil and not seen
	end
	ChargeOrbVfx.setBlocked(character, blocked)
end)

script.Destroying:Connect(function()
	refusalConnection:Disconnect()
	sightConnection:Disconnect()
	blockedSound:Destroy()
end)

log:info("ready")
