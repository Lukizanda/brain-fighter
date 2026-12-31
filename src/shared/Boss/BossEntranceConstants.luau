--!strict

----------------------------------------------------------------------
-- BossEntranceConstants
----------------------------------------------------------------------
-- The beats of a boss's entrance: asleep, stirring, eyes open, a roar, the
-- fight. The server (BossService), the body (BossPoses/Ceremony) and the
-- cutscene (BossIntro) all run from here so they stay together.
--
-- Every beat is counted back from the end, the instant players can move. A
-- repeat entrance (BossTypes `entranceRepeatSec`) is the same one, joined late.
-- Times are `workspace:GetServerTimeNow()`, the one clock server and clients
-- share.
----------------------------------------------------------------------

local BossEntranceConstants = {
	-- On the BossPoint while an entrance runs: this tag, when it ends, and
	-- whether everyone here has seen it before (no story then). The tag coming
	-- off ends the show.
	TAG = "BossEntranceTell",
	ENDS_AT_ATTRIBUTE = "BossEntranceEndsAt",
	REPEAT_ATTRIBUTE = "BossEntranceRepeat",

	-- On the boss: when its eyes open. Asleep before that; left on after.
	AWAKE_AT_ATTRIBUTE = "BossAwakeAt",

	-- It snorts, opens its eyes and heaves itself up, then slams down and
	-- roars.
	STIR_BEFORE_END_SEC = 4,
	AWAKE_BEFORE_END_SEC = 3.3,
	ROAR_BEFORE_END_SEC = 1.8,

	-- VfxConfig.EFFECTS ids played at the BossPoint through VfxBroadcast.
	STIR_VFX = "boss_entrance_start",
	ROAR_VFX = "boss_entrance_land",
}

return BossEntranceConstants
