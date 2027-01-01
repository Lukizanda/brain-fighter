--!strict

----------------------------------------------------------------------
-- BreakableWallConstants
----------------------------------------------------------------------
-- The vocabulary and tuning of the BreakableWalls system. Shared rather
-- than server-only because the client reads the tag, the attribute names
-- and the state names to draw a wall; only the server reads the damage and
-- timing numbers. See wiki/design/boss-arena.md § Contract between the
-- three pieces — the names here ARE that contract.
----------------------------------------------------------------------

local BreakableWallConstants = {}

-- A wall is one anchored BasePart carrying this tag.
BreakableWallConstants.TAG = "BreakableWall"

-- An invisible, non-colliding BasePart that covers the ground beyond a gate.
-- A regenerating wall whose `GateId` matches the zone's (same arena) does not
-- re-seal while a living player's character is inside it.
BreakableWallConstants.ZONE_TAG = "GateHoldZone"

-- Attributes the level author sets on the part (all optional).
BreakableWallConstants.Authored = {
	MaxHealth = "MaxHealth", -- number; absent = DEFAULT_MAX_HEALTH
	RegenSec  = "RegenSec",  -- number; absent or 0 = gone for the round
	-- string; names the gate. Also set on a GateHoldZone part to pair it with
	-- the walls of the same id in the same arena, and read by the word-kit
	-- watcher (a kit's `KitGate` refers to it). Absent or "" = no gate.
	GateId    = "GateId",
	-- boolean; true = player and bot shots wear the wall down too
	-- (SPELL_WALL_DAMAGE). Absent or false = boss attacks only.
	SpellDamage = "SpellDamage",
	-- number, studs; a re-seal also waits while a character is this close to
	-- the wall. Absent or 0 = only while one is inside it.
	RegenClearance = "RegenClearance",
	-- The arena id attribute is `Arena.ID_ATTRIBUTE` ("ArenaId"), read with
	-- `Arena.idOf` so absence means the Default arena, as everywhere else.
}

-- Attributes the server publishes on the part; the client reads them.
BreakableWallConstants.Published = {
	Health = "WallHealth",
	State  = "WallState",
}

BreakableWallConstants.State = {
	Intact   = "intact",
	Cracked  = "cracked",
	Critical = "critical",
	Broken   = "broken",
}

----------------------------------------------------------------------
-- Damage
----------------------------------------------------------------------
-- Health is counted in fireball hits: one boss fireball is one unit, so
-- every other number below reads as "how many fireballs is this".
BreakableWallConstants.FIREBALL_WALL_DAMAGE = 1

-- A Ground Slam is worth ten fireballs: three slams take a default wall
-- down, and a slam that lands beside cover is a real event rather than a
-- scratch. Applies to every wall whose nearest point is inside the radius.
BreakableWallConstants.SLAM_WALL_DAMAGE = 10

-- What a player's or the duel bot's shot does to a wall with `SpellDamage`,
-- by skill name: one point per 5 mana, the price of a tier 1 spell. Only
-- shots that stop on the wall count, so an instant spell has no entry (it is
-- refused for free when a wall is in the way). A skill not listed does
-- nothing to a wall; `wall_spell_damage_rules` checks the roster's shots.
-- Frost Nip is listed ahead of becoming a shot in duels
-- (wiki/design/pvp-spells.md stage 4).
BreakableWallConstants.SPELL_WALL_DAMAGE = {
	["Firebolt"]  = 1,
	["Fireball"]  = 2,
	["Frost Nip"] = 2,
	-- The duel version, running into cover or another such wall.
	["Stone Wall"] = 2,
} :: { [string]: number }

-- The most one shot takes off a `SpellDamage` wall. At or below this much
-- health the next hit can be the last, which is when the client warns.
local strongestShot = 0
for _, damage in BreakableWallConstants.SPELL_WALL_DAMAGE do
	strongestShot = math.max(strongestShot, damage)
end
BreakableWallConstants.STRONGEST_SPELL_WALL_DAMAGE = strongestShot

-- Brain's FireballVolley is 20 shots (BossConfig, `count = 20`), and a full
-- burn of its EyeLaser is as many hit passes, each wearing a wall by one. A wall
-- that cannot outlast one volley is no cover at all, so the default is a
-- volley and a half: it survives one full volley even if every shot lands
-- on it, and the second volley finishes it. The `breakable_wall_*` suite
-- asserts this against the live BossConfig so a retune of the volley
-- cannot silently turn cover into paper.
BreakableWallConstants.DEFAULT_MAX_HEALTH_IN_VOLLEYS = 1.5
BreakableWallConstants.VOLLEY_SHOTS = 20 -- mirrors BossConfig Brain FireballVolley.count and EyeLaser ticks; checked by the suite
BreakableWallConstants.DEFAULT_MAX_HEALTH =
	BreakableWallConstants.VOLLEY_SHOTS * BreakableWallConstants.DEFAULT_MAX_HEALTH_IN_VOLLEYS
		* BreakableWallConstants.FIREBALL_WALL_DAMAGE

----------------------------------------------------------------------
-- State thresholds
----------------------------------------------------------------------
-- Fractions of max health at or below which a wall is in the named stage.
-- Thirds, so a default 30-health wall is cracked after 10 hits and critical
-- after 20, with the last 10 to go.
BreakableWallConstants.CRACKED_AT_FRACTION  = 2 / 3
BreakableWallConstants.CRITICAL_AT_FRACTION = 1 / 3

----------------------------------------------------------------------
-- Regeneration
----------------------------------------------------------------------
-- A wall due to re-seal waits while any character overlaps it, or a living
-- player is inside a hold zone paired with it, and asks again on this interval. Short enough that a player stepping clear sees
-- the wall close almost at once; long enough that the overlap query is not
-- a per-frame cost.
BreakableWallConstants.REGEN_RETRY_SEC = 0.5

----------------------------------------------------------------------
-- Client look (greybox)
----------------------------------------------------------------------
-- A wall reddens as it is worn down: this far toward DAMAGE_TINT_COLOR at the
-- last point of health. The curve is below 1 so the first hit already shows.
-- The authored colour is whatever the level designer gave the part; the
-- client remembers it and restores it.
BreakableWallConstants.DAMAGE_TINT_COLOR = Color3.fromRGB(214, 30, 18)
BreakableWallConstants.DAMAGE_TINT_MAX = 0.85
BreakableWallConstants.DAMAGE_TINT_CURVE = 0.7

-- A broken wall is not drawn at all (until its regen ghost, below).
BreakableWallConstants.BROKEN_TRANSPARENCY = 1

-- Level art on a wall: BaseParts parented directly under the tagged part.
-- The client draws them with the wall. `Deco_<n>` takes the damage tint and
-- every fade; `Seam_<n>` (a glow strip) fades but keeps its colour. Lua
-- patterns, matched against the child's Name. The level-art kit follows the
-- same convention (tools/levelart/README.md).
BreakableWallConstants.Art = {
	DECO_PATTERN = "^Deco_%d+$",
	SEAM_PATTERN = "^Seam_%d+$",
}

-- How the regen is told. After a wall breaks the client waits out
-- RegenSec minus this lead, then shows a faint ghost of the wall pulsing
-- until it re-seals. Estimated from the client's own clock: the server
-- publishes no regen timestamp (that would widen the design contract).
BreakableWallConstants.REGEN_TELEGRAPH_LEAD_SEC = 2
BreakableWallConstants.GHOST_TRANSPARENCY = 0.82
BreakableWallConstants.GHOST_PULSE_SEC = 0.5
BreakableWallConstants.GHOST_PULSE_DEPTH = 0.12 -- transparency swing either side of GHOST_TRANSPARENCY
BreakableWallConstants.RESEAL_FADE_SEC = 0.35

-- What every hit does, whatever stage it leaves the wall in: the whole wall
-- flashes and shakes, and chunks fly off the side the viewer is on.
BreakableWallConstants.Hit = {
	FLASH_COLOR = Color3.fromRGB(255, 244, 220),
	FLASH_FRACTION = 0.6, -- how far toward FLASH_COLOR at the moment of the hit
	FLASH_SEC = 0.18,
	SHAKE_SEC = 0.45,
	SHAKE_HZ = 9,
	SLIDE_STUDS = 0.16, -- sideways, at the base
	ROCK_STUDS = 0.45, -- and this much more at the top, whatever the height
	WORN_SHAKE_BONUS = 0.6, -- a nearly broken wall shakes this much harder
	-- Volley shots and laser ticks land faster than this; the shake restarts
	-- on each, the chunks and sound do not.
	EFFECT_GAP_SEC = 0.15,
	EFFECT_PROUD_STUDS = 0.5, -- how far off the face the chunks start
}

-- While it shakes, a wall that shows its own body is drawn by a copy: the
-- part itself collides, so moving it would shove whoever is sheltering. Just
-- under 1 because sight tests treat a fully clear part as no cover.
BreakableWallConstants.BODY_COPY_NAME = "ShakeBody"
BreakableWallConstants.BODY_HIDDEN_TRANSPARENCY = 0.98

-- A failing wall: critical, or one strong shot from breaking. It throbs
-- between its damage tint and full red. While the viewer is this close to it,
-- it also shudders and sheds chips on this beat.
BreakableWallConstants.Failing = {
	THROB_SEC = 0.9,
	THROB_MAX = 0.95, -- tint fraction at the top of the throb
	RANGE_STUDS = 12,
	BEAT_SEC = 1.4,
	SHAKE_FRACTION = 0.4, -- of a hit's shake
}

-- What keeps coming off a worn wall. `from` is the damage (0..1) at which it
-- starts; the rate climbs from there to `maxRate` at the last point of health.
BreakableWallConstants.Smoulder = {
	{
		name = "WallSmoke",
		template = "FireSmoke",
		from = 0.3,
		maxRate = 9,
		size = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 1.5),
			NumberSequenceKeypoint.new(1, 4),
		}),
		color = ColorSequence.new(Color3.fromRGB(96, 88, 84), Color3.fromRGB(58, 54, 54)),
	},
	{
		name = "WallSparks",
		template = "FireEmber",
		from = 0.45,
		maxRate = 22,
		size = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 0.45),
			NumberSequenceKeypoint.new(1, 0),
		}),
		color = ColorSequence.new(Color3.fromRGB(255, 196, 70), Color3.fromRGB(230, 50, 12)),
	},
}

-- VfxConfig.EFFECTS keys the client plays on the wall.
BreakableWallConstants.Vfx = {
	Hit    = "wall_hit", -- chips and dust off the viewer's side, every hit
	Failing = "wall_failing", -- the same, louder: the next hit can break it
	Creak  = "wall_creak", -- a failing wall, while the viewer is beside it
	Crack  = "wall_crack", -- one fracture opening (sound only; reused from the Stone Wall)
	Break  = "wall_break", -- the wall giving way
	Reseal = "wall_rise_dust", -- dust as the wall closes (reused from the Stone Wall)
}

return BreakableWallConstants
