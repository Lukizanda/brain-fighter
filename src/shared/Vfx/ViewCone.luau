--!strict

----------------------------------------------------------------------
-- ViewCone
----------------------------------------------------------------------
-- "Could the camera see something at this point?", cheap enough to ask for
-- a hundred things every frame: vector arithmetic only, where
-- Camera:WorldToViewportPoint is an engine call per point.
--
-- The cone goes round the corners of the screen, so it says yes a little
-- too often and never no to something in view. Walls are not considered.
----------------------------------------------------------------------

local HALF = 0.5

local ViewCone = {}

export type Cone = {
	apex: Vector3,
	look: Vector3,
	cosineSquared: number,
}

-- `radiusStuds` is how far from its point a thing may reach. The cone's tip
-- is moved back until everything that close to the view is inside it.
function ViewCone.from(
	cameraCFrame: CFrame,
	verticalFovDegrees: number,
	viewportSize: Vector2,
	radiusStuds: number
): Cone
	local aspect = viewportSize.X / math.max(viewportSize.Y, 1)
	local tangent = math.tan(math.rad(verticalFovDegrees) * HALF) * math.sqrt(1 + aspect * aspect)
	local cosineSquared = 1 / (1 + tangent * tangent)
	local sine = math.sqrt(1 - cosineSquared)
	local look = cameraCFrame.LookVector
	return {
		apex = cameraCFrame.Position - look * (radiusStuds / sine),
		look = look,
		cosineSquared = cosineSquared,
	}
end

function ViewCone.ofCamera(camera: Camera, radiusStuds: number): Cone
	return ViewCone.from(camera.CFrame, camera.FieldOfView, camera.ViewportSize, radiusStuds)
end

function ViewCone.contains(cone: Cone, point: Vector3): boolean
	local offset = point - cone.apex
	local depth = offset:Dot(cone.look)
	return depth > 0 and depth * depth >= cone.cosineSquared * offset:Dot(offset)
end

return ViewCone
