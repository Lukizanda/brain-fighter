--!strict

----------------------------------------------------------------------
-- FlameCloakConstants
----------------------------------------------------------------------
-- The shape of a Flame Cloak's contact (Skills/FlameCloak). How fast, how
-- high, how long and how hard are the spell's numbers, in SpellRegistry.
--
-- A body is an upright drum round its centre. The runner's own half width and
-- half height are added to the other body, so contact is one point in a drum.
----------------------------------------------------------------------

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local BossConstants = require(ReplicatedStorage.Shared.Boss.BossConstants)
local BrainBodyConstants = require(ReplicatedStorage.Shared.Boss.BrainBodyConstants)

local LEAP = BossConstants.LEAP

local FlameCloakConstants = {}

FlameCloakConstants.RUNNER_HALF_WIDTH_STUDS = 1
FlameCloakConstants.RUNNER_HALF_HEIGHT_STUDS = 2.5

-- The boss's body, which hangs above its root part.
FlameCloakConstants.BOSS_RISE = BrainBodyConstants.ROOT_OFFSET
FlameCloakConstants.BOSS_HALF_WIDTH_STUDS = LEAP.BODY_RADIUS
FlameCloakConstants.BOSS_HALF_HEIGHT_STUDS = (LEAP.BODY_TOP - LEAP.BODY_BOTTOM) / 2

-- Anyone else. Wider than a body: the server sees both a little behind where
-- their own screens do.
FlameCloakConstants.RIG_HALF_WIDTH_STUDS = 2
FlameCloakConstants.RIG_HALF_HEIGHT_STUDS = 2.5

-- This far outside a body counts as out of it. Between that and touching it,
-- the last answer stands, so a runner on the edge is not in and out.
FlameCloakConstants.EXIT_MARGIN_STUDS = 1

-- A longer step than this between two frames is a teleport, not a run.
FlameCloakConstants.MAX_STEP_STUDS = 25
-- A shorter one says nothing about which way they are running.
FlameCloakConstants.MIN_HEADING_STEP_STUDS = 0.02

-- A player is ahead of where the server sees them. Whether the end finds them
-- inside is asked of where they will be this much later, so one who was just
-- running in is put out too.
FlameCloakConstants.EJECT_LEAD_SEC = 0.1

-- How long a runner who was put out of the boss still passes through it: the
-- push takes about a quarter of a second, and a round trip to start.
FlameCloakConstants.EJECT_GRACE_SEC = 1

-- The parts of a rig the engine lets collide.
FlameCloakConstants.SOLID_PARTS = { "HumanoidRootPart", "UpperTorso", "LowerTorso", "Head", "Torso" }
FlameCloakConstants.PASS_THROUGH_NAME = "FlameCloakPassThrough"

return FlameCloakConstants
