--!strict

----------------------------------------------------------------------
-- LoosePropConstants
----------------------------------------------------------------------
-- What level props that can be knocked about weigh, and what knocks them.
-- Speeds are studs per second given to a prop of heft 1.
----------------------------------------------------------------------

export type Push = { radius: number, speed: number }

return {
	-- On the Model of one prop. Written by tools/levelart/loose_props.luau.
	TAG = "LooseProp",
	-- Every push is divided by it. Absent: 1, a training cone.
	HEFT_ATTRIBUTE = "PropHeft",

	FOLDER_NAME = "LoosePropBodies",
	FRAME_NAME = "LoosePropFrame",

	----------------------------------------------------------------------
	-- The body
	----------------------------------------------------------------------
	-- The boards are drawn at most this far over the floor that is solid.
	MAX_LIFT_STUDS = 0.5,
	PHYSICS = PhysicalProperties.new(0.4, 0.5, 0.35),
	-- Share of its speed lost per second, so nothing rolls for ever.
	SLIDE_DRAG = 0.5,
	SPIN_DRAG = 1.2,
	MAX_SPEED = 90,
	MAX_SPIN = 25,

	-- Slower than this for SETTLE_SEC, it stays where it lies.
	SETTLE_SPEED = 0.6,
	SETTLE_SPIN = 0.6,
	SETTLE_SEC = 0.4,

	-- Back to its place once it has lain still this long with the local player
	-- this far from both ends of the move, or at once after falling this far.
	RESTORE_AFTER_SEC = 60,
	RESTORE_CLEAR_STUDS = 60,
	FALL_STUDS = 30,
	TIDY_EVERY_SEC = 1,

	----------------------------------------------------------------------
	-- Kicks
	----------------------------------------------------------------------
	-- How near a body's side the prop's side has to come.
	KICK_REACH_STUDS = 0.4,
	-- Its middle, above the feet: a jump clears it.
	KICK_BELOW_STUDS = 1,
	KICK_ABOVE_STUDS = 3.5,
	-- Slower toward it than this, and it is not a kick.
	KICK_MIN_SPEED = 5,
	KICK_SPEED_SHARE = 1.35,
	KICK_MAX_SPEED = 60,
	KICK_LIFT = 0.55,
	-- 0: straight away from the body. 1: the way the body is going.
	KICK_FOLLOW = 0.6,
	KICK_COOLDOWN_SEC = 0.25,

	-- Radians per second of topple for each stud per second of push.
	TOPPLE_PER_SPEED = 0.35,
	-- A turn about its own axis, either way, up to this.
	TWIST_MAX = 6,

	----------------------------------------------------------------------
	-- Blasts
	----------------------------------------------------------------------
	BLAST_LIFT = 0.6,
	-- Share of the speed left at the edge.
	BLAST_EDGE_SHARE = 0.3,

	-- A shockwave brings its own radius (Ground Slam, bomb bursts, the duel
	-- Shield, splash damage).
	SHOCKWAVE_SPEED = 45,
	BOMB_SPEED = 45,

	-- Effects that come with no radius, by VfxConfig.EFFECTS key. One that is
	-- not here moves nothing.
	EFFECTS = {
		impact_damage      = { radius = 8, speed = 26 }, -- Firebolt, boss bolts
		impact_damage_t2   = { radius = 11, speed = 40 },
		impact_damage_t3   = { radius = 20, speed = 60 }, -- Inferno
		impact_chill       = { radius = 8, speed = 18 }, -- Frost Nip
		impact_knockup     = { radius = 10, speed = 40 },
		impact_wall        = { radius = 8, speed = 30 }, -- Stone Wall comes up
		wall_break         = { radius = 9, speed = 32 },
		scramble_land      = { radius = 10, speed = 30 },
		boss_ward_break    = { radius = 25, speed = 40 },
		boss_entrance_land = { radius = 35, speed = 45 },
	} :: { [string]: Push },

	-- Blizzard's wind: this often, round the middle and a little up.
	GUST_EVERY_SEC = 0.5,
	GUST_SPEED = 11,
	GUST_LIFT = 8,
}
