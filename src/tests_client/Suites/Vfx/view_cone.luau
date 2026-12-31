--!strict

----------------------------------------------------------------------
-- view_cone — nothing on screen is ever left out
----------------------------------------------------------------------
-- LetterBlockAnimator stops moving what ViewCone says is out of view, so a
-- wrong "no" is a letter that hangs still in plain sight. The points come
-- from the live camera's own rays, corners included.
----------------------------------------------------------------------

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local ViewCone = require(ReplicatedStorage.Shared.Vfx.ViewCone)

local RADIUS = 8
local DEPTHS = { 1, 40, 300 }
local SHARES = { 0, 0.5, 1 }
local FAR_BEHIND = 60

return {
	name = "view_cone",

	run = function(_ctx: any)
		local camera = workspace.CurrentCamera
		local cone = ViewCone.ofCamera(camera, RADIUS)
		local size = camera.ViewportSize
		for _, x in SHARES do
			for _, y in SHARES do
				local ray = camera:ViewportPointToRay(size.X * x, size.Y * y)
				for _, depth in DEPTHS do
					local point = ray.Origin + ray.Direction * depth
					local where = string.format("at %.1f, %.1f, %d studs", x, y, depth)
					assert(ViewCone.contains(cone, point), "missed a point on screen " .. where)
					-- Just off the edge, but near enough to reach into view.
					local outward = (point - camera.CFrame.Position):Cross(camera.CFrame.LookVector)
					local side = outward:Cross(camera.CFrame.LookVector)
					if side.Magnitude > 0.01 then
						local reach = side.Unit * RADIUS
						assert(ViewCone.contains(cone, point + reach), "missed a block reaching in from one side " .. where)
						assert(ViewCone.contains(cone, point - reach), "missed a block reaching in from the other side " .. where)
					end
				end
			end
		end
		local behind = camera.CFrame.Position - camera.CFrame.LookVector * FAR_BEHIND
		assert(not ViewCone.contains(cone, behind), "a point behind the camera counted as in view")
	end,
}
