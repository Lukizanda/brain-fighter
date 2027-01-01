--!strict

----------------------------------------------------------------------
-- BossLeap
----------------------------------------------------------------------
-- The leaping slam: the boss jumps to where its target stood and slams there.
-- Without it a slam needs a player within 18 studs of a boss that stops
-- walking at 70, which almost never happens.
--
-- Every `leapEveryNthLaser`th laser is a leap instead (BossStates asks
-- `takesLaser` once a laser has been picked and no bomb is due). It never
-- takes a bomb's turn: a solved bomb is most of a beginner's energy. A leap
-- with nowhere to land is owed, and comes at a later laser.
--
-- With more than one player it goes for whoever it has left alone the longest,
-- the nearest of them first, if there is a place to land by them. Everyone sees
-- the same circle: it is published, fixed, as the warning starts.
--
-- Who owns what. This object picks the landing, counts the lasers, and is the
-- only thing that moves the boss's root while it is in the air (anchored, as
-- in BossEntrance). The hit is the LeapSlam skill's, through SkillDelivery.
-- The root flies the whole arc (shared/Boss/LeapPath), so the ward's letters, a
-- letter in tow and the health bar go with it. Clients draw the body on the same
-- arc, smoothly, from what is published here (client/Vfx/BossPoses/Telegraph).
--
-- A boss frozen in the air keeps going and comes down where it was headed,
-- harmless: the places in between may be a crate or a gap. So does one whose
-- target dies meanwhile; before the jump that takes the leap back (BossStates).
----------------------------------------------------------------------

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local BossConstants = require(ReplicatedStorage.Shared.Boss.BossConstants)
local BossTypes = require(ReplicatedStorage.Shared.Boss.BossTypes)
local LeapPath = require(ReplicatedStorage.Shared.Boss.LeapPath)
local Logger = require(ReplicatedStorage.Shared.Core.Logger)
local Arena = require(ReplicatedStorage.Shared.GameMode.Arena)
local BroadcastAudience = require(ReplicatedStorage.Shared.GameMode.BroadcastAudience)
local Hittables = require(ReplicatedStorage.Shared.Skills.Hittables)

local C = BossConstants.LEAP
local TAU = 2 * math.pi
-- The pads players come back on during a boss round.
local RESPAWN_TAGS = { Arena.SpawnTags.Default, Arena.SpawnTags.PvEArena }

local log = Logger.new("BossLeap")

local BossLeap = {}
BossLeap.__index = BossLeap

-- Someone to leap at.
export type Target = {
	root: BasePart,
	humanoid: Humanoid?,
	userId: number,
}

type Landing = {
	from: Vector3, -- of the root
	to: Vector3, -- of the root
	floorY: number,
}

export type BossLeapInstance = typeof(setmetatable(
	{} :: {
		_boss: Model,
		_humanoid: Humanoid,
		_root: BasePart,
		_everyNth: number,
		_minRange: number,
		_maxRange: number,
		-- The circle's, so that no circle covers the middle of a spawn pad.
		_padClearance: number,
		_listTargets: () -> { Target },
		_lasers: number,
		_owed: boolean,
		_leaps: number,
		-- The number of the last leap at each player, by UserId.
		_lastLeapAt: { [number]: number },
		_target: Target?,
		_landing: Landing?,
		_flightSec: number,
		_flownSec: number?, -- nil on the ground
		_destroyed: boolean,
	},
	BossLeap
))

-- The living players of the boss's arena.
local function arenaTargets(boss: Model): { Target }
	local arenaId = Arena.idOf(boss)
	local targets: { Target } = {}
	for _, hittable in Hittables.collect(BroadcastAudience.forArena(arenaId), arenaId) do
		local player = hittable.player
		if player then
			table.insert(targets, { root = hittable.hrp, humanoid = hittable.hum, userId = player.UserId })
		end
	end
	return targets
end

local function isGone(target: Target): boolean
	local humanoid = target.humanoid
	return not target.root:IsDescendantOf(workspace) or (humanoid ~= nil and humanoid.Health <= 0)
end

-- Nil for a type that does not leap. `listTargets` is for tests.
function BossLeap.new(
	boss: Model,
	humanoid: Humanoid,
	root: BasePart,
	spec: BossTypes.BossTypeSpec,
	listTargets: (() -> { Target })?
): BossLeapInstance?
	local everyNth, maxRange = spec.leapEveryNthLaser, spec.leapMaxRange
	local skill = spec.skills[BossConstants.LEAP_SLAM_ATTACK]
	if not everyNth or everyNth <= 0 or not maxRange or not skill then
		return nil
	end
	return setmetatable({
		_boss = boss,
		_humanoid = humanoid,
		_root = root,
		_everyNth = everyNth,
		_minRange = spec.leapMinRange or 0,
		_maxRange = maxRange,
		_padClearance = skill.deliveryParams.radius :: number,
		_listTargets = listTargets or function()
			return arenaTargets(boss)
		end,
		_lasers = 0,
		_owed = false,
		_leaps = 0,
		_lastLeapAt = {},
		_target = nil,
		_landing = nil,
		_flightSec = 0,
		_flownSec = nil,
		_destroyed = false,
	}, BossLeap)
