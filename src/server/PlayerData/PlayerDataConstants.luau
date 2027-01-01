--!strict

----------------------------------------------------------------------
-- PlayerDataConstants — where saved data lives and what is in it
----------------------------------------------------------------------

export type Data = {
	schemaVersion: number,
	tutorialSeen: boolean,
}

-- Filled into older saves on load, so a new field needs a line here and nothing else.
local TEMPLATE: Data = {
	schemaVersion = 1,
	tutorialSeen = false,
}

return table.freeze({
	STORE_NAME = "PlayerData",
	-- Roblox's right-to-be-forgotten deletion finds keys by "User_<id>": keep the pattern.
	KEY_PREFIX = "User_",
	TEMPLATE = table.freeze(TEMPLATE),
	-- ProfileStore retries for ever once it is given a Cancel function, so the limit is ours.
	LOAD_TIMEOUT_SEC = 120,
	WAIT_POLL_SEC = 0.1,
})
