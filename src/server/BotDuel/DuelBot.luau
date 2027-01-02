--!strict

----------------------------------------------------------------------
-- DuelBot
----------------------------------------------------------------------
-- The duel bot's brain: Think -> Pop -> Memorize -> Decide -> Charge (and
-- cast) -> Think, with movement alongside and Frozen and Dead overriding.
-- Decide turns into Hunt when a shot is paid for but the human is out of
-- sight: it walks to where it could see a slightly stale fix of them.
-- The round opens face to face, so its first think is done on the run: to
-- the nearest spot the human cannot see.
-- It plays through the same server paths a player does: `BlockConsume`,
-- the energy ledger and `CastPipeline`, under its combatant's id.
--
-- One per duel, so what it remembers (fairness timers) outlives a rig.
-- `tick` never yields and reads no clock of its own: every wait is a
-- deadline against the `now` it is given, so there is nothing to cancel
-- when it is destroyed.
----------------------------------------------------------------------

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")

local Dictionary = require(ReplicatedStorage.Shared.Dictionary)
local BlockShoot = require(ReplicatedStorage.Shared.BlockShoot)
local BotDuelTags = require(ReplicatedStorage.Shared.BotDuel.BotDuelTags)
local BotVocabulary = require(ReplicatedStorage.Shared.Playtest.BotVocabulary)
local ChargingWall = require(ReplicatedStorage.Shared.Skills.ChargingWall)
local Colors = require(ReplicatedStorage.Shared.Core.Colors)
local Combatant = require(ReplicatedStorage.Shared.GameMode.Combatant)
local LineOfSight = require(ReplicatedStorage.Shared.Skills.LineOfSight)
local Logger = require(ReplicatedStorage.Shared.Core.Logger)
local Plants = require(ReplicatedStorage.Shared.Skills.Plants)
local PlaytestPersonas = require(ReplicatedStorage.Shared.Playtest.PlaytestPersonas)
local Pootunia = require(ReplicatedStorage.Shared.Skills.Pootunia)
local PootuniaBomb = require(ReplicatedStorage.Shared.Skills.PootuniaBomb)
local PootuniaConstants = require(ReplicatedStorage.Shared.Vfx.PootuniaConstants)
local SkillBuffs = require(ReplicatedStorage.Shared.Skills.SkillBuffs)
local SkillConstants = require(ReplicatedStorage.Shared.Skills.SkillConstants)
local SpellRegistry = require(ReplicatedStorage.Shared.SpellRegistry)
local Storm = require(ReplicatedStorage.Shared.Skills.Storm)
local WordBuffer = require(ReplicatedStorage.Shared.WordBuffer)

local server = ServerScriptService.Server
local BlockConsume = require(server.BlockShoot.BlockConsume)
local CastPipeline = require(server.SpellCast.CastPipeline)
local ChargeState = require(server.SpellCast.ChargeState)
local EnergyLedger = require(server.Economy.EnergyLedger)

local C = require(script.Parent.BotDuelConstants)
local BotMovement = require(script.Parent.BotMovement)
local BotShield = require(script.Parent.BotShield)
local BotSenses = require(script.Parent.BotSenses)

local log = Logger.new("DuelBot")

export type Body = { model: Model, humanoid: Humanoid, root: BasePart }

export type State = "think" | "pop" | "memorize" | "decide" | "charge" | "hunt"

export type Params = {
	arenaId: string,
	session: any,
	combatant: Combatant.Combatant,
	persona: PlaytestPersonas.Persona,
	-- The arena Model's pivot, read at round start.
	frame: CFrame,
	rng: Random?,
	-- Test seam: defaults to `CastPipeline.cast`.
	cast: any?,
}

type Charge = { color: string, tier: number, startedAt: number, releaseAt: number, shown: number, plant: Model? }

local DuelBot = {}
DuelBot.__index = DuelBot

export type DuelBot = typeof(setmetatable(
	{} :: {
		_arenaId: string,
		_session: any,
		_combatant: Combatant.Combatant,
		_persona: PlaytestPersonas.Persona,
		_frame: CFrame,
		_rng: Random,
		_castThrough: any,
		_movement: BotMovement.BotMovement,
		_buffer: WordBuffer.WordBuffer,
		state: State,
		-- When the current wait ends; nil before a think has been timed.
		_deadline: number?,
		_queue: { BotVocabulary.Pick },
		_nextTapAt: number,
		_blindTries: number,
		-- The last search found no word from where it stands, and how many
		-- in a row have.
		_roaming: boolean,
		_misses: number,
		-- The walk to a vantage, when to take a new fix, whether the shot in
		-- hand was gone looking for, and when it may look again.
		_route: { Vector3 }?,
		_rescoutAt: number,
		_hunted: boolean,
		_noHuntUntil: number,
		-- The run for cover the round opens with: not yet planned, and the
		-- walk itself.
		_opening: boolean,
		_openingRoute: { Vector3 }?,
		_nextDecideAt: number,
		_charge: Charge?,
		_lastNow: number?,
		-- Fairness memory.
		_humanHumanoid: Humanoid?,
		_humanDead: boolean,
		_humanRespawnedAt: number,
		-- Its last slow or freeze, and its last Frost Nip.
		_lastFreezeAt: number,
		_lastFrostNipAt: number,
		_lastOpenerAt: number,
		-- The dodge: when to flip, once the human has been seen charging.
		_humanCharging: boolean,
		_dodgeAt: number?,
		-- Its answer to the human's Inferno.
		_shield: BotShield.BotShield,
		-- Its last Charging Wall; the human's wall it has noticed, when it
		-- will step aside, and until when that outranks standing still.
		_lastWallAt: number,
		_seenWall: BasePart?,
		_evadeAt: number?,
		_evadeUntil: number,
		-- The human's storm it stands in, and when it starts to walk out.
		_seenStorm: BasePart?,
		_leaveStormAt: number,
		-- The bomb coming down on it, and when it starts to walk out: nil when
		-- it did not notice it.
		_seenBomb: BasePart?,
		_leaveBombAt: number?,
		-- The human's plant, and from when it may spend a shot on it: nil when
		-- it did not notice it, or has shot at it already.
		_seenPlant: Model?,
		_shootPlantAt: number?,
	},
	DuelBot
))

