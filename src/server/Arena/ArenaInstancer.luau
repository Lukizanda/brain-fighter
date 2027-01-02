--!strict

----------------------------------------------------------------------
-- ArenaInstancer
----------------------------------------------------------------------
-- Which instanced arenas exist, their cells, their state, opening and closing
-- them. An arena is cloned from a template for known players and destroyed
-- afterwards (wiki/design/arena-instancing.md § Bot duel). Block pools and
-- other arena-scoped systems hear about it through ArenaLifecycle.
--
-- `open` builds the arena before it returns; `prepare` returns at once and
-- builds a big one over several frames. Neither moves anybody. `enter` holds
-- the players in the hub until the arena is built and has streamed in, checks
-- nothing changed and transfers them together. After
-- that a sweep (`start`) closes the arena once its roster is empty, which is
-- what every exit comes to: round over, return pad, disconnect, leaving the
-- countdown. `close` sends home whoever is still mapped to its session, and
-- `stop` ends the sweep and closes every arena.
--
-- Only `enter` yields.
--
-- One player's arena is theirs until it closes. A team's (`setPlayers`) is
-- theirs only until they are in, so leaving a fight that goes on without them
-- does not stop them from starting another.
----------------------------------------------------------------------

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")
local ServerStorage = game:GetService("ServerStorage")

local Arena = require(ReplicatedStorage.Shared.GameMode.Arena)
local Logger = require(ReplicatedStorage.Shared.Core.Logger)
local Modes = require(ReplicatedStorage.Shared.GameMode.Modes)
local SessionRegistry = require(ServerScriptService.Server.GameMode.Scripts.SessionRegistry)
local ArenaCopy = require(script.Parent.ArenaCopy)
local ArenaGrid = require(script.Parent.ArenaGrid)
local ArenaInstancerConstants = require(script.Parent.ArenaInstancerConstants)
local ArenaLifecycle = require(script.Parent.ArenaLifecycle)
local ArenaTemplate = require(script.Parent.ArenaTemplate)
local SceneTemplates = require(script.Parent.SceneTemplates)
local BlockPoolRegistry = require(ServerScriptService.Server.BlockSpawner.BlockPoolRegistry)
local FramePacer = require(ServerScriptService.Server.Utility.FramePacer)
local SpawnManager = require(ServerScriptService.Server.GameMode.Scripts.GameModeService.SpawnManager)

local log = Logger.new("ArenaInstancer")

export type State = "Opening" | "Open" | "Closing"

type Instanced = {
	arenaId: string,
	-- Whom it is for: they are who `enter` moves.
	players: { Player },
	-- For a team (`setPlayers`).
	isTeams: boolean,
	grid: ArenaGrid.ArenaGrid,
	cell: number,
	model: Model?,
	-- Copied, and to be removed, over several frames.
	isSplit: boolean,
	isBuilt: boolean,
	state: State,
	-- True while `enter` is under way, so it cannot run twice.
	entering: boolean,
	-- Set once somebody has been transferred in.
	hadOccupant: boolean,
	-- When the sweep first saw the roster empty.
	emptySince: number?,
}

local arenas: { [string]: Instanced } = {}
-- Only ever goes up: an id is never reused, so a late timer holding a dead
-- arena's id can never act on a new one. Cells are reused; ids are not.
local lastSerial = 0
-- By template name for those with a layout of their own; the rest share SHARED_GRID.
local SHARED_GRID = ""
local grids: { [string]: ArenaGrid.ArenaGrid } = {}
local sweepThread: thread? = nil
-- Templates found by name that passed `checkTemplate`, and for which pad tag,
-- and whether each is copied over several frames. Reading every instance of the
-- boss island takes longer than a frame, so it is done once, at boot.
local checked: { [Model]: { spawnTag: string?, isSplit: boolean } } = setmetatable({}, { __mode = "k" }) :: any

local ArenaInstancer = {}

