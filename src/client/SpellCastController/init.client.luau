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
--       test). Out of sight: nothing is drained or relayed and the shroud
--       breaks with "Blocked". While charging, the shroud dims to say so.
--   2c. A spell its player puts down (`placeAheadStuds`) stops here until they
--       tap: SpellPlacing asks where and comes back with the spot.
--       One that finds its own place (`placeNearStuds`) gets the best clear spot
--       round the caster here, and goes on.
--   3. CastAction.castSpecific — validates, drains the client reservoir,
--      runs the predicted executor pass and fires `SpellResolved`.
--   4. Relay every accepted cast over SpellCastServer. The server is the
--      only VM that applies damage, grants shields or places a wall; the
--      predicted run here draws the cast cue and nothing else.
--
-- The HUD (SpellMenuGui) owns the gesture, the charge shroud and the
-- feedback (fired flash, fizzle sound). It hands the cast here through
-- the `RequestCast` BindableFunction and reads the result back, so the
-- coordinator never resolves a target or touches a remote itself.
----------------------------------------------------------------------

local Players           = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService        = game:GetService("RunService")

local Logger        = require(ReplicatedStorage.Shared.Core.Logger)
local CastAction    = require(ReplicatedStorage.Shared.CastAction)
local SpellRegistry = require(ReplicatedStorage.Shared.SpellRegistry)
local Arena = require(ReplicatedStorage.Shared.GameMode.Arena)
local AutoTarget = require(ReplicatedStorage.Shared.Skills.AutoTarget)
local CharacterRefs = require(ReplicatedStorage.Shared.Skills.CharacterRefs)
local LineOfSight = require(ReplicatedStorage.Shared.Skills.LineOfSight)
local PlaceSpot = require(ReplicatedStorage.Shared.Skills.PlaceSpot)
local SkillConstants = require(ReplicatedStorage.Shared.Skills.SkillConstants)
local SpellExecutor = require(ReplicatedStorage.Shared.SpellExecutor)
local ChargeShroudVfx = require(ReplicatedStorage.Shared.Vfx.StatusVisuals.ChargeShroudVfx)
local FizzleSound = require(script.Parent.FizzleSound)
local PlayerSession = require(script.Parent.PlayerSession)
local SpellPlacing = require(script.Parent.SpellPlacing)
local TargetChoice = require(script.Parent.TargetChoice)

local spellCastRemote = ReplicatedStorage.Shared.SpellCast.Remotes.SpellCastServer :: RemoteEvent
local requestCast     = script:WaitForChild("RequestCast") :: BindableFunction

local log     = Logger.new("SpellCastController")
local player  = Players.LocalPlayer
local session = PlayerSession.get()

-- How often the charging shroud re-tests sight to the target.
local SIGHT_CHECK_INTERVAL_SEC = 0.1

-- What the menu gets back from a request. `name` is the spell that went
-- out; `reason` is why one didn't.
export type CastRequestResult = {
	ok: boolean,
	name: string?,
	reason: string?,
	-- The spell waits for the player to put it down.
	placing: boolean?,
}

-- The enemy to lock, chosen by the shared AutoTarget rule from this
-- client's view of who else is here and which arena each of them is in, or
-- the rival's plant this player tapped.
local function findAutoTarget(character: Model, needsSight: boolean): (Model?, boolean)
	local others: { AutoTarget.Participant } = {}
	for _, other in Players:GetPlayers() do
		if other ~= player then
			table.insert(others, { arenaId = Arena.idOf(other), character = other.Character })
		end
	end
	return AutoTarget.find(character, Arena.idOf(player), others, needsSight, TargetChoice.current())
end

