--!strict
----------------------------------------------------------------------
-- VfxStageConstants
----------------------------------------------------------------------
-- Numbers and colours for VfxStage.server.luau, the dev-only effect
-- audition stage. Lengths are in studs, times in seconds.
----------------------------------------------------------------------

return {
	-- Workspace attributes that drive the stage.
	EFFECTS_ATTRIBUTE = "VfxStage",
	INTERVAL_ATTRIBUTE = "VfxStageInterval",
	DISTANCE_ATTRIBUTE = "VfxStageDistance",
	STATUS_ATTRIBUTE = "VfxStageStatus",

	FOLDER_NAME = "VfxStage",

	DEFAULT_INTERVAL = 0.6,
	MIN_INTERVAL = 0.1,
	DEFAULT_DISTANCE = 20,

	-- Layout. Each board holds one slot per effect (plus one for the status
	-- rig). The centre gap keeps the player's own character, which sits in
	-- the middle of the screen, from hiding a slot.
	SLOT_SPACING = 5,
	CENTER_GAP = 10,
	EFFECT_HEIGHT = 3, -- above the floor strip, about torso height
	BOARD_GAP = 4, -- board face behind the row
	BOARD_HEIGHT = 14,
	BOARD_THICKNESS = 0.5,
	FLOOR_DEPTH = 10,
	FLOOR_THICKNESS = 0.2,
	FLOOR_LIFT = 0.05, -- floor top above the player's ground, avoids z-fighting

	-- Colours copied from src/server/Dev/LevelArt/prelude.luau (PALETTE).
	BRIGHT_COLOR = Color3.fromRGB(190, 174, 146), -- GymWall, the cream gym wall
	DARK_COLOR = Color3.fromRGB(40, 42, 48), -- Stage, the dark slate
	FLOOR_COLOR = Color3.fromRGB(176, 140, 102), -- GymFloor
	MATERIAL = Enum.Material.SmoothPlastic,
	-- Mid grey, so a status rig reads against both boards.
	RIG_COLOR = Color3.fromRGB(163, 162, 165),

	-- Status name -> the rig attribute a client controller draws it from.
	STATUSES = {
		frozen = { attribute = "_frozen", value = true },
		chilled = { attribute = "_chilled", value = true },
		burning = { attribute = "_burning", value = true },
		shield = { attribute = "_shield", value = 50 },
	} :: { [string]: { attribute: string, value: any } },

	-- One of SkillConstants.DAMAGEABLE_TAGS; the status controllers watch it.
	RIG_TAG = "Damageable",
}
