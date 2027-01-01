--!strict

----------------------------------------------------------------------
-- orb_rim_fits_ball — the ink rim is drawn where the ball's edge is
----------------------------------------------------------------------
-- A ball away from the middle of the screen looks like an ellipse. Lines
-- from the eye that just touch the ball are traced here and must land on the
-- outline OrbBody.rimShape gives.
--
-- NOT covered: the disc on the screen; that is a look in a playtest.
----------------------------------------------------------------------

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local OrbBody = require(ReplicatedStorage.Shared.LetterBlocks.OrbBody)

local RADIUS = 2
local TRACED_LINES = 12
local TOLERANCE = 0.001
-- Camera space: ahead is -Z.
local POSITIONS = {
	Vector3.new(0, 0, -20),
	Vector3.new(14, 0, -20),
	Vector3.new(-9, 12, -25),
	Vector3.new(30, -10, -120),
	Vector3.new(3, 1, -6),
}
local BEHIND = Vector3.new(0, 0, 20)
local INSIDE = Vector3.new(0, 0, -1)

-- How far off the outline a point is: 0 on it.
local function offOutline(shape: OrbBody.RimShape, center: Vector3, point: Vector3): number
	local from = Vector2.new(point.X - center.X, point.Y - center.Y)
	local along = from:Dot(shape.outward) - shape.shift
	local across = from:Dot(Vector2.new(-shape.outward.Y, shape.outward.X))
	return math.abs((along / (shape.radial / 2)) ^ 2 + (across / (shape.tangential / 2)) ^ 2 - 1)
end

return {
	name = "orb_rim_fits_ball",

	run = function(ctx: any)
		ctx.worst = 0
		ctx.missing = 0
		for _, center in POSITIONS do
			local shape = OrbBody.rimShape(center, RADIUS)
			if not shape then
				ctx.missing += 1
				continue
			end
			local axis = CFrame.lookAt(Vector3.zero, center)
			local halfAngle = math.asin(RADIUS / center.Magnitude)
			for i = 1, TRACED_LINES do
				local turn = CFrame.Angles(0, 0, i / TRACED_LINES * math.pi * 2)
				local line = (axis * turn * CFrame.Angles(halfAngle, 0, 0)).LookVector
				local onPlane = line * (center.Z / line.Z)
				ctx.worst = math.max(ctx.worst, offOutline(shape, center, onPlane))
			end
		end
		ctx.behind = OrbBody.rimShape(BEHIND, RADIUS)
		ctx.inside = OrbBody.rimShape(INSIDE, RADIUS)
	end,

	verify = function(ctx: any): (boolean, string?)
		if ctx.missing > 0 then
			return false, ctx.missing .. " visible balls got no rim"
		end
		if ctx.worst > TOLERANCE then
			return false, "the rim misses the ball's edge by " .. ctx.worst
		end
		if ctx.behind or ctx.inside then
			return false, "a ball behind or around the camera got a rim"
		end
		return true, nil
	end,
}
