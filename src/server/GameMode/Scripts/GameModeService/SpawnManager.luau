--!strict

----------------------------------------------------------------------
-- SpawnManager
----------------------------------------------------------------------
-- Spawn point selection, per arena.
-- Uses CollectionService tags to find spawn points in the workspace.
-- Scores each spawn by distance to the nearest living enemy and picks
-- the safest one. In a mode with `spawnsHideFromBoss` the boss is the
-- enemy and the roster are teammates: a pad the boss cannot see wins,
-- then the one with the fewest teammates on it, then the farthest one.
-- For the round's opening it is the reverse: a pad facing the boss.
--
-- Each session registers its arena's spawn tag; a spawn candidate is a
-- part carrying that tag whose `ArenaId` resolves to the same arena. Two
-- arenas can therefore share a tag name (the two duel pads of stage 6 are
-- both `PvPArenaSpawn`) and still keep their pads apart. See
-- `wiki/design/lobby.md` § Session model.
--
-- Threat scoring reads the roster it is handed, not `Players:GetPlayers()`:
-- a hub player standing near the arena boundary is not a threat to someone
-- spawning inside it (refactor chunk 8, F13). The roster may include a
-- session's bot `Combatant`, whose `Character` is nil while it has no rig.
--
-- Falls back to any SpawnLocation if no tagged spawns exist for the arena.
--
-- Usage:
--   SpawnManager.initialize()
--   SpawnManager.registerArena("Default", Arena.SpawnTags.Default, true)
--   local cf = SpawnManager.getBestSpawn(player, "Default", session:getCombatants())
----------------------------------------------------------------------

local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local BossLocator = require(ReplicatedStorage.Shared.Boss.BossLocator)
local Arena = require(ReplicatedStorage.Shared.GameMode.Arena)
local Combatant = require(ReplicatedStorage.Shared.GameMode.Combatant)
local GameModeConstants = require(ReplicatedStorage.Shared.GameMode.GameModeConstants)
local Logger = require(ReplicatedStorage.Shared.Core.Logger)
local NPCConstants = require(ReplicatedStorage.Shared.NPC.NPCConstants)

local log = Logger.new("SpawnManager")

local SpawnManager = {}

-- Spawn tag per arena id, populated by registerArena(). An arena with no
-- registered tag, or whose tag matches nothing in the workspace, falls
-- back to any SpawnLocation.
local arenaSpawnTags: { [string]: string } = {}
-- Tag of the pads for a round's opening, for the arenas that have one.
local arenaOpeningTags: { [string]: string } = {}
-- Arenas whose mode sets `spawnsHideFromBoss`.
local hidesFromBoss: { [string]: true } = {}
-- Each player's last pad in such an arena, so the next pick knows it is
-- taken before they stand on it.
type Pick = { position: Vector3, at: number }
local lastPicks: { [Player]: Pick } = setmetatable({}, { __mode = "k" }) :: any
local initialized = false

----------------------------------------------------------------------
-- Internal helpers
----------------------------------------------------------------------

local function livingPosition(member: Player | Combatant.Combatant): Vector3?
	local character = member.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	if not character or not humanoid or humanoid.Health <= 0 then
		return nil
	end
	local hrp = character:FindFirstChild("HumanoidRootPart")
	return if hrp and hrp:IsA("BasePart") then hrp.Position else nil
end

-- Positions of everyone on the roster, other than the spawning player,
-- who currently has a living character.
local function getLivingEnemyPositions(
	excludePlayer: Player,
	roster: { Player | Combatant.Combatant }
): { Vector3 }
	local positions = {}
	for _, player in roster do
		if player == excludePlayer then
			continue
		end

		local position = livingPosition(player)
		if position then
			table.insert(positions, position)
		end
	end
	return positions
end

local function taggedPads(arenaId: string, spawnTag: string?): { BasePart }
	local pads = {}
	if spawnTag then
		for _, obj in CollectionService:GetTagged(spawnTag) do
			if obj:IsA("BasePart") and obj:IsDescendantOf(workspace) and Arena.idOf(obj) == arenaId then
				table.insert(pads, obj)
			end
		end
	end
	return pads
end

local function getSpawnPoints(arenaId: string): { BasePart }
	local spawns = taggedPads(arenaId, arenaSpawnTags[arenaId])

	-- Fallback: use any SpawnLocation in workspace.
	--
	-- Deliberately NOT filtered by arena. It is the misconfigured-scene
	-- path — nothing is tagged for this arena — and its whole job is to
	-- put the player somewhere rather than at origin. Narrowing it by
	-- arena would make the empty case empty again.
	if #spawns == 0 then
		for _, descendant in workspace:GetDescendants() do
			if descendant:IsA("SpawnLocation") then
				table.insert(spawns, descendant)
			end
		end
	end

	return spawns