function DuelBot.new(params: Params): DuelBot
	local rng = params.rng or Random.new()
	return setmetatable({
		_arenaId = params.arenaId,
		_session = params.session,
		_combatant = params.combatant,
		_persona = params.persona,
		_frame = params.frame,
		_rng = rng,
		_castThrough = params.cast or CastPipeline.cast,
		_movement = BotMovement.new(params.frame, rng),
		_buffer = WordBuffer.new(),
		state = "think" :: State,
		_deadline = nil :: number?,
		_queue = {},
		_nextTapAt = 0,
		_blindTries = 0,
		_roaming = false,
		_misses = 0,
		_route = nil :: { Vector3 }?,
		_rescoutAt = 0,
		_hunted = false,
		_noHuntUntil = -math.huge,
		_opening = true,
		_openingRoute = nil :: { Vector3 }?,
		_nextDecideAt = 0,
		_charge = nil :: Charge?,
		_lastNow = nil :: number?,
		_humanHumanoid = nil :: Humanoid?,
		_humanDead = false,
		_humanRespawnedAt = -math.huge,
		_lastFreezeAt = -math.huge,
		_lastFrostNipAt = -math.huge,
		_lastOpenerAt = -math.huge,
		_humanCharging = false,
		_dodgeAt = nil :: number?,
		_shield = BotShield.new(rng),
		_lastWallAt = -math.huge,
		_seenWall = nil :: BasePart?,
		_evadeAt = nil :: number?,
		_evadeUntil = -math.huge,
		_seenStorm = nil :: BasePart?,
		_leaveStormAt = 0,
		_seenBomb = nil :: BasePart?,
		_leaveBombAt = nil :: number?,
		_seenPlant = nil :: Model?,
		_shootPlantAt = nil :: number?,
	}, DuelBot)
end

----------------------------------------------------------------------
-- The human
----------------------------------------------------------------------

function DuelBot._human(self: DuelBot): (Model?, Humanoid?, BasePart?)
	local player = self._session:getPlayers()[1]
	local character: Model? = player and player.Character
	if not character then
		return nil, nil, nil
	end
	local humanoid = character:FindFirstChildOfClass("Humanoid")
	local root = character:FindFirstChild("HumanoidRootPart")
	return character, humanoid, if root and root:IsA("BasePart") then root else nil
end

function DuelBot._seesHuman(self: DuelBot, body: Body): boolean
	local character = self:_human()
	return character ~= nil and LineOfSight.canSee(body.model, character)
end

-- A new or revived humanoid is a respawn.
function DuelBot._watchHuman(self: DuelBot, now: number)
	local _, humanoid = self:_human()
	if not humanoid then
		return
	end
	local alive = humanoid.Health > 0
	if alive and (self._humanDead or (self._humanHumanoid ~= nil and self._humanHumanoid ~= humanoid)) then
		self._humanRespawnedAt = now
	end
	self._humanHumanoid = humanoid
	self._humanDead = not alive
end

----------------------------------------------------------------------
-- Verbs
----------------------------------------------------------------------

-- Take `block` through the consume path and keep its letter.
function DuelBot.pop(self: DuelBot, body: Body, block: Model): boolean
	if self._buffer:isFull() then
		return false
	end
	-- Read before the block stops existing.
	local letter, color = BlockShoot.readBlock(block)
	local ok, reason = BlockConsume.consume({
		id = self._combatant.UserId,
		arenaId = self._arenaId,
		character = body.model,
	}, block)
	if not ok then
		log:infoThrottled("pop", C.REPLAN_SEC, string.format("[%s] pop refused: %s", self._arenaId, tostring(reason)))
		return false
	end
	if letter and color then
		self._buffer:append(letter:upper(), color :: any)
	end
	return true
end

-- Swap neighbouring tiles until they spell nothing, so the ledger really
-- fizzles the memorize.
function DuelBot._spoil(self: DuelBot)
	local buffer = self._buffer
	for i = 1, buffer:size() - 1 do
		buffer:reorder(i, i + 1)
		if not Dictionary.isSpellable(buffer:asWord()) then
			return
		end
		buffer:reorder(i + 1, i)
	end
end