local function getGrid(templateName: string): ArenaGrid.ArenaGrid
	local own = ArenaInstancerConstants.TEMPLATE_GRIDS[templateName]
	local key = if own then templateName else SHARED_GRID
	local existing = grids[key]
	if existing then
		return existing
	end
	local created = ArenaGrid.new({
		origin = if own then own.origin else ArenaInstancerConstants.GRID_ORIGIN,
		stride = if own then own.stride else ArenaInstancerConstants.CELL_STRIDE_STUDS,
		columns = if own then own.columns else ArenaInstancerConstants.GRID_COLUMNS,
		cap = Players.MaxPlayers + ArenaInstancerConstants.SPARE_CELLS,
		quarantineSec = ArenaInstancerConstants.CELL_QUARANTINE_SEC,
	})
	grids[key] = created
	return created
end

local function instanceFolder(): Instance
	local existing = workspace:FindFirstChild(ArenaInstancerConstants.INSTANCE_FOLDER_NAME)
	if existing then
		return existing
	end
	local folder = Instance.new("Folder")
	folder.Name = ArenaInstancerConstants.INSTANCE_FOLDER_NAME
	folder.Parent = workspace
	return folder
end

-- The template called `name`, or nil. One with a scene source is copied the
-- first time and kept. It is not validated here.
function ArenaInstancer.findTemplate(name: string): Model?
	local folder = ServerStorage:FindFirstChild(ArenaInstancerConstants.TEMPLATE_FOLDER_NAME)
	local template = folder and folder:FindFirstChild(name)
	if template then
		return if template:IsA("Model") then template else nil
	end
	local built = SceneTemplates.build(name)
	if not built then
		return nil
	end
	local home = folder
	if not home then
		home = Instance.new("Folder")
		home.Name = ArenaInstancerConstants.TEMPLATE_FOLDER_NAME
		home.Parent = ServerStorage
	end
	built.Parent = home
	return built
end

function ArenaInstancer.arenaOf(player: Player): string?
	for arenaId, arena in arenas do
		if table.find(arena.players, player) then
			return arenaId
		end
	end
	return nil
end

function ArenaInstancer.stateOf(arenaId: string): State?
	local arena = arenas[arenaId]
	return arena and arena.state
end

function ArenaInstancer.modelOf(arenaId: string): Model?
	local arena = arenas[arenaId]
	return arena and arena.model
end

function ArenaInstancer.cellOf(arenaId: string): number?
	local arena = arenas[arenaId]
	return arena and arena.cell
end

-- A cell of the shared grid. `at` defaults to now.
function ArenaInstancer.cellState(cell: number, at: number?): ArenaGrid.CellState
	return getGrid(SHARED_GRID):stateOf(cell, at or os.clock())
end

local function liveArenaNames(): string
	local names: { string } = {}
	for arenaId in arenas do
		table.insert(names, arenaId)
	end
	table.sort(names)
	return table.concat(names, ", ")
end

-- Whether copies of `source` are made over several frames.
local function splits(source: Model): boolean
	if #source:GetDescendants() <= ArenaInstancerConstants.SPLIT_ABOVE_INSTANCES then
		return false
	end
	local canSplit, culprit = ArenaCopy.canSplit(source)
	if not canSplit then
		log:warn(string.format("%s is copied in one frame, because of %s", source:GetFullName(), tostring(culprit)))
	end
	return canSplit
end

-- Validates the mode's template and logs what is wrong with it. One found by
-- name is only ever checked once.
function ArenaInstancer.checkTemplate(mode: any, template: Model?): boolean
	local config = mode.getConfig()
	local source = template
	if not source and type(config.arenaTemplate) == "string" then
		source = ArenaInstancer.findTemplate(config.arenaTemplate)
	end
	if not source then
		log:error(string.format("No arena template %s", tostring(config.arenaTemplate)))
		return false
	end
	local known = checked[source]
	if known and known.spawnTag == config.spawnTag then
		return true
	end
	local valid, problems = ArenaTemplate.validate(source, config.spawnTag)
	if not valid then
		log:error(string.format("Invalid arena template %s: %s", source:GetFullName(), table.concat(problems, "; ")))
	elseif not template then
		checked[source] = { spawnTag = config.spawnTag, isSplit = splits(source) }
	end
	return valid