end

local function scoreSpawn(spawnPart: BasePart, enemyPositions: { Vector3 }): number
	-- Score = minimum distance to any enemy. Higher = safer.
	-- If no enemies, all spawns score equally (infinity).
	if #enemyPositions == 0 then
		return math.huge
	end

	local minDist = math.huge
	local spawnPos = spawnPart.Position

	for _, enemyPos in enemyPositions do
		local dist = (spawnPos - enemyPos).Magnitude
		if dist < minDist then
			minDist = dist
		end
	end

	return minDist
end

local function standingPosition(spawnPart: BasePart): Vector3
	return spawnPart.Position + Vector3.new(0, GameModeConstants.SPAWN_VERTICAL_OFFSET, 0)
end

-- Where each teammate is, or is about to be.
local function getTeammatePositions(spawning: Player, roster: { Player | Combatant.Combatant }): { Vector3 }
	local positions = {}
	local now = os.clock()
	for _, member in roster do
		if member == spawning then
			continue
		end
		local pick = lastPicks[member :: Player]
		local position = if pick and now - pick.at < GameModeConstants.SPAWN_PICK_HOLD_SEC
			then pick.position
			else livingPosition(member)
		if position then
			table.insert(positions, position)
		end
	end
	return positions
end

-- Everything that must not count as cover between the boss and a pad.
local function sightParams(boss: Model?, roster: { Player | Combatant.Combatant }): RaycastParams
	local ignore: { Instance } = {}
	if boss then
		table.insert(ignore, boss)
	end
	for _, member in roster do
		if member.Character then
			table.insert(ignore, member.Character)
		end
	end
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = ignore
	params.RespectCanCollide = true
	params.IgnoreWater = true
	return params
end

type Refuge = { part: BasePart, seen: boolean, crowd: number, distance: number }

local function isBetterRefuge(a: Refuge, b: Refuge): boolean
	if a.seen ~= b.seen then
		return not a.seen
	end
	if a.crowd ~= b.crowd then
		return a.crowd < b.crowd
	end
	return a.distance > b.distance
end

-- The pad for a boss fight. Before the boss appears, its BossPoint stands
-- in for it; an arena with neither has nothing to hide from.
local function pickRefuge(
	spawns: { BasePart },
	arenaId: string,
	player: Player,
	roster: { Player | Combatant.Combatant }
): Refuge
	-- The boss looks and aims from here (AI Perception and Actions), not from
	-- a Head: what stops this ray stops its shots, invisible cover included.
	local eyeOffset = Vector3.new(0, NPCConstants.EYE_HEIGHT, 0)
	local boss = BossLocator.livingBossFor(arenaId)
	local point = if boss then nil else BossLocator.pointFor(arenaId)
	local root = boss and boss:FindFirstChild("HumanoidRootPart")
	local source = if root and root:IsA("BasePart")
		then root.Position
		elseif point then point.Position
		else nil
	local bossEye: Vector3? = if source then source + eyeOffset else nil
	local params = sightParams(boss, roster)
	local teammates = getTeammatePositions(player, roster)

	local best: Refuge? = nil
	for _, part in spawns do
		local body = standingPosition(part)
		local crowd = 0
		for _, position in teammates do
			if (position - body).Magnitude <= GameModeConstants.SPAWN_CROWD_RADIUS_STUDS then
				crowd += 1
			end
		end
		local candidate: Refuge = {
			part = part,
			seen = bossEye ~= nil
				and (workspace:Raycast(bossEye, body - bossEye, params) == nil
					or workspace:Raycast(bossEye, body + eyeOffset - bossEye, params) == nil),
			crowd = crowd,
			distance = if bossEye then (body - bossEye).Magnitude else 0,
		}
		if not best or isBetterRefuge(candidate, best) then
			best = candidate
		end
	end
	return best :: Refuge
end

-- The first free opening pad by name, so a lone player gets the middle one;
-- with every pad taken, the one with the most room. Nil when none are authored.
local function pickOpeningPad(arenaId: string, player: Player, roster: { Player | Combatant.Combatant }): BasePart?
	local pads = taggedPads(arenaId, arenaOpeningTags[arenaId])
	table.sort(pads, function(a, b)
		return a.Name < b.Name
	end)
	local teammates = getTeammatePositions(player, roster)
	local best: BasePart? = nil
	local bestRoom = -1
	for _, pad in pads do
		local room = scoreSpawn(pad, teammates)
		if room > GameModeConstants.OPENING_PAD_TAKEN_STUDS then
			return pad
		end
		if room > bestRoom then
			best, bestRoom = pad, room
		end
	end
	return best
