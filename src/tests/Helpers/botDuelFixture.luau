--!strict

----------------------------------------------------------------------
-- botDuelFixture
----------------------------------------------------------------------
-- A bot duel arena built in code, far from the scene, and a real
-- `PvPBotDuel` session running in it, so `BotDuelService` is driven by the
-- round events it listens to. The test mode only shortens the countdown and
-- the respawn, and can be told to end the round.
----------------------------------------------------------------------

local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")

local Arena = require(ReplicatedStorage.Shared.GameMode.Arena)
local LetterBlocks = require(ReplicatedStorage.Shared.LetterBlocks)
local GameModeConstants = require(ReplicatedStorage.Shared.GameMode.GameModeConstants)
local PvPBotDuel = require(ReplicatedStorage.Shared.GameMode.Modes.PvPBotDuel)

local MODE_KEY = "PvPBotDuel"
local ORIGIN = Vector3.new(0, 600, 3000)
-- The real arena's inner floor (design/bot-duel § Footprint). The bot's
-- movement limits reach X 94 and Z ±64 from the centre, so a smaller floor
-- with no walls lets it walk off the edge mid-test.
local FLOOR_SIZE = Vector3.new(200, 2, 140)
local PAD_SIZE = Vector3.new(6, 1, 6)
local BOT_PAD_OFFSET = Vector3.new(25, 1.5, 0)
-- The second is the farther one from a human standing on the first.
local HUMAN_PAD_OFFSETS = { Vector3.new(-25, 1.5, 12), Vector3.new(-25, 1.5, -12) }

local RESPAWN_SEC = 2
local SPAWN_TIMEOUT_SEC = 10
local POLL_SEC = 0.1

export type Duel = {
	arenaId: string,
	session: any,
	combatant: any,
	human: Player,
	botPad: BasePart?,
	humanPads: { BasePart },
	parts: { BasePart },
	-- Set to end the round on the session's next tick: a human win, unless
	-- `winnerId` names another winner.
	endRound: boolean,
	winnerId: number?,
}

local fixture = {}

fixture.RESPAWN_SEC = RESPAWN_SEC
-- The arena's centre: the pivot a brain measures from.
fixture.ORIGIN = ORIGIN

local function registry(): any
	return require(ServerScriptService.Server.GameMode.Scripts.SessionRegistry)
end

local function part(name: string, size: Vector3, offset: Vector3, arenaId: string, tag: string?): Part
	local p = Instance.new("Part")
	p.Name = name
	p.Anchored = true
	p.Size = size
	p.Position = ORIGIN + offset
	p:SetAttribute(Arena.ID_ATTRIBUTE, arenaId)
	if tag then
		CollectionService:AddTag(p, tag)
	end
	p.Parent = workspace
	return p
end

function fixture.waitUntil(predicate: () -> boolean, timeoutSec: number): boolean
	local deadline = os.clock() + timeoutSec
	while os.clock() < deadline do
		if predicate() then
			return true
		end
		task.wait(POLL_SEC)
	end
	return predicate()
end

local function testMode(holder: { endRound: boolean, winnerId: number? }, winnerId: number, countdownSec: number)
	local mode = setmetatable({}, { __index = PvPBotDuel }) :: any
	mode.getConfig = function()
		local config = PvPBotDuel.getConfig()
		config.countdownSec = countdownSec
		config.respawnTime = RESPAWN_SEC
		return config
	end
	mode.checkWinCondition = function()
		if holder.endRound then
			return true, holder.winnerId or winnerId, GameModeConstants.RoundOutcome.ScoreLimit
		end
		return false, nil, nil
	end
	return mode
end

-- Marks `instance` as this arena's slot, as a cloned arena's Model is: the
-- slot's mode is what makes a cast here a duel cast.
local function markSlot(instance: Instance)
	instance:SetAttribute(Arena.MODE_ATTRIBUTE, MODE_KEY)
	CollectionService:AddTag(instance, Arena.SLOT_TAG)
end