end

-- Sends everyone still mapped to `arenaId`'s session to the lobby. The roster
-- move and attributes happen before transferPlayer can yield (it waits for a
-- character when the player is dead), so each transfer gets its own thread and
-- the close never waits.
local function sendHome(arenaId: string)
	local session = SessionRegistry.forArena(arenaId)
	if not session then
		return
	end
	for _, player in Players:GetPlayers() do
		if SessionRegistry.forPlayer(player) == session then
			task.spawn(SessionRegistry.transferPlayer, player, Arena.LOBBY_ID)
		end
	end
end

-- Each step runs whatever the others did: an arena left half closed would hold
-- its cell and stop its player from ever opening another.
local function teardownStep(arenaId: string, name: string, step: () -> ())
	local ok, err = pcall(step)
	if not ok then
		log:error(string.format("[%s] teardown step '%s' failed: %s", arenaId, name, tostring(err)))
	end
end

local function teardown(arena: Instanced, reason: string)
	local arenaId = arena.arenaId
	arena.state = "Closing"
	teardownStep(arenaId, "send home", function()
		sendHome(arenaId)
	end)
	teardownStep(arenaId, "closing listeners", function()
		ArenaLifecycle.closing(arenaId)
	end)
	teardownStep(arenaId, "destroy session", function()
		SessionRegistry.destroy(arenaId)
	end)
	local model = arena.model
	if model and arena.isSplit then
		task.spawn(teardownStep, arenaId, "remove model", function()
			ArenaCopy.remove(model, (FramePacer.new()))
		end)
	elseif model then
		teardownStep(arenaId, "destroy model", function()
			model:Destroy()
		end)
	end
	arena.grid:release(arena.cell, os.clock())
	arenas[arenaId] = nil
	log:info(string.format("[%s] closed (%s) — cell %d quarantined", arenaId, reason, arena.cell))
end

-- Takes a cell for a new arena: everything that can be refused, and no work.
-- Returns the arena and its template, or nil and why not.
local function reserve(mode: any, player: Player?, template: Model?): (Instanced?, Model?, string?)
	local who = if player then player.Name else "a team"
	local function refuse(reason: string): (Instanced?, Model?, string?)
		log:warn(string.format("No arena for %s: %s", who, reason))
		return nil, nil, reason
	end

	local held = player and ArenaInstancer.arenaOf(player)
	if held then
		return refuse("already has arena " .. held)
	end

	local config = mode.getConfig()
	local source = template
	if not source and type(config.arenaTemplate) == "string" then
		source = ArenaInstancer.findTemplate(config.arenaTemplate)
	end
	if not source then
		return refuse(string.format("no arena template (%s)", tostring(config.arenaTemplate)))
	end
	if not ArenaInstancer.checkTemplate(mode, template) then
		return refuse("invalid arena template " .. source.Name)
	end

	local grid = getGrid(source.Name)
	local cell = grid:allocate(os.clock())
	if not cell then
		return refuse(string.format("every cell is taken or quarantined (live: %s)", liveArenaNames()))
	end

	lastSerial += 1
	local arenaId = string.format("%s-%d", source.Name, lastSerial)
	local arena: Instanced = {
		arenaId = arenaId,
		players = if player then { player } else {},
		isTeams = false,
		grid = grid,
		cell = cell,
		model = nil,
		isSplit = false,
		isBuilt = false,
		state = "Opening",
		entering = false,
		hadOccupant = false,
		emptySince = nil,
	}
	arenas[arenaId] = arena
	return arena, source, nil
end

local function isOpening(arena: Instanced): boolean
	return arenas[arena.arenaId] == arena and arena.state == "Opening"
end

local function copyWhole(arena: Instanced, source: Model, home: Instance)
	local model = source:Clone() :: Model?
	if not model then
		error("the template is not Archivable", 0)
	end
	arena.model = model
	model.Name = arena.arenaId
	ArenaTemplate.stamp(model, arena.arenaId)
	-- Everything is set before parenting: the pool reads absolute
	-- positions once, and clients must get the model in one piece.
	model:PivotTo(CFrame.new(arena.grid:positionOf(arena.cell)) * model:GetPivot().Rotation)
	model.ModelStreamingMode = Enum.ModelStreamingMode.Atomic
	model.Parent = home
