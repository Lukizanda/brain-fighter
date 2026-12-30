--!strict

----------------------------------------------------------------------
-- CharacterPlacement
----------------------------------------------------------------------
-- Load a new character, then stand it somewhere. Loading yields, and the
-- player can leave or be moved to another session meanwhile, so everything
-- is asked again once the character is there and the pad is picked last.
--
-- Knows nothing about sessions: `SessionRegistry.loadIntoArena` supplies the
-- questions. The body comes through a `BodySource` so a test can stand in a
-- player who leaves mid-load.
----------------------------------------------------------------------

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local GameModeConstants = require(ReplicatedStorage.Shared.GameMode.GameModeConstants)

export type BodySource = {
	-- Ask for a new character. May yield, throw or never return.
	load: () -> ...any,
	-- The new character, or nil while there is only the old one.
	current: () -> Model?,
	-- Whether the player is still on the server.
	isPresent: () -> boolean,
}

export type Request = {
	body: BodySource,
	-- Whether the player still belongs where they are about to be put.
	isCurrent: () -> boolean,
	-- Where to put them, asked only once the character has loaded.
	pickSpawn: () -> CFrame,
	-- Defaults to CHARACTER_LOAD_TIMEOUT_SEC.
	timeoutSec: number?,
}

local CharacterPlacement = {}

function CharacterPlacement.bodyOf(player: Player): BodySource
	local previous = player.Character
	return {
		load = function()
			player:LoadCharacterAsync()
		end,
		current = function(): Model?
			local character = player.Character
			return if character ~= previous then character else nil
		end,
		isPresent = function(): boolean
			return player.Parent ~= nil
		end,
	}
end

-- The new character, or nil and why there is none.
local function awaitBody(body: BodySource, timeoutSec: number): (Model?, string?)
	local load: { finished: boolean, problem: string? } = { finished = false, problem = nil }
	task.spawn(function()
		local ok, err = pcall(body.load)
		if not ok then
			load.problem = "loading failed: " .. tostring(err)
		end
		load.finished = true
	end)

	local deadline = os.clock() + timeoutSec
	while true do
		if not body.isPresent() then
			return nil, "the player left"
		end
		if load.problem then
			return nil, load.problem
		end
		local character = if load.finished then body.current() else nil
		if character then
			return character, nil
		end
		if os.clock() >= deadline then
			return nil, string.format("no character after %.1f s", timeoutSec)
		end
		task.wait()
	end
end

-- Yields. Returns true once the character stands at the picked spawn, or
-- false and why nothing was placed.
function CharacterPlacement.loadAndPlace(request: Request): (boolean, string?)
	local character, problem =
		awaitBody(request.body, request.timeoutSec or GameModeConstants.CHARACTER_LOAD_TIMEOUT_SEC)
	if not character then
		return false, problem
	end
	task.wait() -- one frame for the character to initialize
	if not request.isCurrent() then
		return false, "the player left or changed session while loading"
	end
	character:PivotTo(request.pickSpawn())
	return true, nil
end

return CharacterPlacement
