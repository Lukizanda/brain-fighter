--!strict

----------------------------------------------------------------------
-- ShoveConstants
----------------------------------------------------------------------
-- How a `shove` moves a body (Skills/Shove). Who is reached and how far they
-- are pushed are the spell's numbers, in SpellRegistry.
----------------------------------------------------------------------

local ShoveConstants = {}

ShoveConstants.REMOTE_NAME = "ShoveCharacter"

-- 20 studs in a quarter of a second: quick enough to read as a blow, and about
-- a third of a stud per physics step, so a wall is never stepped over.
ShoveConstants.SPEED_STUDS_PER_SEC = 80
-- This close to the end is there.
ShoveConstants.ARRIVED_STUDS = 0.5
-- A push ends on distance covered. This is the latest it ends, as a share of
-- the time the distance takes, for a body that something else is holding.
ShoveConstants.TIME_SLACK = 1.5
-- The most a client will believe it has been pushed.
ShoveConstants.MAX_STUDS = 30

-- How far a push stops short of anything solid, from the root's centre.
ShoveConstants.WALL_GAP_STUDS = 1.5
-- Half the body's width: the two outer rays along the path.
ShoveConstants.BODY_HALF_WIDTH_STUDS = 1
-- The low rays' height under the root, for cover the root passes over.
ShoveConstants.LOW_RAY_DROP_STUDS = 1.5
-- Spacing of the floor checks along the path, and how far under the feet a
-- floor still counts. A push stops at the last spot that has one.
ShoveConstants.FLOOR_STEP_STUDS = 2
ShoveConstants.FLOOR_DROP_STUDS = 10

-- DashController's drive. A push ends a dash: two unlimited drives on one root
-- have no predictable sum.
ShoveConstants.DASH_DRIVE_NAME = "DashVelocity"
ShoveConstants.DRIVE_NAME = "ShoveVelocity"

return ShoveConstants
