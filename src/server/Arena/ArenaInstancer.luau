--!strict

----------------------------------------------------------------------
-- ArenaInstancer
----------------------------------------------------------------------
-- Which instanced arenas exist, their cells, their state, opening and closing
-- them. An arena is cloned from a template for one known player and destroyed
-- afterwards (wiki/design/arena-instancing.md § Bot duel). Block pools and
-- other arena-scoped systems hear about it through ArenaLifecycle.
--
-- `open` builds the arena and moves nobody; `enter` holds the player in the
-- hub while it streams in, checks nothing changed and transfers them. After
-- that a sweep (`start`) closes the arena once its roster is empty, which is
-- what every exit comes to: round over, return pad, disconnect, leaving the
-- countdown. `close` sends home whoever is still mapped to its session, and
-- `stop` ends the sweep and closes every arena.
--
-- Only `enter` yields.
----------------------------------------------------------------------

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")
local ServerStorage = game:GetService("ServerStorage")

local Arena = require(ReplicatedStorage.Shared.GameMode.Arena)
local Logger = require(ReplicatedStorage.Shared.Core.Logger)
local SessionRegistry = require(ServerScriptService.Server.GameMode.Scripts.SessionRegistry)
local ArenaGrid = require(script.Parent.ArenaGrid)
local ArenaInstancerConstants = require(script.Parent.ArenaInstancerConstants)
local ArenaLifecycle = require(script.Parent.ArenaLifecycle)
local ArenaTemplate = require(script.Parent.ArenaTemplate)
local SceneTemplates = require(script.Parent.SceneTemplates)
local BlockPoolRegistry = require(ServerScriptService.Server.BlockSpawner.BlockPoolRegistry)
local SpawnManager = require(ServerScriptService.Server.GameMode.Scripts.GameModeService.SpawnManager)

local log = Logger.new("ArenaInstancer")

export type State = "Opening" | "Open" | "Closing"

type Instanced = {
	arenaId: string,
	player: Player,
	grid: ArenaGrid.ArenaGrid,
	cell: number,
	model: Model,
	state: State,
	-- True while `enter` is under way, so it cannot run twice.
	entering: boolean,
	-- Set once the player has been transferred in.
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
		if arena.player == player then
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

local function refuse(player: Player, reason: string): (string?, string?)
	log:warn(string.format("No arena for %s: %s", player.Name, reason))
	return nil, reason
end

-- Validates the mode's template and logs what is wrong with it.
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
	local valid, problems = ArenaTemplate.validate(source, config.spawnTag)
	if not valid then
		log:error(string.format("Invalid arena template %s: %s", source:GetFullName(), table.concat(problems, "; ")))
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
	teardownStep(arenaId, "destroy model", function()
		arena.model:Destroy()
	end)
	arena.grid:release(arena.cell, os.clock())
	arenas[arenaId] = nil
	log:info(string.format("[%s] closed (%s) — cell %d quarantined", arenaId, reason, arena.cell))
end

-- Clones the mode's template into a free cell, gives it a session and tells
-- ArenaLifecycle. Returns the arena id, or nil and why not. `template`
-- overrides the mode config's `arenaTemplate` name (tests).
function ArenaInstancer.open(mode: any, player: Player, template: Model?): (string?, string?)
	local held = ArenaInstancer.arenaOf(player)
	if held then
		return refuse(player, "already has arena " .. held)
	end

	local config = mode.getConfig()
	local source = template
	if not source and type(config.arenaTemplate) == "string" then
		source = ArenaInstancer.findTemplate(config.arenaTemplate)
	end
	if not source then
		return refuse(player, string.format("no arena template (%s)", tostring(config.arenaTemplate)))
	end

	if not ArenaInstancer.checkTemplate(mode, source) then
		return refuse(player, "invalid arena template " .. source.Name)
	end

	local grid = getGrid(source.Name)
	local cell = grid:allocate(os.clock())
	if not cell then
		return refuse(player, string.format("every cell is taken or quarantined (live: %s)", liveArenaNames()))
	end

	local model = source:Clone() :: Model?
	if not model then
		grid:release(cell, os.clock())
		return refuse(player, "the template is not Archivable")
	end

	lastSerial += 1
	local arenaId = string.format("%s-%d", source.Name, lastSerial)
	local arena: Instanced = {
		arenaId = arenaId,
		player = player,
		grid = grid,
		cell = cell,
		model = model,
		state = "Opening",
		entering = false,
		hadOccupant = false,
		emptySince = nil,
	}
	arenas[arenaId] = arena

	local ok, err = pcall(function()
		model.Name = arenaId
		ArenaTemplate.stamp(model, arenaId)
		-- Everything is set before parenting: the pool reads absolute
		-- positions once, and clients must get the model in one piece.
		model:PivotTo(CFrame.new(grid:positionOf(cell)) * model:GetPivot().Rotation)
		model.ModelStreamingMode = Enum.ModelStreamingMode.Atomic
		model.Parent = instanceFolder()
		local session = SessionRegistry.create(arenaId, mode)
		if SessionRegistry.runsRounds(mode) then
			session:start()
		end
		if not ArenaLifecycle.opened(arenaId, model) then
			error("an opened listener failed", 0)
		end
		-- The pool fills synchronously when it starts, so it holds blocks now.
		local pool = BlockPoolRegistry.poolFor(arenaId)
		if not pool or #pool:getActiveBlocks() == 0 then
			error("the arena has no letters", 0)
		end
	end)
	if not ok then
		log:error(string.format("[%s] open failed: %s", arenaId, tostring(err)))
		teardown(arena, "open failed")
		return nil, "open failed: " .. tostring(err)
	end

	log:info(string.format("[%s] opened for %s in cell %d", arenaId, player.Name, cell))
	return arenaId, nil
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

-- Why the player cannot be moved in any more, or nil when they can.
local function entryProblem(arena: Instanced): string?
	local player = arena.player
	if arenas[arena.arenaId] ~= arena or arena.state ~= "Opening" then
		return "the arena is no longer opening"
	end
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

-- The second half of opening, and the only part that yields: holds the player
-- in the hub (PlayerState Queued) while the arena streams to them, then
-- transfers them. Anything that changed meanwhile closes the arena instead.
-- `awaitArea` replaces the stream wait (tests).
function ArenaInstancer.enter(arenaId: string, awaitArea: ((Player, Vector3) -> ())?): (boolean, string?)
	local arena = arenas[arenaId]
	if not arena or arena.state ~= "Opening" or arena.entering then
		return false, "not an arena waiting to be entered"
	end
	arena.entering = true
	local player = arena.player

	local ok, problem = pcall(function(): string?
		SessionRegistry.setQueued(player, true)
		local pad = SpawnManager.getSpawnPoints(arenaId)[1]
		local wait: (Player, Vector3) -> () = awaitArea or awaitStream
		wait(player, if pad then pad.Position else arena.model:GetPivot().Position)
		local reason = entryProblem(arena)
		if reason then
			return reason
		end
		if not SessionRegistry.transferPlayer(player, arenaId) then
			return "the transfer was refused"
		end
		return nil
	end)
	if ok and problem == nil then
		-- A close during the transfer wins.
		if arenas[arenaId] == arena then
			arena.state = "Open"
			arena.hadOccupant = true
		end
		return true, nil
	end

	local reason = tostring(problem)
	log:info(string.format("[%s] %s did not enter: %s", arenaId, player.Name, reason))
	ArenaInstancer.close(arenaId, "entry failed: " .. reason)
	if player.Parent then
		SessionRegistry.setQueued(player, false)
	end
	return false, reason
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