end

local function copySplit(arena: Instanced, source: Model, home: Instance, pace: () -> ())
	local model = ArenaCopy.shell(source)
	arena.model = model
	model.Name = arena.arenaId
	model.ModelStreamingMode = Enum.ModelStreamingMode.Atomic
	local offset = arena.grid:positionOf(arena.cell) - source:GetPivot().Position
	ArenaCopy.fill(source, model, arena.arenaId, offset, home, pace)
end

-- Copies the template into the arena's cell, gives it a session and tells
-- ArenaLifecycle. With `pace` it yields, and stops if the arena was closed
-- meanwhile. A failure closes the arena. Returns why it is not built, or nil.
local function build(arena: Instanced, mode: any, source: Model, pace: FramePacer.Pace?): string?
	local arenaId = arena.arenaId
	local function rest()
		if pace then
			pace()
			if not isOpening(arena) then
				error("closed while it was built", 0)
			end
		end
	end
	local ok, err = pcall(function()
		local home = instanceFolder()
		if pace then
			copySplit(arena, source, home, rest)
		else
			copyWhole(arena, source, home)
		end
		local model = arena.model :: Model
		-- A template can serve two modes; clients read which one this is.
		local modeKey = Modes.keyOf(mode)
		if modeKey then
			model:SetAttribute(Arena.MODE_ATTRIBUTE, modeKey)
		end
		local session = SessionRegistry.create(arenaId, mode)
		if SessionRegistry.runsRounds(mode) then
			session:start()
		end
		rest()
		if not ArenaLifecycle.opened(arenaId, model, pace) then
			error("an opened listener failed", 0)
		end
		rest()
		-- The pool is full when its listener returns, so it holds blocks now.
		local pool = BlockPoolRegistry.poolFor(arenaId)
		if not pool or #pool:getActiveBlocks() == 0 then
			error("the arena has no letters", 0)
		end
	end)
	if ok then
		arena.isBuilt = true
		return nil
	end
	if not isOpening(arena) then
		log:info(string.format("[%s] closed before it was built", arenaId))
	else
		log:error(string.format("[%s] open failed: %s", arenaId, tostring(err)))
		teardown(arena, "open failed")
	end
	return "open failed: " .. tostring(err)
end

-- Builds an arena for `player` before returning. Returns the arena id, or nil
-- and why not. `template` overrides the mode config's `arenaTemplate` name
-- (tests).
function ArenaInstancer.open(mode: any, player: Player, template: Model?): (string?, string?)
	local arena, source, refusal = reserve(mode, player, template)
	if not arena or not source then
		return nil, refusal
	end
	local problem = build(arena, mode, source, nil)
	if problem then
		return nil, problem
	end
	log:info(string.format("[%s] opened for %s in cell %d", arena.arenaId, player.Name, arena.cell))
	return arena.arenaId, nil
end

-- `open` without the freeze: the id comes back at once and a big arena is built
-- over the next frames. One that fails to build closes, and `enter` says so.
-- With no `player` it is for a team: call `setPlayers` before `enter`.
function ArenaInstancer.prepare(mode: any, player: Player?, template: Model?): (string?, string?)
	local arena, source, refusal = reserve(mode, player, template)
	if not arena or not source then
		return nil, refusal
	end
	arena.isTeams = player == nil
	local known = checked[source]
	arena.isSplit = if known then known.isSplit else splits(source)
	if not arena.isSplit then
		local problem = build(arena, mode, source, nil)
		return if problem then nil else arena.arenaId, problem
	end
	task.spawn(function()
		local startedAt = os.clock()
		local pace, stats = FramePacer.new()
		if build(arena, mode, source, pace) == nil then
			log:info(string.format("[%s] built in cell %d over %d frames (%.2f s, longest piece %.1f ms)",
				arena.arenaId, arena.cell, stats.frames, os.clock() - startedAt, stats.longestSec * 1000))
		end
	end)
	return arena.arenaId, nil
