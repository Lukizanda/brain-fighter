--!strict

----------------------------------------------------------------------
-- ChargingWallConstants
----------------------------------------------------------------------
-- The vocabulary and look of the Charging Wall, Stone Wall's duel version
-- (wiki/design/pvp-spells.md § The Charging Wall). The server module
-- (Skills/ChargingWall) and the client drawing (client/Vfx/ChargingWallVfx)
-- share it. What the spell costs, hits for and how fast it goes is in
-- SpellRegistry with every other spell's numbers.
----------------------------------------------------------------------

return {
	-- Published on the slab when its direction locks. LAUNCH_AT is written
	-- last, so a client that wakes on it reads the rest already set.
	Attribute = {
		-- GetServerTimeNow() at which it starts to travel.
		LAUNCH_AT = "_wallLaunchAt",
		-- Unit Vector3 it travels along.
		DIRECTION = "_wallDirection",
		SPEED     = "_wallSpeed",
		-- Studs it will travel before something solid, as seen at the lock.
		REACH     = "_wallReach",
		SHAKE_SEC = "_wallShakeSec",
		-- Share of its health that rival shots have taken, 0 to 1.
		DAMAGE    = "_wallDamage",
	},

	-- VfxConfig.EFFECTS keys. These reuse stone cues; a sound of its own goes
	-- in here.
	Vfx = {
		WARN  = "wall_rise_rumble",
		HIT   = "wall_break",
		TRAIL = "wall_rise_dust",
	},

	----------------------------------------------------------------------
	-- Server
	----------------------------------------------------------------------
	-- Half the width of a body, added to the slab when testing for a hit.
	BODY_RADIUS_STUDS = 1.5,
	-- The middle of the slab, which cover has to meet to stop it. Narrower
	-- than the wall, so clipping the corner of a cabinet does not end it;
	-- a person behind that corner is still covered.
	CORE_SIZE = Vector3.new(4, 4, 0.5),
	CORE_HEIGHT_STUDS = 4,
	-- With a close rival the wall rises this share of the way to them.
	PLACE_MAX_SHARE = 0.5,
	-- The slab's lifetime past the end of its travel; it never needs it.
	LIFETIME_SLACK_SEC = 1,

	----------------------------------------------------------------------
	-- Client
	----------------------------------------------------------------------
	SHAKE_STUDS = 0.35,
	SHAKE_RAD_PER_SEC = 70,
	LANE_COLOR = Color3.fromRGB(255, 90, 30),
	LANE_THICKNESS_STUDS = 0.1,
	-- Above the floor, clear of flicker against it.
	LANE_LIFT_STUDS = 0.12,
	LANE_TRANSPARENCY = 0.55,
	TRAIL_INTERVAL_SEC = 0.15,
}