end

----------------------------------------------------------------------
-- Where to land
----------------------------------------------------------------------

-- Only what a boss can stand on or bump into: no characters, no letters.
function BossLeap._ignored(self: BossLeapInstance): { Instance }
	local ignored: { Instance } = { self._boss }
	for _, player in Players:GetPlayers() do
		if player.Character then
			table.insert(ignored, player.Character)
		end
	end
	return ignored
end

local function floorUnder(at: Vector3, startY: number, depth: number, params: RaycastParams): number?
	local hit = workspace:Raycast(Vector3.new(at.X, startY, at.Z), Vector3.new(0, -depth, 0), params)
	return if hit then hit.Position.Y else nil
end

-- Level floor all round `at`, and room for the body over it.
local function hasRoom(at: Vector3, floorY: number, rays: RaycastParams, overlaps: OverlapParams): boolean
	for i = 1, C.EDGE_RAYS do
		local angle = i * TAU / C.EDGE_RAYS
		local edge = at + Vector3.new(math.cos(angle), 0, math.sin(angle)) * C.BODY_RADIUS
		local y = floorUnder(edge, floorY + C.EDGE_STEP_STUDS, 2 * C.EDGE_STEP_STUDS, rays)
		if not y then
			return false
		end
	end
	local height = C.BODY_TOP - C.BODY_BOTTOM
	local box = CFrame.new(at.X, floorY + C.BODY_BOTTOM + height / 2, at.Z)
	local size = Vector3.new(2 * C.BODY_RADIUS, height, 2 * C.BODY_RADIUS)
	return #workspace:GetPartBoundsInBox(box, size, overlaps) == 0
end

-- Whether the ground runs on from the boss to `at`. A gap means an islet, and
-- something too high to jump means the hall's edge, with a cave or a ledge
-- behind it: places the boss could not walk back from. Cover is fine.
local function isConnected(from: Vector3, at: Vector3, floorY: number, rays: RaycastParams): boolean
	local way = Vector3.new(at.X - from.X, 0, at.Z - from.Z)
	local over = Vector3.new(from.X, floorY + C.PATH_MAX_RISE, from.Z)
	if workspace:Raycast(over, way, rays) then
		return false
	end
	local steps = math.ceil(way.Magnitude / C.PATH_STEP_STUDS)
	for i = 1, steps - 1 do
		local y = floorUnder(from + way * (i / steps), floorY + C.PATH_MAX_RISE, C.PATH_MAX_RISE + C.EDGE_STEP_STUDS, rays)
		if not y then
			return false
		end
	end
	return true
end

-- Where players come back in this arena.
function BossLeap._respawnPads(self: BossLeapInstance): { Vector3 }
	local arenaId = Arena.idOf(self._boss)
	local pads: { Vector3 } = {}
	for _, tag in RESPAWN_TAGS do
		for _, pad in CollectionService:GetTagged(tag) do
			if pad:IsA("BasePart") and pad:IsDescendantOf(workspace) and Arena.idOf(pad) == arenaId then
				table.insert(pads, pad.Position)
			end
		end
	end
	return pads
end

local function flatDistance(a: Vector3, b: Vector3): number
	return Vector3.new(a.X - b.X, 0, a.Z - b.Z).Magnitude
end

-- The spots to try for someone at `target`: under them, then rings round them,
-- each from the boss's side on. `back` is toward the boss.
local function spotsAround(target: Vector3, back: Vector3): { Vector3 }
	local spots = { target }
	for off = C.RING_STEP_STUDS, C.MAX_OFF_STUDS, C.RING_STEP_STUDS do
		for i = 1, C.RING_POINTS do
			-- 0, 1, -1, 2, -2, … steps round from the boss's side.
			local turn = math.floor(i / 2) * (if i % 2 == 0 then 1 else -1)
			local direction = CFrame.Angles(0, turn * TAU / C.RING_POINTS, 0) * back
			table.insert(spots, target + direction * off)
		end
	end
	return spots
end

-- Where the boss would come down to hit someone standing at `target`: there,
-- or the nearest good spot that still has them well inside the circle. Nil when
-- there is none.
function BossLeap.findLanding(self: BossLeapInstance, target: Vector3): Landing?
	local from = self._root.Position
	local back = Vector3.new(from.X - target.X, 0, from.Z - target.Z)
	local distance = back.Magnitude
	if distance <= self._minRange or distance > self._maxRange then
		return nil
	end
	local rays = RaycastParams.new()
	rays.FilterType = Enum.RaycastFilterType.Exclude
	rays.FilterDescendantsInstances = self:_ignored()
	rays.RespectCanCollide = true
	local overlaps = OverlapParams.new()
	overlaps.FilterType = Enum.RaycastFilterType.Exclude
	overlaps.FilterDescendantsInstances = rays.FilterDescendantsInstances
	overlaps.RespectCanCollide = true

	local bossFloorY = floorUnder(from, from.Y, C.FLOOR_DEPTH, rays)
	if not bossFloorY then
		return nil
	end
	local pads = self:_respawnPads()
	local function isClearOfPads(at: Vector3): boolean
		for _, pad in pads do
			if flatDistance(pad, at) < self._padClearance then
				return false
			end
		end
		return true
	end
	for _, at in spotsAround(target, back.Unit) do
		local floorY = if isClearOfPads(at) then floorUnder(at, target.Y, C.FLOOR_DEPTH, rays) else nil
		if floorY
			and math.abs(floorY - bossFloorY) <= C.MAX_FLOOR_CHANGE
			and hasRoom(at, floorY, rays, overlaps)
			and isConnected(from, at, bossFloorY, rays)
		then
			return {
				from = from,
				to = Vector3.new(at.X, floorY + (from.Y - bossFloorY), at.Z),
				floorY = floorY,
			}
		end
	end
	return nil
