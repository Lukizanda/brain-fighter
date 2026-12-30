-- Level-art loader. Dev tooling, not game code. `levelart.project.json` maps this file
-- to ServerStorage.LevelArtRun and the folder it sits in to ServerStorage.LevelArt.
-- Runs one build file by its path in tools/levelart and returns what the file returns:
--   return require(game.ServerStorage.LevelArtRun:Clone())("gym/kits/cover.luau")
-- `loadstring` keeps the file's own name and line number in an error. See README.md.

local ServerStorage = game:GetService("ServerStorage")

local ROOT_NAME = "LevelArt"
local PRELUDE_NAME = "LevelArtPrelude"
local CONNECT_HINT = "connect Rojo to `rojo serve levelart.project.json`, see tools/levelart/README.md"

local function fail(message: string): never
	error("LevelArtRun: " .. message, 0)
end

local function find(file: string): ModuleScript
	local node: Instance? = ServerStorage:FindFirstChild(ROOT_NAME)
	if not node then
		fail("ServerStorage." .. ROOT_NAME .. " is missing (" .. CONNECT_HINT .. ")")
	end
	for _, name in string.split((file:gsub("%.luau$", "")), "/") do
		node = (node :: Instance):FindFirstChild(name)
		if not node then
			fail(file .. " is not in ServerStorage." .. ROOT_NAME .. " (not synced yet? " .. CONNECT_HINT .. ")")
		end
	end
	if not (node :: Instance):IsA("ModuleScript") then
		fail(file .. " is not a file")
	end
	return node :: ModuleScript
end

return function(file: string): any
	if not ServerStorage:FindFirstChild(PRELUDE_NAME) then
		fail("ServerStorage." .. PRELUDE_NAME .. " is missing (" .. CONNECT_HINT .. ")")
	end
	local chunk, syntaxError = loadstring(find(file).Source, file)
	if not chunk then
		fail(tostring(syntaxError))
	end
	local ok, result = xpcall(chunk :: any, function(message)
		return tostring(message) .. "\n" .. debug.traceback()
	end)
	if not ok then
		fail(file .. " failed: " .. tostring(result))
	end
	return result
end