-- Bank what is buffered. Returns true when the ledger accepted the word.
function DuelBot.memorize(self: DuelBot, spoiled: boolean): boolean
	if self._buffer:size() == 0 then
		return false
	end
	if spoiled then
		self:_spoil()
	end
	local verdict = EnergyLedger.reportMemorize(self._combatant.UserId, self._buffer:tiles(), false)
	self._buffer:clear()
	log:info(string.format("[%s] memorized %s", self._arenaId,
		if verdict.ok then tostring(verdict.word) else "nothing: " .. tostring(verdict.reason)))
	return verdict.ok
end

function DuelBot.mana(self: DuelBot): { [string]: number }
	local ceiling = EnergyLedger.snapshot(self._combatant.UserId).ceiling
	local mana: { [string]: number } = {}
	for _, color in Colors.SPELL_COLORS do
		mana[color] = ceiling[color] or 0
	end
	return mana
end

-- The spell as this rig casts it: the duel version, in a duel.
local function spellFor(body: Body, color: string, tier: number): any
	return SpellRegistry.forCaster(SpellRegistry.getSpell(color :: any, tier), body.model)
end

local function hasEffect(spec: any, kind: string): boolean
	for _, effect in spec.skill.onImpact do
		if effect.kind == kind then
			return true
		end
	end
	return false
end

-- Stone Wall as a duel casts it: no target to pass, but aimed all the same.
local function isChargingWall(spec: any): boolean
	return spec.skill.delivery == "charging_wall"
end

-- Flame Cloak. The bot does not know how to run at anyone yet, so it never
-- casts it (wiki/design/flame-cloak.md stage 3).
local function isCloak(spec: any): boolean
	return spec.skill.delivery == "cloak"
end

-- Blizzard: it needs no line of sight.
local function isStorm(spec: any): boolean
	return spec.skill.delivery == "storm"
end

local function slowsOrFreezes(spec: any): boolean
	return hasEffect(spec, "chill") or hasEffect(spec, "freeze")
end

-- The slow with a longer gap of its own. A storm's slow is not one: it can be
-- walked out of.
local function isFrostNip(spec: any): boolean
	return hasEffect(spec, "chill") and not isStorm(spec)
end

-- One Shield tap as this rig casts it: its price, absorb and life.
local function shieldTap(body: Body): (number, number, number)
	local spec: any = spellFor(body, C.SHIELD_SPELL.color, C.SHIELD_SPELL.tier)
	for _, effect in spec.skill.onImpact do
		if effect.kind == "shield" then
			return spec.cost, effect.amount, effect.durationSec
		end
	end
	error("the bot's shield spell grants no shield")
end

-- Seconds until the fairness gaps let it cast this again; 0 or less is now.
function DuelBot._iceWait(self: DuelBot, spec: any, now: number): number
	if not slowsOrFreezes(spec) then
		return 0
	end
	local wait = self._lastFreezeAt + C.FREEZE_INTERVAL_SEC - now
	return if isFrostNip(spec) then math.max(wait, self._lastFrostNipAt + C.FROST_NIP_INTERVAL_SEC - now) else wait
end

-- Can the spell reach the human from here: range, and nothing solid between.
function DuelBot._reaches(self: DuelBot, spec: any, body: Body): boolean
	if not SpellRegistry.needsEnemyTarget(spec) and not isChargingWall(spec) then
		return true
	end
	local character, humanoid, root = self:_human()
	if not character or not humanoid or not root or humanoid.Health <= 0 then
		return false
	end
	local distance = (root.Position - body.root.Position).Magnitude
	if distance > SpellRegistry.AUTO_TARGET_RANGE_STUDS then
		return false
	end
	if isStorm(spec) then
		return true
	end
	-- The server's own sight rule, so an instant spell is never released
	-- just to be refused.
	if LineOfSight.requiresSight(spec) then
		return LineOfSight.canSee(body.model, character)
	end
	-- A shot flies straight: no point loosing it into cover or short.
	if spec.skill.delivery == "projectile" then
		local params = spec.skill.deliveryParams
		if distance > params.speed * params.lifetimeSec then
			return false
		end
	end
	if isChargingWall(spec) then
		local params = spec.skill.deliveryParams
		if distance > params.placeDistanceStuds + params.maxTravelStuds then
			return false
		end
	end
	return BotSenses.hasLine(body.root.Position, root.Position, { body.model, character })
end

-- May the bot cast this now: reach, sight and the fairness rules. Says
-- nothing about the price.
function DuelBot.may(self: DuelBot, spec: any, body: Body, now: number): boolean
	if isCloak(spec) then
		return false
	end
	if isChargingWall(spec) and now - self._lastWallAt < C.WALL_INTERVAL_SEC then
		return false
	end
	if SpellRegistry.needsEnemyTarget(spec) or isChargingWall(spec) then
		if now - self._humanRespawnedAt < C.RESPAWN_MERCY_SEC then
			return false
		end
		if self:_iceWait(spec, now) > 0 then
			return false
		end
		if spec.name == C.COMBO_FINISHER and now - self._lastOpenerAt < C.COMBO_LOCK_SEC then
			return false
		end
	end
	return self:_reaches(spec, body)
end

