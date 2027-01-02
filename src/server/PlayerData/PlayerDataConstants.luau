--!strict

----------------------------------------------------------------------
-- PlayerDataConstants — where saved data lives and what is in it
----------------------------------------------------------------------

local StatFields = require(script.Parent.StatFields)

export type Data = {
	schemaVersion: number,
	tutorialSeen: boolean,
	stats: StatFields.Stats,
}

-- Filled into older saves on load, so a new field needs a line here and nothing else.
local TEMPLATE: Data = {
	schemaVersion = 1,
	tutorialSeen = false,
	stats = {
		bossKills = 0,
		duelsWon = 0,
		words = {},
		-- Week 0 is long over, so the first write starts the current one.
		week = { number = 0, duelsWon = 0, words = {} },
	},
}

-- ProfileStore copies nested tables into a save; frozen all the way down, a
-- store that shared them instead would error rather than mix players' data.
local function deepFreeze(value: any): any
	for _, child in value do
		if type(child) == "table" then
			deepFreeze(child)
		end
	end
	return table.freeze(value)
end

return table.freeze({
	STORE_NAME = "PlayerData",
	-- Roblox's right-to-be-forgotten deletion finds keys by "User_<id>": keep the pattern.
	KEY_PREFIX = "User_",
	TEMPLATE = deepFreeze(TEMPLATE) :: Data,
	-- ProfileStore retries for ever once it is given a Cancel function, so the limit is ours.
	LOAD_TIMEOUT_SEC = 120,
	WAIT_POLL_SEC = 0.1,
})
