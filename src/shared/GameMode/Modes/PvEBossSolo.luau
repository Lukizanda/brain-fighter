--!strict

----------------------------------------------------------------------
-- PvEBossSolo
----------------------------------------------------------------------
-- The boss fight on a copy of the island that only one player can enter, so
-- nobody can turn a solo score into a team one (wiki/design/solo-boss.md).
-- Every rule is PvEBoss's own: both kinds of fight feed one solo ranking, so a
-- difference here would make it unfair. Opened by ArenaInstancer from the Boss
-- Fight door, which finds it through PvEBoss's `soloMode`.
----------------------------------------------------------------------

local PvEBoss = require(script.Parent.PvEBoss)

local ONE_PLAYER = 1
-- ArenaInstancerConstants.SCENE_TEMPLATES says where it is copied from.
local ARENA_TEMPLATE = "BossIsland"

local PvEBossSolo: any = table.clone(PvEBoss)

PvEBossSolo.name = "PvE Boss Solo"

function PvEBossSolo.getConfig()
	local config: any = PvEBoss.getConfig()
	config.minPlayers = ONE_PLAYER
	config.maxPlayers = ONE_PLAYER
	config.arenaTemplate = ARENA_TEMPLATE
	config.soloMode = nil
	return config
end

return PvEBossSolo
