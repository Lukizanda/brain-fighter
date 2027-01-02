--!strict

----------------------------------------------------------------------
-- BotDuelConstants
----------------------------------------------------------------------
-- Tunables of the duel bot (wiki/design/bot-duel.md): body, brain, senses
-- and movement. Numbers of play that belong to a player of its skill are the
-- persona's (PlaytestPersonas), not here.
----------------------------------------------------------------------

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local HealthConstants = require(ReplicatedStorage.Shared.Health.HealthConstants)

local BotDuelConstants = {}

----------------------------------------------------------------------
-- Body
----------------------------------------------------------------------
BotDuelConstants.MAX_HEALTH = HealthConstants.DEFAULT_MAX_HEALTH
BotDuelConstants.WALK_SPEED = 16
-- Invulnerability a replacement rig arrives with.
BotDuelConstants.RESPAWN_PROTECTION_SEC = 3
-- Protection while it waits for the round. Lifted when the round starts, so
-- this only has to outlast the wait.
BotDuelConstants.WAITING_PROTECTION_SEC = 1e6
-- Gap between the pad's top face and the rig's feet on spawn.
BotDuelConstants.SPAWN_CLEARANCE_STUDS = 0.5

-- Roblox's default R15 clips, the ones the Patroller uses.
BotDuelConstants.IDLE_ANIMATION_ID = "rbxassetid://507766666"
BotDuelConstants.WALK_ANIMATION_ID = "rbxassetid://507777826"
-- Horizontal speed above which the walk clip replaces the idle one.
BotDuelConstants.WALK_ANIMATION_MIN_SPEED = 0.5
BotDuelConstants.ANIMATION_FADE_SEC = 0.2

----------------------------------------------------------------------
-- Look (placeholder robot: steel body, glowing visor and antenna)
----------------------------------------------------------------------
BotDuelConstants.BODY_COLOR = Color3.fromRGB(150, 160, 175)
BotDuelConstants.LIMB_COLOR = Color3.fromRGB(95, 105, 125)
BotDuelConstants.GLOW_COLOR = Color3.fromRGB(60, 230, 255)
-- What the glowing parts turn to when the bot is destroyed.
BotDuelConstants.POWERED_DOWN_COLOR = Color3.fromRGB(35, 35, 40)
-- Visor size as a fraction of the head's width and height, and its depth.
BotDuelConstants.VISOR_WIDTH_SCALE = 0.85
BotDuelConstants.VISOR_HEIGHT_SCALE = 0.25
BotDuelConstants.VISOR_DEPTH_STUDS = 0.2
BotDuelConstants.ANTENNA_STEM_SIZE = Vector3.new(0.12, 0.6, 0.12)
BotDuelConstants.ANTENNA_BULB_DIAMETER_STUDS = 0.35

----------------------------------------------------------------------
-- Cleanup
----------------------------------------------------------------------
-- How often the service checks for a duel that ended without an event
-- (session disabled or destroyed, roster emptied) or a rig that vanished.
BotDuelConstants.WATCHDOG_INTERVAL_SEC = 1
-- A failing rig build is retried every watchdog tick; this spaces its log.
BotDuelConstants.BUILD_WARN_INTERVAL_SEC = 30

----------------------------------------------------------------------
-- Handicap and persona
----------------------------------------------------------------------
-- The declared handicap: what every hit on the bot is multiplied by.
-- A starting value for the duel damage numbers, to be measured
-- (wiki/design/pvp-spells.md). Below 2 no single spell destroys a full-health
-- bot: Inferno does 75.
BotDuelConstants.DAMAGE_TAKEN_MULTIPLIER = 1.5
-- Longer than any duel: the window carrying the handicap never expires.
BotDuelConstants.HANDICAP_WINDOW_SEC = 1e9
-- The one bot's PlaytestPersonas row, and the Studio-only workspace
-- attribute that swaps it for a balance run.
BotDuelConstants.PERSONA_NAME = "Average"
BotDuelConstants.PERSONA_ATTRIBUTE = "BotDuelPersona"