-- Can this shot reach the human's plant from here, with time enough left on it
-- to be worth the mana.
function DuelBot._reachesPlant(self: DuelBot, spec: any, body: Body, plant: Model): boolean
	local marker = Plants.markerOf(plant)
	local root = plant.PrimaryPart
	local humanoid = plant:FindFirstChildOfClass("Humanoid")
	if not marker or not root or not humanoid or humanoid.Health <= 0 then
		return false
	end
	local endsAt = marker:GetAttribute(PootuniaConstants.Attribute.ENDS_AT)
	if type(endsAt) ~= "number" or endsAt - workspace:GetServerTimeNow() < C.PLANT_SHOT_MIN_LEFT_SEC then
		return false
	end
	local params = spec.skill.deliveryParams
	-- The human often stands inside their own bulb. They are not in its way: the
	-- shot meets the bulb first.
	local ignore: { Instance } = { body.model, plant }
	local character = self:_human()
	if character then
		table.insert(ignore, character)
	end
	return (root.Position - body.root.Position).Magnitude <= params.speed * params.lifetimeSec
		and BotSenses.hasLine(body.root.Position, root.Position, ignore)
end

-- Where a shot at `target` is loosed: off by up to the aim error, level.
-- Nil for anything but a projectile.
function DuelBot._aimPoint(self: DuelBot, spec: any, target: Model): Vector3?
	if spec.skill.delivery ~= "projectile" then
		return nil
	end
	local root = target:FindFirstChild("HumanoidRootPart")
	local centre = if root and root:IsA("BasePart") then root.Position else target:GetPivot().Position
	local angle = self._rng:NextNumber() * 2 * math.pi
	-- The root spreads the points evenly over the disc.
	local radius = math.sqrt(self._rng:NextNumber()) * C.AIM_ERROR_STUDS
	return centre + Vector3.new(math.cos(angle) * radius, 0, math.sin(angle) * radius)
end

-- Release a spell, without a windup, at the human or at `plant`. Refused when
-- `may` says no.
function DuelBot.cast(self: DuelBot, body: Body, color: string, tier: number, now: number, plant: Model?): boolean
	local spec: any = spellFor(body, color, tier)
	if not plant and not self:may(spec, body, now) then
		return false
	end
	local target = plant
	if not target and SpellRegistry.needsEnemyTarget(spec) then
		target = (self:_human())
	end
	local aimPoint = if target then self:_aimPoint(spec, target) else nil
	local ok, reason = self._castThrough(self._combatant.UserId, body.model, color, tier, target, nil, aimPoint)
	if not ok then
		log:info(string.format("[%s] cast refused: %s", self._arenaId, tostring(reason)))
		return false
	end
	if target and slowsOrFreezes(spec) then
		self._lastFreezeAt = now
		if isFrostNip(spec) then
			self._lastFrostNipAt = now
		end
	end
	if spec.name == C.COMBO_OPENER then
		self._lastOpenerAt = now
	end
	if isChargingWall(spec) then
		self._lastWallAt = now
	end
	-- One shot it went looking for buys the human some peace.
	if self._hunted and target and not plant then
		self._hunted = false
		self._noHuntUntil = now + C.HUNT_COOLDOWN_SEC
	end
	return true
end

-- Is it time to shoot the human's plant: noticed, paid for and in reach.
function DuelBot._wantsPlant(self: DuelBot, body: Body, mana: { [string]: number }, now: number): boolean
	local plant, from = self._seenPlant, self._shootPlantAt
	if not plant or not from or now < from then
		return false
	end
	local spec: any = spellFor(body, C.PLANT_SHOT.color, C.PLANT_SHOT.tier)
	return mana[spec.color] >= spec.cost and self:_reachesPlant(spec, body, plant)
end

-- The persona's choice; C.PLANT_SHOT itself means the human's plant is what to
-- shoot. `ignoreRules` asks what it would cast if nothing
-- but the price stood in the way, leaving out a slow or freeze whose
-- gap outlasts DECIDE_WAIT_SEC: holding out for that is standing idle.
function DuelBot.choose(self: DuelBot, body: Body, now: number, ignoreRules: boolean?): PlaytestPersonas.CastChoice?
	local mana = self:mana()
	local _, humanHumanoid = self:_human()
	local function can(color: string, tier: number): boolean
		local spec: any = spellFor(body, color, tier)
		local needed = spec.cost
		-- A Frost Nip leaves the blue for its Shield taps banked.
		if isFrostNip(spec) then
			needed += C.SHIELD_TAPS * (shieldTap(body))
		end
		if mana[color] < needed then
			return false
		end
		if ignoreRules then
			return not isCloak(spec) and self:_iceWait(spec, now) <= C.DECIDE_WAIT_SEC
		end
		return self:may(spec, body, now)
	end
	-- chooseCast was written against the boss: its boss is the human here.
	local choice = self._persona.chooseCast({
		mana = mana,
		hp = body.humanoid.Health,
		shield = SkillBuffs.getShield(body.humanoid),
		bossAmped = humanHumanoid ~= nil and SkillBuffs.hasBuff(humanHumanoid, "damageAmp"),
		bossHp = if humanHumanoid then humanHumanoid.Health / math.max(humanHumanoid.MaxHealth, 1) else 1,
		planted = Pootunia.plantOf(body.model) ~= nil,
		can = can,
	})
	-- Before a shot at the human, but not before healing itself.
	if not ignoreRules and (not choice or choice.color == C.PLANT_SHOT.color) and self:_wantsPlant(body, mana, now) then
		return C.PLANT_SHOT
	end
	-- Not something to hold out or go hunting for, so never under `ignoreRules`.
	if not choice and not ignoreRules and body.humanoid.Health > C.SAVE_GREEN_AT_HP
		and mana[C.WALL_SHOT.color] >= C.WALL_MIN_GREEN
		and can(C.WALL_SHOT.color, C.WALL_SHOT.tier) then
		return C.WALL_SHOT
	end
	if not choice and not ignoreRules and can(C.STORM_SHOT.color, C.STORM_SHOT.tier) and not self:_seesHuman(body) then
		return C.STORM_SHOT
	end
	if not choice and can(C.SPARE_SHOT.color, C.SPARE_SHOT.tier) then
		return C.SPARE_SHOT
	end
	return choice