-- The arena Model the service gives a bot its brain for.
local function slotModel(arenaId: string): Model
	local model = Instance.new("Model")
	model.Name = "BotDuelTestSlot"
	model.WorldPivot = CFrame.new(ORIGIN)
	model:SetAttribute(Arena.ID_ATTRIBUTE, arenaId)
	markSlot(model)
	model.Parent = workspace
	return model
end

-- A letter block of this duel's arena, `offset` from its centre.
function fixture.block(duel: Duel, letter: string, color: string, offset: Vector3): Model
	local block = LetterBlocks.spawn(letter, color, CFrame.new(ORIGIN + offset), workspace)
	block:SetAttribute(Arena.ID_ATTRIBUTE, duel.arenaId)
	table.insert(duel.parts, block :: any)
	return block
end

-- A solid wall centred `offset` from the arena's centre.
function fixture.wall(duel: Duel, size: Vector3, offset: Vector3): Part
	local wall = part("BotDuelTestWall", size, offset, duel.arenaId, nil)
	table.insert(duel.parts, wall)
	return wall
end

-- Builds the arena, moves `human` into it and starts its round. Returns once
-- the bot has a body, or after a timeout (`combatant.Character` then nil).
-- Without `arenaModel` the rig stands still, for a test that drives it.
-- `opensWithCountdown` announces the arena before the human arrives, as
-- ArenaInstancer does, and counts down that many seconds.
function fixture.open(
	arenaId: string,
	human: Player,
	options: { noBotPad: boolean?, arenaModel: boolean?, opensWithCountdown: number? }?
): Duel
	local duel = { arenaId = arenaId, human = human, humanPads = {}, parts = {}, endRound = false } :: any

	table.insert(duel.parts, part("BotDuelTestFloor", FLOOR_SIZE, Vector3.zero, arenaId, nil))
	for index, offset in HUMAN_PAD_OFFSETS do
		local pad = part("BotDuelTestPad" .. index, PAD_SIZE, offset, arenaId, Arena.SpawnTags.PvPArena)
		table.insert(duel.humanPads, pad)
		table.insert(duel.parts, pad)
	end
	if not (options and options.noBotPad) then
		duel.botPad = part("BotDuelTestBotPad", PAD_SIZE, BOT_PAD_OFFSET, arenaId, Arena.SpawnTags.BotDuel)
		table.insert(duel.parts, duel.botPad)
	end

	if options and options.arenaModel then
		table.insert(duel.parts, slotModel(arenaId) :: any)
	else
		-- A slot that is a Part gets the bot no brain.
		markSlot(duel.parts[1])
	end

	local SessionRegistry = registry()
	local countdownSec = options and options.opensWithCountdown
	duel.session = SessionRegistry.create(arenaId, testMode(duel, human.UserId, countdownSec or 0))
	duel.combatant = duel.session:getOpponent()
	if countdownSec then
		local ArenaLifecycle = require(ServerScriptService.Server.Arena.ArenaLifecycle) :: any
		-- An empty stand-in: the listeners look for letter volumes in it.
		ArenaLifecycle.opened(arenaId, Instance.new("Model"))
		fixture.waitUntil(function()
			return duel.combatant.Character ~= nil
		end, SPAWN_TIMEOUT_SEC)
	end
	SessionRegistry.transferPlayer(human, arenaId)
	duel.session:start()

	fixture.waitUntil(function()
		return duel.combatant.Character ~= nil
	end, SPAWN_TIMEOUT_SEC)
	return duel
end

function fixture.close(duel: Duel?)
	if not duel then
		return
	end
	-- The same order as ArenaInstancer's teardown: send home, closing
	-- listeners, destroy the session. Without the closing step the bot would
	-- stand on the shared ORIGIN until the watchdog, in the next test's way.
	local SessionRegistry = registry()
	SessionRegistry.transferPlayer(duel.human, Arena.LOBBY_ID)
	local ArenaLifecycle = require(ServerScriptService.Server.Arena.ArenaLifecycle) :: any
	ArenaLifecycle.closing(duel.arenaId)
	SessionRegistry.destroy(duel.arenaId)
	for _, p in duel.parts do
		p:Destroy()
	end
end

return fixture
