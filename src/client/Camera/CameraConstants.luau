--!strict

----------------------------------------------------------------------
-- CameraConstants — tuning for the camera boom (distances in studs)
----------------------------------------------------------------------

local CameraConstants = {}

-- How far a player can zoom out. The engine default is 128, which looks at
-- an arena from far outside its walls.
CameraConstants.MAX_ZOOM = 40

-- At or below this wanted distance the player chose first person: no boom.
CameraConstants.FIRST_PERSON_DISTANCE = 1

-- The camera is swept as a ball of this radius, so the near plane never
-- cuts into what it stops at.
CameraConstants.PROBE_RADIUS = 0.75

-- The boom never ends nearer to the focus than this.
CameraConstants.MIN_DISTANCE = 0.5

-- A wall may pull the camera in this far and no further. With the player's
-- back to a wall the camera stays here, behind it, and the wall goes
-- see-through: a close-up of a head shows neither letters nor boss.
CameraConstants.COMFORT_DISTANCE = 10

-- A surface whose normal points up at least this much is a floor. The
-- camera never goes through a floor, whatever the distance.
CameraConstants.FLOOR_NORMAL_Y = 0.5

-- Ground looked for under a camera that has something in front of it. Found:
-- the thing is cover inside the arena, look through it. Not found: it is the
-- arena's edge, pull in.
CameraConstants.GROUND_PROBE_DEPTH = 80

-- Looking through the arena's edge there may be no floor to stop at, so the
-- camera is kept from dropping further than this below the focus, which is
-- about 4.5 studs above the player's feet.
CameraConstants.EDGE_MAX_DROP = 4

-- Most parts one sweep looks past.
CameraConstants.MAX_PIERCED = 24

-- Exponential rates, per second.
CameraConstants.ZOOM_RATE = 18
CameraConstants.PULL_IN_RATE = 20
CameraConstants.EASE_OUT_RATE = 5

-- A focus that moves further than this in one frame was a teleport: cut to
-- the new view, don't ease.
CameraConstants.TELEPORT_DISTANCE = 20

-- Only used if Roblox moves the module we install into.
CameraConstants.FALLBACK_STEP_NAME = "BrainFighterCamera"
CameraConstants.PLAYER_MODULE_TIMEOUT_SEC = 10

return table.freeze(CameraConstants)
