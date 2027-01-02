--!strict

----------------------------------------------------------------------
-- PvEBossSolo
----------------------------------------------------------------------
-- The boss fight for one player, who enters without waiting for anybody, so
-- nobody can turn a solo score into a team one (wiki/design/solo-boss.md).
-- Every rule is PvEBoss's own: both kinds of fight feed one solo ranking, so a
-- difference here would make it unfair. Opened by ArenaInstancer from the Boss
-- Fight door, which finds it through PvEBoss's `soloMode`.
----------------------------------------------------------------------

local PvEBoss = require(script.Parent.PvEBoss)

local ONE_PLAYER = 1

local PvEBossSolo: any = table.clone(PvEBoss)

PvEBossSolo.name = "PvE Boss Solo"

function PvEBossSolo.getConfig()
	local config: any = PvEBoss.getConfig()
	config.minPlayers = ONE_PLAYER
	config.maxPlayers = ONE_PLAYER
	config.soloMode = nil
	config.teamStart = nil
	return config
end

return PvEBossSolo