end

-- Names the team a prepared arena is for. False once it is being entered.
function ArenaInstancer.setPlayers(arenaId: string, players: { Player }): boolean
	local arena = arenas[arenaId]
	if not arena or not isOpening(arena) or arena.entering then
		return false
	end
	arena.players = table.clone(players)
	return true
end

-- Waits, at most STREAM_TIMEOUT_SEC, for the area to be sent to the player.
-- The engine's own timeout is passed too but not relied on: it has been
-- reported to yield on with CharacterAutoLoads off, as it is here.
local function awaitStream(player: Player, position: Vector3)
	local finished = false
	task.spawn(function()
		local ok, err = pcall(function()
			player:RequestStreamAroundAsync(position, ArenaInstancerConstants.STREAM_TIMEOUT_SEC)
		end)
		if not ok then
			log:warn(string.format("Stream request for %s failed: %s", player.Name, tostring(err)))
		end
		finished = true
	end)
	local deadline = os.clock() + ArenaInstancerConstants.STREAM_TIMEOUT_SEC
	while not finished and os.clock() < deadline do
		task.wait()
	end
end

-- Where players land, as near as is known before they do.
local function landingPosition(arena: Instanced): Vector3
	local pad = SpawnManager.getSpawnPoints(arena.arenaId)[1]
	return if pad then pad.Position else (arena.model :: Model):GetPivot().Position
end

-- Starts sending a built arena to players who are likely to enter it soon.
function ArenaInstancer.preload(arenaId: string, players: { Player })
	local arena = arenas[arenaId]
	if not arena or not arena.isBuilt or not isOpening(arena) then
		return
	end
	local position = landingPosition(arena)
	for _, player in players do
		task.spawn(awaitStream, player, position)
	end
end

function ArenaInstancer.isBuilt(arenaId: string): boolean
	local arena = arenas[arenaId]
	return arena ~= nil and arena.isBuilt
end

-- Why the player cannot be moved in any more, or nil when they can.
local function entryProblem(player: Player): string?
	if not player.Parent then
		return "the player left"
	end
	local session = SessionRegistry.forPlayer(player)
	if not session or session:getArenaId() ~= Arena.LOBBY_ID then
		return "the player is no longer in the lobby"
	end
	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	if not humanoid or humanoid.Health <= 0 then
		return "the player has no living character"
	end
	return nil
end

-- Runs `wait` for every player at once and returns when all are done.
local function awaitAll(players: { Player }, position: Vector3, wait: (Player, Vector3) -> ())
	local pending = #players
	for _, player in players do
		task.spawn(function()
			local ok, err = pcall(wait, player, position)
			if not ok then
				log:warn(string.format("Waiting for %s's area failed: %s", player.Name, tostring(err)))
			end
			pending -= 1
		end)
	end
	while pending > 0 do
		task.wait()
	end
end

-- The second half of opening, and the only part that yields: holds the players
-- in the hub (PlayerState Queued) until the arena is built and sent to them,
-- then transfers them. Somebody who cannot go any more stays behind; when nobody
-- can, the arena closes. Returns whether anybody entered, why not, and who was
-- left behind. `awaitArea` replaces the stream wait (tests).
function ArenaInstancer.enter(
	arenaId: string,
	awaitArea: ((Player, Vector3) -> ())?
): (boolean, string?, { Player })
	local arena = arenas[arenaId]
	if not arena or arena.state ~= "Opening" or arena.entering then
		return false, "not an arena waiting to be entered", {}
	end
	arena.entering = true
	local players = arena.players
	local entered: { Player } = {}
	local leftBehind: { Player } = {}

	local ok, err = pcall(function()
		for _, player in players do
			SessionRegistry.setQueued(player, true)
		end
		while isOpening(arena) and not arena.isBuilt do
			task.wait()
		end
		if not isOpening(arena) then
			error("the arena is no longer opening", 0)
		end
		awaitAll(players, landingPosition(arena), awaitArea or awaitStream)
		if not isOpening(arena) then
			error("the arena is no longer opening", 0)
		end
		for _, player in players do
			local problem = entryProblem(player)
			if not problem then
				-- One player's failure must not strand the rest of the team.
				local moved, result = pcall(SessionRegistry.transferPlayer, player, arenaId)
				problem = if not moved then tostring(result) elseif not result then "the transfer was refused" else nil
			end
			if problem then
				table.insert(leftBehind, player)
				log:info(string.format("[%s] %s did not enter: %s", arenaId, player.Name, problem))
			else
				table.insert(entered, player)
			end
		end
	end)

	if not ok and #entered == 0 then
		leftBehind = table.clone(players)
	end
	for _, player in leftBehind do
		if player.Parent then
			SessionRegistry.setQueued(player, false)
		end
	end
	if #entered > 0 then
		-- A close during the transfer wins.
		if arenas[arenaId] == arena then
			arena.state = "Open"
			arena.hadOccupant = true
			if arena.isTeams then
				arena.players = {}
			end
		end
		return true, nil, leftBehind
	end

	local reason = if ok then "nobody could be moved in" else tostring(err)
	log:info(string.format("[%s] not entered: %s", arenaId, reason))
	ArenaInstancer.close(arenaId, "entry failed: " .. reason)
	return false, reason, leftBehind