end

----------------------------------------------------------------------
-- The attack
----------------------------------------------------------------------

-- Who to leap at and where, the longest left alone first.
function BossLeap._choose(self: BossLeapInstance): (Target?, Landing?)
	local from = self._root.Position
	local targets = self._listTargets()
	table.sort(targets, function(a, b)
		local lastA, lastB = self._lastLeapAt[a.userId] or 0, self._lastLeapAt[b.userId] or 0
		if lastA ~= lastB then
			return lastA < lastB
		end
		return flatDistance(a.root.Position, from) < flatDistance(b.root.Position, from)
	end)
	for _, target in targets do
		local landing = if isGone(target) then nil else self:findLanding(target.root.Position)
		if landing then
			return target, landing
		end
	end
	return nil, nil
end

-- A laser has been picked: is it a leap instead? Counts the laser. On yes the
-- landing is fixed and published, so the circle can be drawn.
function BossLeap.takesLaser(self: BossLeapInstance): boolean
	self._lasers += 1
	if self._destroyed or not (self._owed or self._lasers % self._everyNth == 0) then
		return false
	end
	local target, landing = self:_choose()
	self._owed = landing == nil
	if not landing or not target then
		log:info("nowhere to land, a laser instead")
		return false
	end
	self._landing = landing
	self._target = target
	self._leaps += 1
	self._lastLeapAt[target.userId] = self._leaps
	self._boss:SetAttribute(BossConstants.LEAP_TARGET_ATTRIBUTE, target.userId)
	self._boss:SetAttribute(BossConstants.LEAP_FROM_ATTRIBUTE, landing.from)
	self._boss:SetAttribute(BossConstants.LEAP_TO_ATTRIBUTE, landing.to)
	self._boss:SetAttribute(BossConstants.LEAP_FLOOR_Y_ATTRIBUTE, landing.floorY)
	return true
end

function BossLeap.aimPoint(self: BossLeapInstance): Vector3?
	local landing = self._landing
	return if landing and not self._flownSec then landing.to else nil
end

function BossLeap.isTargetGone(self: BossLeapInstance): boolean
	local target = self._target
	return target ~= nil and isGone(target)
end

-- Leaves the ground, to be down in `sec`. Returns where the root lands.
function BossLeap.fly(self: BossLeapInstance, sec: number): Vector3?
	local landing = self._landing
	if not landing or self._destroyed then
		return nil
	end
	self._flightSec = sec
	self._flownSec = 0
	self._root.Anchored = true
	return landing.to
end

function BossLeap._moveTo(self: BossLeapInstance, position: Vector3)
	self._root.CFrame = self._root.CFrame.Rotation + position
end

function BossLeap._land(self: BossLeapInstance)
	local landing = self._landing
	if landing and self._flownSec then
		self:_moveTo(landing.to)
	end
	self._flownSec = nil
	-- A dead boss is held by BossDeath.
	if self._humanoid.Health > 0 then
		self._root.Anchored = false
	end
end

-- Called every Heartbeat by BossController.
function BossLeap.tick(self: BossLeapInstance, dt: number)
	local landing, flown = self._landing, self._flownSec
	if not landing or not flown then
		return
	end
	flown += dt
	if flown >= self._flightSec then
		self:_land()
		return
	end
	self._flownSec = flown
	self:_moveTo(LeapPath.at(landing.from, landing.to, flown / self._flightSec))
end

-- The attack is over or taken back: nothing is coming down anywhere.
function BossLeap.clear(self: BossLeapInstance)
	if self._flownSec then
		self:_land()
	end
	self._landing = nil
	self._target = nil
	self._boss:SetAttribute(BossConstants.LEAP_TARGET_ATTRIBUTE, nil)
	self._boss:SetAttribute(BossConstants.LEAP_FROM_ATTRIBUTE, nil)
	self._boss:SetAttribute(BossConstants.LEAP_TO_ATTRIBUTE, nil)
	self._boss:SetAttribute(BossConstants.LEAP_FLOOR_Y_ATTRIBUTE, nil)
end

function BossLeap.destroy(self: BossLeapInstance)
	if self._destroyed then
		return
	end
	self:clear()
	self._destroyed = true
end

return BossLeap