-- `spot` is where a placed spell goes. Without one the player is asked for it,
-- unless `atOnce`, which leaves it to the server: where the caster stands.
local function castSpell(color: string, tier: number, spot: Vector3?, atOnce: boolean?): CastRequestResult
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
	local spec = SpellRegistry.forCaster(specOrErr :: SpellRegistry.Spec, character)

	if spec.placeAheadStuds and not spot and not atOnce then
		if SpellExecutor.isHeldByFreeze(spec, character) then
			return { ok = false, reason = SkillConstants.FROZEN_REFUSAL_REASON }
		end
		local size = spec.skill.deliveryParams.size
		SpellPlacing.begin({
			aheadStuds = spec.placeAheadStuds,
			footprint = if typeof(size) == "Vector3" then Vector2.new(size.X, size.Z) else nil,
			place = function(at: Vector3): boolean
				return castSpell(color, tier, at).ok
			end,
		})
		log:info(string.format("placing %s", spec.name))
		return { ok = false, name = spec.name, placing = true }
	end

	if spec.placeNearStuds and not spot then
		local camera = workspace.CurrentCamera
		local heading = if camera then camera.CFrame.LookVector else character:GetPivot().LookVector
		local root = CharacterRefs.rootOf(character)
		spot = PlaceSpot.pick(character, heading, spec.placeNearStuds, root and root.AssemblyLinearVelocity)
		if not spot then
			log:info(string.format("%s: no clear spot, so it goes where the caster stands", spec.name))
		end
	end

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
			ChargeShroudVfx.showBlocked(character)
			return { ok = false, reason = SkillConstants.SIGHT_REFUSAL_REASON }
		end
	end

	local result = CastAction.castSpecific(
		color :: CastAction.Color,
		tier,
		session.energyReservoirs,
		character,
		target or spot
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
		spellCastRemote:FireServer(result.cast.color, result.cast.tier, target or spot)
	end
	local name = if result.cast then result.cast.name else spec.name
	log:info(string.format("cast: %s (t%d) -> %s", name, tier, if target then target.Name elseif spot then tostring(spot) else "self"))
	return { ok = true, name = name }
end

requestCast.OnInvoke = function(color: any, tier: any, atOnce: any): CastRequestResult
	if typeof(color) ~= "string" or typeof(tier) ~= "number" then
		return { ok = false, reason = "malformed cast request" }
	end
	return castSpell(color, tier, nil, atOnce == true)
end

-- The server refused a cast this client had predicted. `debited` is true when
-- the ledger was charged all the same (the target died, or got out of range).
local refusalConnection = spellCastRemote.OnClientEvent:Connect(function(color: any, tier: any, reason: any, debited: any, balance: any)
	local outcome = CastAction.settleRefusal(
		color,
		tier,
		debited == true,
		session.energyReservoirs,
		if typeof(balance) == "number" then balance else nil
	)
	log:info(string.format("server refused %s t%s — %s; %s",
		tostring(color), tostring(tier), tostring(reason), outcome))
	-- Only the server saw this refusal; a local one is played by the spell
	-- menu, which reads the failed result.
	FizzleSound.play()
	if reason == SkillConstants.SIGHT_REFUSAL_REASON and player.Character then
		-- A round trip has passed: a shroud live now belongs to a later charge.
		ChargeShroudVfx.showBlocked(player.Character, true)
	end
end)

-- While an instant spell charges, show on the shroud that its target is out of
-- sight. The spell menu owns the shroud's life; this only marks it.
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
	local color, tier = ChargeShroudVfx.current(character)
	if not color or tier < 1 then
		return
	end
	local ok, spec = pcall(SpellRegistry.getSpell, color :: SpellRegistry.Color, tier)
	if not ok or not spec then
		return
	end
	local blocked = false
	if LineOfSight.requiresSight(SpellRegistry.forCaster(spec :: SpellRegistry.Spec, character)) then
		local target, seen = findAutoTarget(character, true)
		blocked = target ~= nil and not seen
	end
	ChargeShroudVfx.setBlocked(character, blocked)
end)

script.Destroying:Connect(function()
	refusalConnection:Disconnect()
	sightConnection:Disconnect()
end)

log:info("ready")