end

----------------------------------------------------------------------
-- States
----------------------------------------------------------------------

function DuelBot._think(self: DuelBot)
	self.state = "think"
	self._deadline = nil
	self._roaming = false
	self._route = nil
	self._hunted = false
	table.clear(self._queue)
end

-- Drop a charge the way a released-early press does: a quiet collapse.
function DuelBot._cancelCharge(self: DuelBot, body: Body)
	if self._charge then
		self._charge = nil
		ChargeState.finish(body.model, 0)
		self.state = "decide"
		self._deadline = nil
	end
end

function DuelBot._tickThink(self: DuelBot, body: Body, now: number)
	local persona = self._persona
	local deadline = self._deadline
	if not deadline then
		local search = persona.searchBaseSec + persona.searchPerLetterSec * persona.typicalLen
		self._deadline = now + search * C.SEARCH_TIME_SCALE
		return
	end
	if now < deadline then
		return
	end
	local head = body.model:FindFirstChild("Head")
	local eye = if head and head:IsA("BasePart") then head.Position else body.root.Position
	local _, _, humanRoot = self:_human()
	local visible = BotSenses.visibleBlocks(
		body.model, eye, self._arenaId, self._frame, humanRoot and humanRoot.Position)
	local plan = BotVocabulary.plan(
		persona,
		visible,
		self:mana(),
		self._rng,
		C.PLAN_LENGTH_TRIES
	)
	if not plan then
		self._misses += 1
		if self._misses >= C.CLEAR_AFTER_MISSES then
			self:_clearLetter(body, visible)
		end
		-- Nothing to spell: spend what is banked before searching again.
		if self:choose(body, now, true) then
			self.state = "decide"
			self._deadline = nil
		else
			-- Cover may be hiding the letters: walk on and look again.
			self._deadline = now + C.REPLAN_SEC
			self._roaming = true
		end
		return
	end
	self._misses = 0
	self._buffer:clear()
	self._queue = plan.picks
	self._blindTries = 0
	self._nextTapAt = now
	self._roaming = false
	self.state = "pop"
	log:info(string.format("[%s] going for '%s'", self._arenaId, plan.word))
end

