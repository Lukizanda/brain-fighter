--!strict

----------------------------------------------------------------------
-- bot_sidesteps_around_clouds — a dodge does not end in another cloud
----------------------------------------------------------------------
-- A plant's second bomb falls while its first one's cloud still stands. The
-- bot used to pick its way out of the one with no thought for the other, so
-- about one dodge in a few was hurt anyway. Pure movement: no rig, empty air.
----------------------------------------------------------------------

local ServerScriptService = game:GetService("ServerScriptService")

local BotMovement = require(ServerScriptService.Server.BotDuel.BotMovement)

local ORIGIN = Vector3.new(0, 4000, 4000)
local STEP = Vector3.new(12, 0, 0)
local RADIUS = 7
local NOW = 100

-- Where the bot makes for, as an offset, or nil when it stays.
local function stepTaken(circles: { BotMovement.Circle }, offset: Vector3, other: Vector3): Vector3?
	local movement = BotMovement.new(CFrame.new(ORIGIN), Random.new(1))
	movement:avoid(circles)
	if not movement:sidestep(ORIGIN, offset, other, {}, NOW) then
		return nil
	end
	local goal = (movement :: any)._detour :: Vector3
	return goal - ORIGIN
end

return {
	name = "bot_sidesteps_around_clouds",

	verify = function(_ctx: any): (boolean, string?)
		local east = { centre = ORIGIN + STEP, radius = RADIUS }
		local west = { centre = ORIGIN - STEP, radius = RADIUS }
		local here = { centre = ORIGIN, radius = RADIUS }

		if stepTaken({}, STEP, -STEP) ~= STEP then
			return false, "with nothing about, it does not take the nearer way"
		end
		if stepTaken({ here }, STEP, -STEP) ~= STEP then
			return false, "the circle it stands in keeps it from leaving"
		end
		if stepTaken({ here, east }, STEP, -STEP) ~= -STEP then
			return false, "it walks out of one circle into another"
		end
		if stepTaken({ here, east }, STEP, STEP) ~= nil then
			return false, "offered one way out, through a cloud, it takes it instead of trying the next"
		end
		if stepTaken({ here, east, west }, STEP, -STEP) ~= STEP then
			return false, "with a cloud both ways it stays where it is"
		end
		return true, nil
	end,
}