end

-- The sweep's rule (pure): close an arena that has had its player and now has
-- nobody, waiting out the grace while its round is still Active.
function ArenaInstancer.shouldClose(
	state: State,
	hadOccupant: boolean,
	rosterCount: number,
	roundActive: boolean,
	emptySec: number
): boolean
	if state ~= "Open" or not hadOccupant or rosterCount > 0 then
		return false
	end
	return not roundActive or emptySec >= ArenaInstancerConstants.CLOSE_GRACE_SEC
end

-- One pass over the live arenas, at time `now` (os.clock).
function ArenaInstancer.sweep(now: number)
	local emptied: { string } = {}
	for arenaId, arena in arenas do
		local session = SessionRegistry.forArena(arenaId)
		local rosterCount = if session then session:getPlayerCount() else 0
		if rosterCount > 0 then
			arena.emptySince = nil
			continue
		end
		local since = arena.emptySince or now
		arena.emptySince = since
		local active = session ~= nil and session:isActive()
		if ArenaInstancer.shouldClose(arena.state, arena.hadOccupant, rosterCount, active, now - since) then
			table.insert(emptied, arenaId)
		end
	end
	for _, arenaId in emptied do
		ArenaInstancer.close(arenaId, "empty")
	end
end

-- Starts the sweep. Safe to call again.
function ArenaInstancer.start()
	if sweepThread then
		return
	end
	sweepThread = task.spawn(function()
		while true do
			task.wait(ArenaInstancerConstants.SWEEP_INTERVAL_SEC)
			local ok, err = pcall(ArenaInstancer.sweep, os.clock())
			if not ok then
				log:error("Sweep failed: " .. tostring(err))
			end
		end
	end)
end

-- Closes an arena. Safe to call twice, and on an id that is not live; returns
-- whether this call did the closing.
--
-- It fires no RoundEnded. A caller that wants the round's listeners told lets
-- the round end first (the sweep's grace does); anything holding per-arena
-- state must otherwise drop it on ArenaLifecycle.onClosing. The mode itself is
-- told: RoundManager.disable calls its `onRoundEnd` for a round cut short.
function ArenaInstancer.close(arenaId: string, reason: string): boolean
	local arena = arenas[arenaId]
	if not arena or arena.state == "Closing" then
		return false
	end
	teardown(arena, reason)
	return true
end

function ArenaInstancer.isSweeping(): boolean
	return sweepThread ~= nil
end

-- Undoes `start`: ends the sweep and closes every live arena. An `enter` still
-- waiting finds its arena gone and gives up. Safe to call twice, and `start`
-- works again after it.
function ArenaInstancer.stop()
	if sweepThread then
		task.cancel(sweepThread)
		sweepThread = nil
	end
	for arenaId in table.clone(arenas) do
		ArenaInstancer.close(arenaId, "instancer stopped")
	end
end

return ArenaInstancer
