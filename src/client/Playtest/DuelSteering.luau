--!strict

----------------------------------------------------------------------
-- DuelSteering
----------------------------------------------------------------------
-- Where the playtest bot stands when it plays a bot duel instead of the
-- boss. It is the human half of the duel, so it plays the west side: it
-- spells standing still, sometimes behind cover (the persona's `coverUse`),
-- steps out to where it can see the opponent once it can pay for a shot,
-- and side-steps when it notices the opponent winding up (`reactChance`,
-- `reactDelaySec`). Positions are offsets from the arena Model's pivot.
--
-- Dev tooling: no game system requires this module.
----------------------------------------------------------------------

local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage.Shared
local Arena = require(Shared.GameMode.Arena)
local BotDuelTags = require(Shared.BotDuel.BotDuelTags)
local PlaytestPersonas = require(Shared.Playtest.PlaytestPersonas)
local SkillConstants = require(Shared.Skills.SkillConstants)

local C = require(script.Parent.BotConstants)

local DuelSteering = {}
DuelSteering.__index = DuelSteering

export type DuelSteering = typeof(setmetatable(
	{} :: {
		_persona: PlaytestPersonas.Persona,
		_rng: Random,
		_route: { Vector3 },
		_restUntil: number,
		_opponentCharging: boolean,
		_dodgeAt: number?,
		_dodgeUntil: number,
		_dodgeSide: number,
		_dodgeFlipAt: number,
	},
	DuelSteering
))

local function flat(v: Vector3): Vector3
	return Vector3.new(v.X, 0, v.Z)
end

function DuelSteering.new(persona: PlaytestPersonas.Persona, rng: Random): DuelSteering
	return setmetatable({
		_persona = persona,
		_rng = rng,
		_route = {},
		_restUntil = 0,
		_opponentCharging = false,
		_dodgeAt = nil :: number?,
		_dodgeUntil = -math.huge,
		_dodgeSide = 1,
		_dodgeFlipAt = 0,
	}, DuelSteering)
end

-- The living opponent of `arenaId`, or nil.
function DuelSteering.opponent(arenaId: string): Model?
	for _, rig in CollectionService:GetTagged(BotDuelTags.RIG_TAG) do
		if rig:IsA("Model") and rig:IsDescendantOf(workspace) and Arena.idOf(rig) == arenaId then
			local humanoid = rig:FindFirstChildOfClass("Humanoid")
			if humanoid and humanoid.Health > 0 then
				return rig
			end
		end
	end
	return nil
end

local function frameOf(arenaId: string): CFrame?
	for _, slot in CollectionService:GetTagged(Arena.SLOT_TAG) do
		if slot:IsA("Model") and slot:IsDescendantOf(workspace) and Arena.idOf(slot) == arenaId then
			return slot:GetPivot()
		end
	end
	return nil
end

local function solidParams(ignore: { Instance }): RaycastParams
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = ignore
	params.RespectCanCollide = true
	return params
end

local function canWalk(from: Vector3, to: Vector3, params: RaycastParams): boolean
	return workspace:Spherecast(from, C.DUEL_BODY_RADIUS_STUDS, to - from, params) == nil
end

-- The walk over the spots to the one `score` likes best (lowest), or nil.
local function routeTo(
	from: Vector3,
	frame: CFrame,
	params: RaycastParams,
	score: (point: Vector3, walked: number) -> number?
): { Vector3 }?
	local height = frame:PointToObjectSpace(from).Y
	local points: { Vector3 } = {}
	for _, offset in C.DUEL_SPOTS do
		table.insert(points, frame:PointToWorldSpace(Vector3.new(offset.X, height, offset.Z)))
	end
	local walked: { [number]: number } = {}
	local previous: { [number]: number } = {}
	local done: { [number]: boolean } = {}
	for index, point in points do
		if canWalk(from, point, params) then
			walked[index] = (point - from).Magnitude
		end
	end
	local best: number? = nil
	local bestScore = math.huge
	while true do
		local current: number? = nil
		for index, length in walked do
			if not done[index] and (current == nil or length < walked[current :: number]) then
				current = index
			end
		end
		if not current then
			break
		end
		done[current] = true
		local value = score(points[current], walked[current])
		if value and value < bestScore then
			best, bestScore = current, value
		end
		for index, point in points do
			local length = walked[current] + (point - points[current]).Magnitude
			if not done[index] and (walked[index] == nil or length < walked[index])
				and canWalk(points[current], point, params) then
				walked[index] = length
				previous[index] = current
			end
		end
	end
	if not best then
		return nil
	end
	local route: { Vector3 } = {}
	local at: number? = best
	while at do
		table.insert(route, 1, points[at])
		at = previous[at]
	end
	return route
end

-- Seen winding up: roll once whether this persona reacts.
function DuelSteering._watch(self: DuelSteering, opponent: Model?, now: number)
	local charging = opponent ~= nil and opponent:GetAttribute(SkillConstants.CHARGE_COLOR_ATTR) ~= nil
	if charging and not self._opponentCharging and self._rng:NextNumber() < self._persona.reactChance then
		self._dodgeAt = now + self._persona.reactDelaySec
	end
	if self._dodgeAt and now >= self._dodgeAt then
		-- Keeps moving until the shot is out and past.
		self._dodgeUntil = now + C.DUEL_DODGE_AFTER_SEC
		if not charging then
			self._dodgeAt = nil
		end
	end
	self._opponentCharging = charging
end

-- One step. `wantsShot` is whether the bot can pay for an attack its persona
-- would cast; `walkTo` issues the move.
function DuelSteering.step(
	self: DuelSteering,
	arenaId: string,
	character: Model,
	root: BasePart,
	wantsShot: boolean,
	now: number,
	walkTo: (Vector3) -> ()
)
	local opponent = DuelSteering.opponent(arenaId)
	self:_watch(opponent, now)
	local frame = frameOf(arenaId)
	if not frame then
		return
	end
	local ignore: { Instance } = { character }
	if opponent then
		table.insert(ignore, opponent)
	end
	local params = solidParams(ignore)
	local from = root.Position
	local threat = if opponent then opponent:GetPivot().Position else nil

	local function sees(point: Vector3): boolean
		return threat ~= nil and workspace:Raycast(point, threat - point, params) == nil
	end

	if now < self._dodgeUntil and threat then
		if now >= self._dodgeFlipAt then
			self._dodgeSide = -self._dodgeSide
			self._dodgeFlipAt = now + C.DUEL_DODGE_FLIP_SEC
		end
		local across = flat(threat - from)
		if across.Magnitude > 0 then
			local side = across.Unit:Cross(Vector3.yAxis) * self._dodgeSide
			local goal = from + side * C.DUEL_DODGE_STEP_STUDS
			if canWalk(from, goal, params) then
				walkTo(goal)
			end
		end
		self._route = {}
		return
	end

	while self._route[1] and flat(self._route[1] - from).Magnitude <= C.GOAL_REACHED_STUDS do
		table.remove(self._route, 1)
		self._restUntil = now + self._rng:NextNumber(C.DUEL_REST_MIN_SEC, C.DUEL_REST_MAX_SEC)
	end
	if self._route[1] then
		if wantsShot and sees(from) then
			-- Good enough: shoot from here.
			self._route = {}
			walkTo(from)
		else
			walkTo(self._route[1])
		end
		return
	end

	if wantsShot and threat and not sees(from) then
		self._route = routeTo(from, frame, params, function(point: Vector3, walked: number): number?
			return if sees(point) then walked else nil
		end) or {}
	elseif not wantsShot and now >= self._restUntil then
		self._restUntil = now + self._rng:NextNumber(C.DUEL_REST_MIN_SEC, C.DUEL_REST_MAX_SEC)
		local wantsCover = self._rng:NextNumber() < self._persona.coverUse
		self._route = routeTo(from, frame, params, function(_point: Vector3, walked: number): number?
			if walked > C.DUEL_ROAM_STUDS or sees(_point) == wantsCover then
				return nil
			end
			return self._rng:NextNumber()
		end) or {}
	end
end

return DuelSteering
