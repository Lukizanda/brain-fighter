--!strict
--[[
	SeeThroughConstants
	Tuning for SeeThrough, the client-side fade of level geometry that stands
	between the camera and the player.
]]

local SeeThroughConstants = {}

-- Direct children of Workspace that hold level geometry. InstancedArenas is
-- where the server parents its bot-duel clones
-- (ArenaInstancerConstants.INSTANCE_FOLDER_NAME, which a client cannot read).
SeeThroughConstants.LEVEL_ROOT_NAMES = table.freeze({
	Arena = true,
	Lobby = true,
	LobbyArt = true,
	DuelPads = true,
	IslandReviewArt = true,
	InstancedArenas = true,
})

-- A part at or above this Transparency is not seen, so it is never faded.
SeeThroughConstants.MAX_VISIBLE_TRANSPARENCY = 0.9
-- LocalTransparencyModifier of a fully faded part.
SeeThroughConstants.FADED_MODIFIER = 0.8
-- How far a modifier may read from what was written and still count as ours.
SeeThroughConstants.MODIFIER_EPSILON = 0.001

-- Radius around the camera-focus segment that still counts as in the way.
SeeThroughConstants.SEGMENT_RADIUS_STUDS = 1.5
-- Looking through a wall, clearing only the line to the player leaves boards and
-- rails across the picture. So everything up to the wall is tested over the
-- whole view: rays this far apart (offset per stud of depth, about a 70 degree
-- wide screen), reaching a little past the wall's inner face.
SeeThroughConstants.VIEW_RAY_RIGHT = table.freeze({ -1.1, -0.55, 0, 0.55, 1.1 })
SeeThroughConstants.VIEW_RAY_UP = table.freeze({ -0.65, 0, 0.65 })
SeeThroughConstants.VIEW_PAST_WALL_STUDS = 2
-- The tested segment ends this far before the focus.
SeeThroughConstants.FOCUS_CLEARANCE_STUDS = 2
-- A part whose top is this far below the focus, or lower, is floor. The focus
-- of a standing player is about 4.5 above the feet, so this keeps steps and
-- low daises solid too.
SeeThroughConstants.FLOOR_BELOW_FOCUS_STUDS = 3
-- A part at least this wide both ways, and this many times wider than tall, is
-- floor as soon as its top is below the focus (a fallen player's focus is
-- close to the ground).
SeeThroughConstants.SLAB_MIN_WIDTH_STUDS = 8
SeeThroughConstants.SLAB_WIDTH_TO_HEIGHT = 2
-- From this much of the full fade on, a part no longer hides what is behind it.
SeeThroughConstants.CLEAR_ALPHA = 0.5
-- A part at or above this Transparency never hid anything.
SeeThroughConstants.CLEAR_TRANSPARENCY = 0.25

SeeThroughConstants.QUERY_INTERVAL_SEC = 1 / 15
SeeThroughConstants.FADE_IN_SEC = 0.12
SeeThroughConstants.FADE_OUT_SEC = 0.25
-- How long a part stays faded after the last query that found it in the way.
SeeThroughConstants.HOLD_SEC = 0.15

SeeThroughConstants.CELL_SIZE_STUDS = 32
-- A part covering more cells than this is kept in one list tested every query.
SeeThroughConstants.MAX_CELLS_PER_PART = 16
-- Turns a cell's (x, z) into one number; wider than any map is in cells.
SeeThroughConstants.CELL_KEY_STRIDE = 65536

-- Queued instances indexed per frame, so a streamed-in arena causes no hitch.
SeeThroughConstants.INDEX_BUDGET_PER_FRAME = 250

return SeeThroughConstants
