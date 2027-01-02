--!strict

----------------------------------------------------------------------
-- BotConstants
----------------------------------------------------------------------
-- Names and numbers of the Studio playtest bot (PlaytestBot). Numbers
-- marked "FightSim" are the same assumptions src/playtest/Sim/
-- FightSim.luau makes, so the real bot and the simulated one stand and
-- see alike. See wiki/design/ai-playtest.md.
--
-- Dev tooling: no game system requires this module.
----------------------------------------------------------------------

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Colors = require(ReplicatedStorage.Shared.Core.Colors)
local PlaytestContract = require(ReplicatedStorage.Shared.Playtest.PlaytestContract)

local BotConstants = {}

-- Workspace attributes the bot reads (its on-switch and its target arena).
BotConstants.BOT_ATTRIBUTE = PlaytestContract.BOT_ATTRIBUTE
BotConstants.ARENA_ATTRIBUTE = PlaytestContract.ARENA_ATTRIBUTE
BotConstants.DEFAULT_ARENA = PlaytestContract.DEFAULT_ARENA

-- Names under the client scripts.
BotConstants.BOSS_NAME = "Boss"
BotConstants.TAP_CONTROLLER_NAME = "BlockTapController"
BotConstants.REQUEST_POP_NAME = "RequestPop"
BotConstants.CAST_CONTROLLER_NAME = "SpellCastController"
BotConstants.REQUEST_CAST_NAME = "RequestCast"
-- How long to wait for the two bindables a script creates at start.
BotConstants.BINDABLE_WAIT_SEC = 10

-- Portal action words the server expects (Lobby.Action). The boss is fought
-- alone: a team door would wait for a second player.
BotConstants.JOIN_ACTION = "join"
BotConstants.BOSS_JOIN_ACTION = "solo"
BotConstants.isArena = PlaytestContract.isArena

-- Loop period.
BotConstants.TICK_SEC = 0.1

-- Rays start this far above the root part (FightSim EYE_HEIGHT).
BotConstants.EYE_HEIGHT = 7
-- A cast ray starts and ends this far above the root part (FightSim ROOT_HEIGHT).
BotConstants.ROOT_HEIGHT = 3
-- A ray that stops this close to a target counts as reaching it (FightSim).
BotConstants.SIGHT_TOLERANCE = 3

-- Walking. Humanoid:MoveTo gives up after 8 s, so a goal is re-issued
-- before that.
BotConstants.MOVE_REISSUE_SEC = 6
BotConstants.GOAL_CHANGE_STUDS = 2
BotConstants.GOAL_REACHED_STUDS = 3
-- A standing spot that has not been reached by now is picked again.
BotConstants.GOAL_STALE_SEC = 12
-- Island walkable radius around the boss's home spot (FightSim MAX_GOAL_RADIUS).
BotConstants.MAX_GOAL_RADIUS = 135

-- Lobby: walk this close to the portal, then send the join request, and
-- resend (the server's request cooldown is 1 s) until the arena takes us.
BotConstants.PORTAL_JOIN_RADIUS = 14
BotConstants.JOIN_RETRY_SEC = 2
-- Word play (FightSim).
BotConstants.PLAN_LENGTH_TRIES = 3
BotConstants.REPLAN_SEC = 2
-- Consecutive refused pops before a word is given up.
BotConstants.MAX_POP_FAILS = 20
-- A refused cast waits this long before the persona is asked again.
BotConstants.CAST_RETRY_SEC = 1
BotConstants.COLORS = Colors.SPELL_COLORS

-- Scramble bombs (FightSim's bomb block; wiki/design/scramble-bomb.md). The
-- notice chance and unscramble seconds per letter are the simulator's, read
-- from PlaytestPersonas. The taps go through BombTapController's Studio-only
-- `RequestBombTap` bindable (Invoke(bomb: Model, tileIndex: number) -> boolean),
-- so a bot tap passes the client's own checks; it drops a tap within 0.25 s
-- of the last. It is waited for this long without blocking the bot; if it
-- never appears bombs are skipped.
BotConstants.BOMB_TAP_CONTROLLER_NAME = "BombTapController"
BotConstants.REQUEST_BOMB_TAP_NAME = "RequestBombTap"
BotConstants.BOMB_BINDABLE_WAIT_SEC = 10
-- The two-phase puzzle (FightSim `tune.bomb.hatch`; the same numbers, copied,
-- so keep the two together). A resting puzzle is walked to and stood at this
-- share of the CENTRE reach from the centre (FightSim BOMB_STAND_SHARE).
BotConstants.PUZZLE_STAND_SHARE = 0.8
-- Hurt this soon after a seeker vanished on its own = it burst on the bot
-- (the bot cannot see a burst; this is how a persona that missed the puzzle
-- engages its seekers).
BotConstants.SEEKER_HURT_WINDOW_SEC = 1

-- The bot duel (DuelSteering). `PlaytestArena` set to the mode key instead of
-- an arena id sends the bot through the mode's portal, into whatever arena is
-- cloned for it, against the duel bot instead of a boss.
BotConstants.DUEL_MODE = "PvPBotDuel"
BotConstants.DUEL_BODY_RADIUS_STUDS = 2.5
-- The human's half, as offsets from the arena's pivot: the mirror of the duel
-- bot's waypoints, plus the refuge behind the home screen.
BotConstants.DUEL_SPOTS = {
	Vector3.new(-84, 0, -44), Vector3.new(-86, 0, 0), Vector3.new(-84, 0, 44),
	Vector3.new(-54, 0, -32), Vector3.new(-58, 0, 0), Vector3.new(-54, 0, 32),
	Vector3.new(-30, 0, -44), Vector3.new(-30, 0, -24), Vector3.new(-30, 0, 0),
	Vector3.new(-30, 0, 24), Vector3.new(-30, 0, 44),
	Vector3.new(0, 0, -42), Vector3.new(0, 0, -20), Vector3.new(0, 0, 0),
	Vector3.new(0, 0, 20), Vector3.new(0, 0, 42),
}
-- How long it stays at a spot, and how far it wanders to the next.
BotConstants.DUEL_REST_MIN_SEC = 8
BotConstants.DUEL_REST_MAX_SEC = 16
BotConstants.DUEL_ROAM_STUDS = 60
-- The side-step: its reach, how often it turns back, and how long it goes on
-- after the opponent's windup ends.
BotConstants.DUEL_DODGE_STEP_STUDS = 10
BotConstants.DUEL_DODGE_FLIP_SEC = 1.2
BotConstants.DUEL_DODGE_AFTER_SEC = 1

return BotConstants