----------------------------------------------------------------------
-- Brain
----------------------------------------------------------------------
BotDuelConstants.BRAIN_TICK_SEC = 0.1
-- Share of the persona's search time the bot thinks for: 6.1 s a word for
-- Average. At the full 13.5 s it thought for 80% of a round and landed two
-- or three hits (measured 2026-12-24). It stands still meanwhile, which is
-- the human's opening, so keep it readable (bot_thinks_before_it_pops).
BotDuelConstants.SEARCH_TIME_SCALE = 0.45
-- Word lengths tried per search (BotVocabulary.plan). Each try samples the
-- persona's `candidates`; cover leaves the bot about ten letters, few enough
-- that three tries often missed every word they could spell.
BotDuelConstants.PLAN_LENGTH_TRIES = 12
-- Wait before searching again when nothing in sight spells a word.
BotDuelConstants.REPLAN_SEC = 1
-- Searches in a row that find nothing before it pops a letter only to have
-- it replaced. Letters nobody pops never change.
BotDuelConstants.CLEAR_AFTER_MISSES = 3
-- Ticks a wanted block may stay out of sight before the word is dropped.
BotDuelConstants.MAX_BLIND_TRIES = 20
BotDuelConstants.MEMORIZE_SEC = 0.6
-- Cast when the persona would rather save up: Frost Nip as soon as it is
-- paid for. FROST_NIP_INTERVAL_SEC spaces them. Average casts it at the same
-- price on its own since Frost Nip became tier 2 (2026-12-26), so this only
-- matters to personas that save blue for Blizzard.
BotDuelConstants.SPARE_SHOT = { color = "blue", tier = 2 }
-- Its Charging Wall, cast when the persona has nothing better: the green it
-- needs first (the price, and a Mend kept back) and the gap between two.
BotDuelConstants.WALL_SHOT = { color = "green", tier = 2 }
BotDuelConstants.WALL_MIN_GREEN = 15
BotDuelConstants.WALL_INTERVAL_SEC = 15
-- Its Blizzard, cast only when the persona has nothing and the human is out of
-- sight: a storm needs no line and drives them out.
BotDuelConstants.STORM_SHOT = { color = "blue", tier = 3 }
-- Its answer to the human's Pootunia: one Firebolt, which hurts it but leaves
-- it standing (one Fireball destroyed it, until Flame Cloak replaced that). Each
-- plant is noticed or not by the persona's `reactChance`, once, and it does
-- not bother with one that has less than this left.
BotDuelConstants.PLANT_SHOT = { color = "red", tier = 1 }
BotDuelConstants.PLANT_SHOT_MIN_LEFT_SEC = 4
-- At or below this health it keeps its green for a Pootunia instead of a
-- Charging Wall.
BotDuelConstants.SAVE_GREEN_AT_HP = 60
-- It keeps its own walks this far outside a stink cloud's edge.
BotDuelConstants.CLOUD_CLEARANCE_STUDS = 1
-- Ways out of a storm it weighs, evenly round it.
BotDuelConstants.STORM_EXIT_HEADINGS = 8
-- How far past the edge of a charging wall's lane, or of a storm, it steps.
BotDuelConstants.EVADE_MARGIN_STUDS = 1.5
-- How long a step out of a lane or a storm outranks standing still.
BotDuelConstants.EVADE_SEC = 1.5
-- How long it holds affordable mana for a shot it may not take yet.
BotDuelConstants.DECIDE_WAIT_SEC = 5
BotDuelConstants.CAST_GAP_SEC = 1
-- The windup shown for a spell with no hold of its own (tier 1).
BotDuelConstants.TAP_WINDUP_SEC = 0.8
-- How long a held charge stays up once full, so its spell's name is read:
-- the shroud takes the next spell's name only on reaching that tier.
BotDuelConstants.FULL_CHARGE_SHOW_SEC = 0.5

----------------------------------------------------------------------
-- Shield (BotShield): its answer to the human's Inferno
----------------------------------------------------------------------
BotDuelConstants.SHIELD_SPELL = { color = "blue", tier = 1 }
BotDuelConstants.SHIELD_AGAINST = { color = "red", tier = 3 }
-- Two taps absorb 50 of the 75 an Inferno does to the handicapped bot. Their
-- price is also the blue its Frost Nips leave banked.
BotDuelConstants.SHIELD_TAPS = 2
-- A red charge this old is more than a Flame Cloak, which is held for 1 s.
BotDuelConstants.SHIELD_NOTICE_SEC = 1.5
-- How long before an Inferno could land it taps, at the earliest. Covers a
-- release that reaches the server early.
BotDuelConstants.SHIELD_LEAD_SEC = 0.3
-- After an Inferno could first land, how long it allows the human's shroud to
-- show that tier before it takes the charge for a smaller spell.
BotDuelConstants.SHIELD_TIER_GRACE_SEC = 0.3
-- Taps this close to running out are replaced.
BotDuelConstants.SHIELD_RENEW_LEAD_SEC = 0.2

----------------------------------------------------------------------
-- Fairness
----------------------------------------------------------------------
BotDuelConstants.RESPAWN_MERCY_SEC = 3
-- Least time between any two of its slowing or freezing spells.
BotDuelConstants.FREEZE_INTERVAL_SEC = 12
-- Least time between two Frost Nips.
BotDuelConstants.FROST_NIP_INTERVAL_SEC = 20
-- The pair it never chains.
BotDuelConstants.COMBO_OPENER = "Blizzard"
BotDuelConstants.COMBO_FINISHER = "Inferno"
BotDuelConstants.COMBO_LOCK_SEC = 12

