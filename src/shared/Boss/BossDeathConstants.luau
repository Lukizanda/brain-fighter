--!strict

----------------------------------------------------------------------
-- BossDeathConstants
----------------------------------------------------------------------
-- The beats of a boss's death: the last hit, staggering, swelling, the burst,
-- the players get their view back. The server (BossDeath, BossService), the
-- body (BossPoses/DeathMotion) and the cutscene (BossDeathScene) all run from
-- here so they stay together.
--
-- Every beat is counted from the instant on the boss's DIED_AT_ATTRIBUTE, in
-- `workspace:GetServerTimeNow()` time, so everyone sees the same death at the
-- same moment and a late arrival sees it from there.
----------------------------------------------------------------------

-- When it bursts.
local BURST_AT_SEC = 3.8

local BossDeathConstants = {
	-- On the boss. Only a boss with an animated body gets it, so its presence
	-- is what says there is a death to watch.
	DIED_AT_ATTRIBUTE = "BossDiedAt",

	BURST_AT_SEC = BURST_AT_SEC,
	-- The cutscene is over and players may move.
	END_SEC = 7.6,
	-- Once everyone has skipped it: how long the result card stays before the
	-- way home. The Brain score counts up first and then stays for about 4 s.
	SKIPPED_CARD_SEC = 6,

	-- The corpse stays past the burst, for a client that hears of it late.
	-- The body is out of sight by then and its debris outlives it.
	CORPSE_SEC = BURST_AT_SEC + 1,
	-- A boss without that body just falls down.
	PLAIN_CORPSE_SEC = 2,

	-- The players are held this long after the death, once their cameras are on
	-- the boss: being held turns a player's own camera (StartFacing).
	HOLD_AFTER_SEC = 0.25,
	-- In an arena without rounds the next boss waits for the cutscene, plus
	-- this.
	RESPAWN_MARGIN_SEC = 0.5,
}

return BossDeathConstants
