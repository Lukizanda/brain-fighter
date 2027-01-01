--!strict

----------------------------------------------------------------------
-- orb_rim_fits_ball — the ink rim is even all round the ball
----------------------------------------------------------------------
-- Seen from the camera, every point of the disc's edge must be the same
-- angle from the ball's centre, wherever the ball is. Otherwise the rim is
-- thick on one side and the ball sticks out of the other.
--
-- NOT covered: what the screen draws. The first rim, a BillboardGui, had
-- correct math and still slid off the ball; look at orbs near the sides.
----------------------------------------------------------------------

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local LetterBlocks = require(ReplicatedStorage.Shared.LetterBlocks)
local OrbBody = require(ReplicatedStorage.Shared.LetterBlocks.OrbBody)
local OrbConstants = require(ReplicatedStorage.Shared.LetterBlocks.OrbConstants)

local EDGE_POINTS = 12
local TOLERANCE_RADIANS = 0.0001
local SPAWN_AT = CFrame.new(500, 1200, 500)
local EYES = {
	Vector3.new(0, 0, 20),
	Vector3.new(14, 0, 20),
	Vector3.new(-9, 12, 25),
	Vector3.new(30, -40, 120),
	Vector3.new(3, 1, 6),
}

return {
	name = "orb_rim_fits_ball",

	run = function(ctx: any)
		local block = LetterBlocks.spawn("A", "red", SPAWN_AT, workspace)
		local body = block:FindFirstChild(OrbConstants.BODY_NAME) :: BasePart
		local rim = block:FindFirstChild(OrbConstants.RIM_NAME) :: BasePart?
		ctx.hasRim = rim ~= nil
		if rim then
			ctx.sticksOut = rim.Size.Y > body.Size.Y
			ctx.tappable = rim.CanQuery
			local radius = rim.Size.Y / 2
			ctx.worst = 0
			for _, offset in EYES do
				local eye = body.Position + offset
				local disc = OrbBody.rimCFrame(body.Position, eye)
				local sight = body.Position - eye
				local expected = math.atan(radius / sight.Magnitude)
				for i = 1, EDGE_POINTS do
					local angle = i / EDGE_POINTS * math.pi * 2
					local edge = disc * Vector3.new(0, math.cos(angle) * radius, math.sin(angle) * radius)
					ctx.worst = math.max(ctx.worst, math.abs((edge - eye):Angle(sight) - expected))
				end
			end
		end
		block:Destroy()
	end,

	verify = function(ctx: any): (boolean, string?)
		if not ctx.hasRim then
			return false, "an orb has no rim"
		end
		if not ctx.sticksOut then
			return false, "the rim is hidden inside the ball"
		end
		if ctx.tappable then
			return false, "the rim takes taps meant for the hitbox"
		end
		if ctx.worst > TOLERANCE_RADIANS then
			return false, "the rim is uneven by " .. ctx.worst .. " radians"
		end
		return true, nil
	end,
}