----------------------------------------------------------------------
-- Aim
----------------------------------------------------------------------
-- A projectile is loosed at a point up to this far, horizontally, from the
-- human. Instant spells are not offset.
BotDuelConstants.AIM_ERROR_STUDS = 3

----------------------------------------------------------------------
-- Senses (offsets are from the arena Model's pivot; +X is the bot's side)
----------------------------------------------------------------------
-- These and the ground and waypoints below describe the template that
-- tools/levelart/botduel/arena.luau builds: change them together.
-- The human's two home letter zones, which the bot never takes from.
BotDuelConstants.HUMAN_HOME_ZONES = { Vector3.new(-82, 0, 40), Vector3.new(-82, 0, -40) }
BotDuelConstants.HUMAN_HOME_HALF_SIZE = Vector3.new(8, 0, 13)

----------------------------------------------------------------------
-- Movement
----------------------------------------------------------------------
BotDuelConstants.GOAL_INTERVAL_SEC = 0.25
-- Humanoid:MoveTo gives up after 8 s.
BotDuelConstants.MOVE_REISSUE_SEC = 6
BotDuelConstants.GOAL_CHANGE_STUDS = 1
BotDuelConstants.GOAL_REACHED_STUDS = 3
-- How far ahead each goal is set.
BotDuelConstants.GOAL_STEP_STUDS = 8
BotDuelConstants.BAND_MIN_STUDS = 35
BotDuelConstants.BAND_MAX_STUDS = 60
-- Share of the strafe kept while closing or opening the distance.
BotDuelConstants.BAND_STRAFE_SHARE = 0.5
BotDuelConstants.STRAFE_FLIP_MIN_SEC = 1
BotDuelConstants.STRAFE_FLIP_MAX_SEC = 3
BotDuelConstants.GOAL_MIN_X = -30
BotDuelConstants.GOAL_MAX_X = 94
BotDuelConstants.GOAL_MAX_Z = 64
BotDuelConstants.BODY_RADIUS_STUDS = 2.5
BotDuelConstants.STUCK_WINDOW_SEC = 1
BotDuelConstants.STUCK_PROGRESS_STUDS = 2
-- A waypoint closer than this is underfoot, not a way round.
BotDuelConstants.WAYPOINT_MIN_STUDS = 8
-- A detour to a waypoint is given up after this long.
BotDuelConstants.DETOUR_MAX_SEC = 3
-- The longest walk between two waypoints of a route; every one has another
-- this near. Keeps a route from testing every pair across the room.
BotDuelConstants.WAYPOINT_LINK_STUDS = 48
-- The bot's quarter of the room, mirrored to the other three. It goes no
-- deeper into the human's side than HUNT_MIN_X.
BotDuelConstants.HUNT_MIN_X = -62
BotDuelConstants.WAYPOINTS = (function()
	local quarter = {
		Vector3.new(0, 0, 0), Vector3.new(0, 0, 20), Vector3.new(0, 0, 42), Vector3.new(0, 0, 61),
		Vector3.new(30, 0, 0), Vector3.new(30, 0, 24), Vector3.new(30, 0, 44), Vector3.new(30, 0, 61),
		Vector3.new(58, 0, 0), Vector3.new(54, 0, 32), Vector3.new(62, 0, 18), Vector3.new(60, 0, 61),
		Vector3.new(66, 0, 34), Vector3.new(84, 0, 20), Vector3.new(86, 0, 0), Vector3.new(84, 0, 44),
	}
	local points: { Vector3 } = {}
	for _, at in quarter do
		for _, x in if at.X == 0 then { 0 } else { at.X, -at.X } do
			for _, z in if at.Z == 0 then { 0 } else { at.Z, -at.Z } do
				if x >= BotDuelConstants.HUNT_MIN_X then
					table.insert(points, Vector3.new(x, 0, z))
				end
			end
		end
	end
	return points
end)()

----------------------------------------------------------------------
-- Hunting: a paid-for shot and no line to the human
----------------------------------------------------------------------
BotDuelConstants.HUNT_MAX_SEC = 10
-- How often it takes a new fix on a human it cannot see. Never live.
BotDuelConstants.HUNT_RESCOUT_SEC = 3
-- After a shot it had to go looking for, how long before it goes again.
BotDuelConstants.HUNT_COOLDOWN_SEC = 12
-- A respawned human is left alone at least this long.
BotDuelConstants.HUNT_AFTER_RESPAWN_SEC = 8
-- A vantage is within this of the fix (inside Fireball's flight).
BotDuelConstants.HUNT_MAX_RANGE_STUDS = 100
-- Added to a spot with no sight, so any spot with sight beats it.
BotDuelConstants.HUNT_NO_SIGHT_PENALTY = 10000

----------------------------------------------------------------------
-- Analytics
----------------------------------------------------------------------
-- How a duel was entered; the hub portal is the only way in today.
BotDuelConstants.ANALYTICS_SOURCE = "portal"

return BotDuelConstants