end

----------------------------------------------------------------------
-- Public API
----------------------------------------------------------------------

function SpawnManager.initialize()
	if initialized then
		log:warn("Already initialized")
		return
	end

	initialized = true
	log:info("Initialized — awaiting arena registrations")
end

-- Binds an arena to the spawn tag its mode authors pads with. Called by
-- SessionRegistry as each session is created. `spawnsHideFromBoss` is the
-- mode config field of that name.
function SpawnManager.registerArena(
	arenaId: string,
	spawnTag: string?,
	spawnsHideFromBoss: boolean?,
	openingSpawnTag: string?
)
	if openingSpawnTag then
		arenaOpeningTags[arenaId] = openingSpawnTag
	else
		arenaOpeningTags[arenaId] = nil
	end
	if spawnsHideFromBoss then
		hidesFromBoss[arenaId] = true
	else
		hidesFromBoss[arenaId] = nil
	end
	if spawnTag then
		arenaSpawnTags[arenaId] = spawnTag
	else
		arenaSpawnTags[arenaId] = nil
	end

	local spawns = getSpawnPoints(arenaId)
	log:info(string.format("[%s] registered with %d spawn points (tag: %s)",
		arenaId, #spawns, spawnTag or "<none — SpawnLocation fallback>"))
end

function SpawnManager.unregisterArena(arenaId: string)
	hidesFromBoss[arenaId] = nil
	arenaSpawnTags[arenaId] = nil
	arenaOpeningTags[arenaId] = nil
end

-- Returns the best CFrame to spawn at, by the arena's rule (see header).
-- arenaId: which arena's pads to draw from; defaults to the default arena.
-- roster: the session's combatants — threats, or teammates to spread out
-- from where the boss is the threat. Absent means nobody else.
-- isOpening: the player is here for the round's opening (Session:isOpening).
function SpawnManager.getBestSpawn(
	player: Player,
	arenaId: string?,
	roster: { Player | Combatant.Combatant }?,
	isOpening: boolean?
): CFrame
	local resolvedArenaId = arenaId or Arena.DEFAULT_ID
	local openingPad = if isOpening then pickOpeningPad(resolvedArenaId, player, roster or {}) else nil
	if openingPad then
		local position = standingPosition(openingPad)
		lastPicks[player] = { position = position, at = os.clock() }
		log:info(string.format("[%s] Opening spot for %s: %s", resolvedArenaId, player.Name, openingPad.Name))
		return openingPad.CFrame.Rotation + position
	end
	local spawns = getSpawnPoints(resolvedArenaId)

	if #spawns == 0 then
		log:warn(string.format("[%s] No spawn points found, using origin", resolvedArenaId))
		return GameModeConstants.SPAWN_FALLBACK_CFRAME
	end

	if hidesFromBoss[resolvedArenaId] then
		local refuge = pickRefuge(spawns, resolvedArenaId, player, roster or {})
		local position = standingPosition(refuge.part)
		lastPicks[player] = { position = position, at = os.clock() }
		log:info(string.format("[%s] Best spawn for %s: %s (%s the boss, %.0f studs, %d teammates there)",
			resolvedArenaId, player.Name, refuge.part.Name,
			if refuge.seen then "in sight of" else "hidden from", refuge.distance, refuge.crowd))
		return refuge.part.CFrame.Rotation + position
	end

	local enemyPositions = getLivingEnemyPositions(player, roster or {})

	-- Score each spawn and pick the best
	local bestSpawn = spawns[1]
	local bestScore = -1

	for _, spawn in spawns do
		local score = scoreSpawn(spawn, enemyPositions)
		if score > bestScore then
			bestScore = score
			bestSpawn = spawn
		end
	end

	-- Spawn slightly above the spawn point to avoid clipping
	local spawnCFrame = bestSpawn.CFrame + Vector3.new(0, GameModeConstants.SPAWN_VERTICAL_OFFSET, 0)

	log:info(string.format(
		"[%s] Best spawn for %s: %s (dist to nearest enemy: %s)",
		resolvedArenaId,
		player.Name,
		bestSpawn.Name,
		bestScore == math.huge and "no enemies" or string.format("%.0f studs", bestScore)
	))

	return spawnCFrame
end

-- Returns all spawn points for an arena (for debug/visualization)
function SpawnManager.getSpawnPoints(arenaId: string?): { BasePart }
	return getSpawnPoints(arenaId or Arena.DEFAULT_ID)
end

return SpawnManager