-- Pop one letter it cannot use and throw it away, so another takes its
-- place: with nobody popping them, the letters in sight stay unspellable.
-- `visible` already leaves out what the human has a right to.
function DuelBot._clearLetter(self: DuelBot, body: Body, visible: { BotVocabulary.Visible })
	local entry = visible[self._rng:NextInteger(1, math.max(#visible, 1))]
	if entry and self:pop(body, entry.model) then
		self._buffer:clear()
		self._misses = 0
		log:info(string.format("[%s] cleared an unusable %s", self._arenaId, entry.letter))
	end
end

function DuelBot._dropPlan(self: DuelBot, why: string)
	log:info(string.format("[%s] word dropped: %s", self._arenaId, why))
	self._buffer:clear()
	self:_think()
end

function DuelBot._tickPop(self: DuelBot, body: Body, now: number)
	if now < self._nextTapAt then
		return
	end
	local pick = self._queue[1]
	if not pick then
		self.state = "memorize"
		self._deadline = now + C.MEMORIZE_SEC
		return
	end
	if not pick.model:IsDescendantOf(workspace) then
		self:_dropPlan("a block was taken")
		return
	end
	local _, _, humanRoot = self:_human()
	local humans = BotSenses.nearestBlock(self._arenaId, humanRoot and humanRoot.Position)
	if not BotSenses.mayTake(self._frame, pick.model, humans) then
		self:_dropPlan("the human wants that block")
		return
	end
	local head = body.model:FindFirstChild("Head")
	local eye = if head and head:IsA("BasePart") then head.Position else body.root.Position
	if BotSenses.canSeeBlock(eye, body.model, pick.model) and self:pop(body, pick.model) then
		table.remove(self._queue, 1)
		self._blindTries = 0
		self._nextTapAt = now + 1 / self._persona.tapsPerSec
		return
	end
	self._blindTries += 1
	if self._blindTries >= C.MAX_BLIND_TRIES then
		self:_dropPlan("cannot get at a block")
	end
end

function DuelBot._tickDecide(self: DuelBot, body: Body, now: number)
	if now < self._nextDecideAt then
		return
	end
	local deadline = self._deadline
	if not deadline then
		deadline = now + C.DECIDE_WAIT_SEC
		self._deadline = deadline
	end
	local choice = self:choose(body, now)
	if choice then
		local hold = SpellRegistry.chargeTimeFor(choice.tier)
		self._charge = {
			color = choice.color,
			tier = choice.tier,
			startedAt = now,
			releaseAt = now + (if hold > 0 then hold + C.FULL_CHARGE_SHOW_SEC else C.TAP_WINDUP_SEC),
			shown = 0,
			plant = if choice == C.PLANT_SHOT then self._seenPlant else nil,
		}
		self.state = "charge"
		ChargeState.set(body.model, choice.color, 0)
		return
	end
	local wanted = self:choose(body, now, true)
	if wanted and self:_shouldHunt(wanted, body, now) then
		self.state = "hunt"
		self._deadline = now + C.HUNT_MAX_SEC
		self._route = nil
		self._rescoutAt = now
		return
	end
	-- Wait only for a shot that is paid for and not yet allowed.
	if now >= (deadline :: number) or not wanted then
		self:_think()
	end
end

-- Paid for, but out of the human's sight, and it has left them long enough.
function DuelBot._shouldHunt(
	self: DuelBot,
	wanted: PlaytestPersonas.CastChoice,
	body: Body,
	now: number
): boolean
	local _, humanoid = self:_human()
	if not humanoid or humanoid.Health <= 0 then
		return false
	end
	if now < self._noHuntUntil or now - self._humanRespawnedAt < C.HUNT_AFTER_RESPAWN_SEC then
		return false
	end
	local spec: any = spellFor(body, wanted.color, wanted.tier)
	return not self:_reaches(spec, body)
end

-- The walk to a spot that can see `fix`, or failing that the nearest to it.
function DuelBot._vantageRoute(self: DuelBot, body: Body, character: Model, fix: Vector3): { Vector3 }?
	local head = body.model:FindFirstChild("Head")
	local eyeLift = if head and head:IsA("BasePart") then head.Position - body.root.Position else Vector3.zero
	local ignore: { Instance } = { body.model, character }
	return self._movement:route(body.root.Position, function(point: Vector3, walked: number): number
		local distance = (fix - point).Magnitude
		if distance > C.HUNT_MAX_RANGE_STUDS or not BotSenses.hasLine(point + eyeLift, fix, ignore) then
			return C.HUNT_NO_SIGHT_PENALTY + distance
		end
		return walked + math.max(0, C.BAND_MIN_STUDS - distance)
	end, ignore)
end

-- The walk to the nearest spot the human cannot see; nil when it is hidden
-- already or there is nothing to hide behind.
function DuelBot._coverRoute(self: DuelBot, body: Body): { Vector3 }?
	local character, _, root = self:_human()
	if not character or not root then
		return nil
	end
	local ignore: { Instance } = { body.model, character }
	local eye = root.Position
	if not BotSenses.hasLine(eye, body.root.Position, ignore) then
		return nil
	end
	local route = self._movement:route(body.root.Position, function(point: Vector3, walked: number): number
		return if BotSenses.hasLine(eye, point, ignore) then C.HUNT_NO_SIGHT_PENALTY + walked else walked
	end, ignore)
	if not route or BotSenses.hasLine(eye, route[#route], ignore) then
		return nil
	end
	return route
end

-- Plans the opening run on the round's first tick, then walks it. False once
-- it is over.
function DuelBot._runsForCover(self: DuelBot, body: Body, now: number): boolean
	if self._opening then
		self._opening = false
		self._openingRoute = self:_coverRoute(body)
		log:info(string.format("[%s] opening: %s", self._arenaId,
			if self._openingRoute then "running for cover" else "no cover to run for"))
	end
	local route = self._openingRoute
	if not route then
		return false
	end
	if self._movement:follow(body, route, now) ~= "moving" then
		self._openingRoute = nil
		return false
	end
	return true
end

function DuelBot._tickHunt(self: DuelBot, body: Body, now: number)
	local character, _, root = self:_human()
	local wanted = self:choose(body, now, true)
	if not wanted or not character or not root or now >= (self._deadline or now) then
		self:_think()
		return
	end
	local spec: any = spellFor(body, wanted.color, wanted.tier)
	if self:_reaches(spec, body) then
		self._movement:stop(body)
		self._hunted = true
		self.state = "decide"
		self._deadline = nil
		return
	end
	if now >= self._rescoutAt then
		self._rescoutAt = now + C.HUNT_RESCOUT_SEC
		self._route = self:_vantageRoute(body, character, root.Position)
	end
	local route = self._route
	if route and self._movement:follow(body, route, now) == "stuck" then
		self._route = nil
		self._rescoutAt = now
	end
end

function DuelBot._tickCharge(self: DuelBot, body: Body, now: number)
	local charge = self._charge
	if not charge then
		self.state = "decide"
		return
	end
	-- The shroud climbs tier by tier, as a player's does.
	local reached = charge.shown
	while reached < charge.tier and now - charge.startedAt >= SpellRegistry.chargeTimeFor(reached + 1) do
		reached += 1
	end
	if reached ~= charge.shown then
		charge.shown = reached
		ChargeState.set(body.model, charge.color, reached)
	end
	if now < charge.releaseAt then
		return
	end

	local spec: any = spellFor(body, charge.color, charge.tier)
	-- An instant spell is never loosed at a human out of sight: the charge
	-- collapses instead. The same holds for every other rule.
	local plant = charge.plant
	if plant then
		-- One go at each plant, whether or not the shot gets away.
		self._shootPlantAt = nil
	end
	local allowed = if plant then self:_reachesPlant(spec, body, plant) else self:may(spec, body, now)
	if not allowed then
		self:_cancelCharge(body)
	else
		self._charge = nil
		ChargeState.finish(body.model, charge.tier)
		self:cast(body, charge.color, charge.tier, now, plant)
		self.state = "decide"
		self._deadline = nil
	end
	self._nextDecideAt = now + C.CAST_GAP_SEC
end

-- The persona's reaction to seeing the human wind up.
function DuelBot._tickDodge(self: DuelBot, now: number)
	local character = self:_human()
	local charging = character ~= nil and character:GetAttribute(SkillConstants.CHARGE_COLOR_ATTR) ~= nil
	if charging and not self._humanCharging and self._rng:NextNumber() < self._persona.reactChance then
		self._dodgeAt = now + self._persona.reactDelaySec
	end
	self._humanCharging = charging
	if self._dodgeAt and now >= self._dodgeAt then
		self._dodgeAt = nil
		self._movement:dodge(now)
	end
end

-- The human's Inferno: tap Shield when BotShield says so, dropping its own
-- charge if that would be too late to wait for.
function DuelBot._watchShield(self: DuelBot, body: Body, now: number)
	local cost, absorb, durationSec = shieldTap(body)
	local color, tier = C.SHIELD_SPELL.color, C.SHIELD_SPELL.tier
	local taps = self._shield:taps({
		now = now,
		persona = self._persona,
		human = (self:_human()),
		seesHuman = function()
			return self:_seesHuman(body)
		end,
		pool = SkillBuffs.getShield(body.humanoid),
		blue = self:mana()[color],
		tapAbsorb = absorb,
		tapCost = cost,
		releaseAt = if self._charge then self._charge.releaseAt else nil,
	})
	if taps == 0 then
		return
	end
	self:_cancelCharge(body)
	for _ = 1, taps do
		if self:cast(body, color, tier, now) then
			self._shield:raised(now, durationSec)
		end
	end
end

-- The same reaction to a wall about to run it over: notice it or not, and
-- after the persona's delay step off the lane by the nearer side.
function DuelBot._watchWall(self: DuelBot, body: Body, now: number)
	local threat = ChargingWall.threatTo(body.model, body.root.Position)
	if not threat then
		self._evadeAt = nil
		return
	end
	if threat.wall ~= self._seenWall then
		self._seenWall = threat.wall
		self._evadeAt = if self._rng:NextNumber() < self._persona.reactChance
			then now + self._persona.reactDelaySec
			else nil
	end
	local evadeAt = self._evadeAt
	if not evadeAt or now < evadeAt then
		return
	end
	self._evadeAt = nil
	local clear = threat.clearAt + C.EVADE_MARGIN_STUDS
	local side = if threat.across < 0 then -1 else 1
	local near = threat.right * side * (clear - math.abs(threat.across))
	local far = -threat.right * side * (clear + math.abs(threat.across))
	local character = self:_human()
	local ignore: { Instance } = { body.model, threat.wall }
	if character then
		table.insert(ignore, character)
	end
	if self._movement:sidestep(body.root.Position, near, far, ignore, now) then
		self._evadeUntil = now + C.EVADE_SEC
	end
end

-- Standing in the human's storm: after the persona's delay, walk out. It always notices this one, since it hurts.
function DuelBot._watchStorm(self: DuelBot, body: Body, now: number)
	local position = body.root.Position
	local threat = Storm.threatTo(body.model, position)
	if not threat then
		return
	end
	if threat.storm ~= self._seenStorm then
		self._seenStorm = threat.storm
		self._leaveStormAt = now + self._persona.reactDelaySec
	end
	if now >= self._leaveStormAt and now >= self._evadeUntil then
		self:_walkOut(body, threat.centre, threat.radius, now)
	end
end

-- The human's bomb coming down where it stands: noticed or not, once, as a wall
-- is, and then the same way out as from a storm. Its cloud hurts, so that one
-- it always notices.
function DuelBot._watchBomb(self: DuelBot, body: Body, now: number)
	-- Its own walks keep out of every cloud, and out of the circle of a bomb it
	-- is leaving: it is out well before the landing, and would stroll back in.
	local leaving = self._leaveBombAt ~= nil and now >= self._leaveBombAt
	local circles: { PootuniaBomb.Threat } = {}
	for _, circle in PootuniaBomb.circlesFor(body.model) do
		if circle.landed or (leaving and circle.bomb == self._seenBomb) then
			table.insert(circles, circle)
		end
	end
	self._movement:avoid(circles)
	local threat = PootuniaBomb.threatTo(body.model, body.root)
	if not threat then
		return
	end
	if threat.bomb ~= self._seenBomb then
		self._seenBomb = threat.bomb
		self._leaveBombAt = if self._rng:NextNumber() < self._persona.reactChance
			then now + self._persona.reactDelaySec
			else nil
	end
	if threat.landed and not self._leaveBombAt then
		self._leaveBombAt = now + self._persona.reactDelaySec
	end
	local leaveAt = self._leaveBombAt
	if leaveAt and now >= leaveAt and now >= self._evadeUntil then
		-- It turns to its next goal this far short of this one. A storm lasts long
		-- enough to try again; a bomb does not.
		self:_walkOut(body, threat.centre, threat.radius + C.GOAL_REACHED_STUDS, now)
	end
end

-- Leave this circle by the shortest way that is open.
function DuelBot._walkOut(self: DuelBot, body: Body, centre: Vector3, radius: number, now: number)
	local position = body.root.Position
	local offset = Vector3.new(position.X - centre.X, 0, position.Z - centre.Z)
	local clear = radius + C.EVADE_MARGIN_STUDS
	local exits: { Vector3 } = {}
	for index = 1, C.STORM_EXIT_HEADINGS do
		local angle = 2 * math.pi * index / C.STORM_EXIT_HEADINGS
		local heading = Vector3.new(math.cos(angle), 0, math.sin(angle))
		-- From `offset` along `heading` to the circle of radius `clear`.
		local along = offset:Dot(heading)
		table.insert(exits, heading * (math.sqrt(along * along + clear * clear - offset:Dot(offset)) - along))
	end
	table.sort(exits, function(a, b)
		return a.Magnitude < b.Magnitude
	end)
	local character = self:_human()
	local ignore: { Instance } = { body.model }
	if character then
		table.insert(ignore, character)
	end
	for _, exit in exits do
		if self._movement:sidestep(position, exit, exit, ignore, now) then
			self._evadeUntil = now + C.EVADE_SEC
			return
		end
	end
end

-- The human's plant: decide once, when it appears, whether to do anything
-- about it.
function DuelBot._watchPlant(self: DuelBot, body: Body, now: number)
	local found = Plants.hostileTo(body.model)[1]
	local plant = found and found.model
	if plant == self._seenPlant then
		return
	end
	self._seenPlant = plant
	self._shootPlantAt = if plant and self._rng:NextNumber() < self._persona.reactChance
		then now + self._persona.reactDelaySec
		else nil
end

-- Hurt, with a plant of its own standing: walk to it and stay. False when it
-- has no reason to, or no straight way there.
function DuelBot._staysByPlant(self: DuelBot, body: Body, ignore: { Instance }, now: number): boolean
	if body.humanoid.Health >= PlaytestPersonas.STAY_BY_PLANT_BELOW_HP then
		return false
	end
	local plant = Pootunia.plantOf(body.model)
	return plant ~= nil
		and self._movement:goBeside(body, plant:GetPivot().Position, PlaytestPersonas.BESIDE_PLANT_STUDS, ignore, now)
end

----------------------------------------------------------------------
-- Tick
----------------------------------------------------------------------

-- `body` is nil while there is no rig.
function DuelBot._advance(self: DuelBot, body: Body?, now: number)
	local elapsed = now - (self._lastNow or now)
	self._lastNow = now
	self:_watchHuman(now)

	-- Dead, or no round: the word and the charge go; banked energy stays.
	if not body or body.humanoid.Health <= 0 or not self._session:isActive() then
		if body then
			self:_cancelCharge(body)
		end
		self._charge = nil
		self._buffer:clear()
		self:_think()
		return
	end

	-- Frozen: nothing advances.
	if body.model:GetAttribute(SkillConstants.FROZEN_ATTRIBUTE) == true then
		self:_cancelCharge(body)
		self._movement:stop(body)
		if self._deadline then
			self._deadline += elapsed
		end
		self._nextTapAt += elapsed
		return
	end

	self:_watchShield(body, now)
	self:_watchWall(body, now)
	self:_watchStorm(body, now)
	self:_watchBomb(body, now)
	self:_watchPlant(body, now)
	local evading = now < self._evadeUntil
	if self.state == "think" then
		self:_tickThink(body, now)
		if self.state == "think" and not evading and self:_runsForCover(body, now) then
			return
		end
		-- It stands still while it thinks: the human's opening.
		if self.state == "think" and not self._roaming and not evading then
			self._movement:stop(body)
			return
		end
	elseif self.state == "pop" then
		self:_tickPop(body, now)
	elseif self.state == "memorize" then
		if now >= (self._deadline or now) then
			self:memorize(self._rng:NextNumber() < self._persona.invalidRate)
			self.state = "decide"
			self._deadline = nil
		end
	elseif self.state == "decide" then
		self:_tickDecide(body, now)
	elseif self.state == "charge" then
		self:_tickCharge(body, now)
	elseif self.state == "hunt" and not evading then
		self:_tickHunt(body, now)
	end

	self:_tickDodge(now)
	local character, _, humanRoot = self:_human()
	if evading and humanRoot then
		self._movement:update(body, humanRoot.Position, { body.model, character :: Model }, now)
	elseif self.state == "hunt" then
		return
	elseif self.state == "pop" or (self.state == "charge" and self._hunted) then
		-- Stay where the letters it wants, or the vantage it walked to, are
		-- in sight.
		self._movement:stop(body)
	elseif humanRoot then
		local ignore: { Instance } = { body.model, character :: Model }
		if not self:_staysByPlant(body, ignore, now) then
			self._movement:update(body, humanRoot.Position, ignore, now)
		end
	end
end

function DuelBot.tick(self: DuelBot, body: Body?, now: number)
	self:_advance(body, now)
	if body then
		body.model:SetAttribute(BotDuelTags.STATE_ATTRIBUTE, self.state)
	end
end

function DuelBot.destroy(self: DuelBot)
	self._charge = nil
	table.clear(self._queue)
	self._buffer:destroy()
end

return DuelBot
