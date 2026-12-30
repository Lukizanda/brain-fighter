--!strict
--[[
	NPCConstants
	------------
	Tunable values and named tags for the NPC system.
	Phase 0: scaffolding only — values used in later phases.
]]

local NPCConstants = {
	-- ============================================================
	-- CollectionService tags
	-- ============================================================
	TAG_NPC = "NPC",                  -- applied to spawned NPC models
	TAG_NPC_SPAWN = "NPCSpawn",       -- parts that mark where NPCs spawn
	TAG_PATROL_POINT = "PatrolPoint", -- parts that define patrol routes

	-- Attribute stamped on a spawned NPC Model naming its archetype, so
	-- the damage it deals carries a cause the kill feed can print
	-- ("Patroller") instead of "Unknown".
	ARCHETYPE_ATTRIBUTE = "Archetype",

	-- ============================================================
	-- Movement
	-- ============================================================
	DEFAULT_WALK_SPEED = 12,          -- studs/sec
	PATH_RECOMPUTE_DISTANCE = 4,      -- recompute path if target moved this far
	WAYPOINT_REACHED_DISTANCE = 4,    -- studs from waypoint to consider arrived
	MOVE_TIMEOUT_SECONDS = 8,         -- give up on a single MoveTo after this long
	-- How far a patrol point may be from an NPC and still count as part of
	-- its route. A route is local to where the rig lives: anything beyond
	-- this sits in another part of the map (another arena, or the Test Area
	-- while a harness fixture stands in the Lobby) and can only path-fail.
	-- A rig with no local points holds its ground instead of walking off.
	PATROL_ROUTE_MAX_RANGE = 200,     -- studs
	SPAWN_LIFT = 3,                   -- studs above the spawn point, so the rig does not clip into the floor

	-- ============================================================
	-- Animation
	-- ============================================================
	ANIMATION_FADE_SEC = 0.2,         -- cross-fade of the walk, idle and aim tracks
	MOVE_MAGNITUDE_THRESHOLD = 0.1,   -- Humanoid.MoveDirection above this counts as walking

	-- ============================================================
	-- Facing (Actions.FaceTarget — AlignOrientation on the rig's HRP)
	-- ============================================================
	-- Half a circle per second: fast enough to feel responsive, slow
	-- enough to read as a turn rather than a snap. Fed to the constraint
	-- as MaxAngularVelocity, so the solver enforces it.
	FACE_TURN_RATE_DEGREES = 180,
	-- How hard the constraint pulls toward the goal orientation. High
	-- enough that the rig reaches the turn rate immediately; the rate,
	-- not this, is what shapes the turn.
	FACE_RESPONSIVENESS = 50,

	-- ============================================================
	-- Perception
	-- ============================================================
	DETECTION_RANGE = 50,             -- studs — max distance to notice a player
	IDLE_TRIGGER_DISTANCE = 15,       -- enter Idle when player within this range
	PATROL_RESUME_DISTANCE = 25,      -- resume Patrol when player beyond this range
	-- Hysteresis between IDLE_TRIGGER and PATROL_RESUME prevents flicker

	-- ============================================================
	-- Combat
	-- ============================================================
	COMBAT_ENGAGE_DISTANCE = 40,      -- enter Combat if visible player is within this range
	COMBAT_DISENGAGE_DISTANCE = 55,   -- leave Combat if player beyond this range (hysteresis)
	COMBAT_RATE_OF_FIRE = 120,        -- rounds per minute (0.5s between shots)
	COMBAT_DAMAGE = 8,                -- damage per hit (lower than player weapons — NPCs are beatable)
	COMBAT_SPREAD_DEGREES = 4,        -- accuracy cone half-angle; higher = less accurate
	COMBAT_RANGE = 80,                -- max shot distance
	EYE_HEIGHT = 1.5,                 -- studs above HumanoidRootPart used for line-of-sight and aim origin

	-- ============================================================
	-- State names (string constants — avoid magic strings)
	-- ============================================================
	State = {
		Idle = "Idle",
		Patrol = "Patrol",
		Combat = "Combat",
	},

	-- ============================================================
	-- Action results (matches BT leaf semantics for future migration)
	-- ============================================================
	ActionResult = {
		Running = "Running" :: "Running",
		Success = "Success" :: "Success",
		Failure = "Failure" :: "Failure",
	},

	-- ============================================================
	-- Logging
	-- ============================================================
	LOG_THROTTLE_INTERVAL = 60,       -- frames between throttled per-NPC logs
}

return NPCConstants
