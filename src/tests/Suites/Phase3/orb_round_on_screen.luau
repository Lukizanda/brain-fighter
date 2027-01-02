--!strict

----------------------------------------------------------------------
-- orb_round_on_screen — an orb is a circle wherever it is on screen
----------------------------------------------------------------------
-- Projects the outline of the rim and of the drawn ball through a camera
-- that looks past the orb. A sphere comes out as an oval there; the lens
-- must not. Also: the rim shares the ball's centre and sticks out of it, and
-- the letter sits over the middle of the ball, on a part: a BillboardGui
-- there jumps from pixel to pixel.
--
-- NOT covered: what the engine draws. Look at orbs near the sides of the
-- screen after a change.
----------------------------------------------------------------------

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local LetterBlocks = require(ReplicatedStorage.Shared.LetterBlocks)
local OrbBody = require(ReplicatedStorage.Shared.LetterBlocks.OrbBody)
local OrbConstants = require(ReplicatedStorage.Shared.LetterBlocks.OrbConstants)

local OUTLINE_POINTS = 24
-- Widest over narrowest. The lens has some depth, so not exactly 1.
local MAX_STRETCH = 1.06
local MAX_CENTER_GAP_STUDS = 0.001
local MAX_LETTER_OFF_RADIANS = 0.001
local SPAWN_AT = CFrame.new(500, 1200, 500)
-- Where the orb is in the camera's own space: centre, side edge, corner,
-- top, and close by. The edge of a 16:9 view is at X = 1.24 x depth.
local SEEN_AT = {
	Vector3.new(0, 0, -20),
	Vector3.new(24, 0, -20),
	Vector3.new(-48, 27, -40),
	Vector3.new(0, 27, -40),
	Vector3.new(6, -3, -6),
}
-- A roll and a pitch, so nothing passes by being aligned with the world.
local CAMERA_TURN = CFrame.Angles(-0.4, 1.1, 0.2)

-- Ratio of the widest to the narrowest the ellipsoid (`radii` along the axes
-- of `cframe`) looks across the screen of `camera`.
local function stretchOf(cframe: CFrame, radii: Vector3, camera: CFrame): number
	local center = camera:PointToObjectSpace(cframe.Position)
	local toCamera = camera:ToObjectSpace(cframe)
	local axes = {
		toCamera.XVector * radii.X, toCamera.YVector * radii.Y, toCamera.ZVector * radii.Z,
	}
	-- How far the ellipsoid reaches along a direction.
	local function reach(direction: Vector3): number
		local sum = 0
		for _, axis in axes do
			sum += axis:Dot(direction) ^ 2
		end
		return math.sqrt(sum)
	end
	-- The screen line {p : p.n = s} is the plane x.n + s z = 0 through the eye.
	-- It touches the ellipsoid where |center.(n,s)| = reach((n,s)); solved for
	-- s by bisection on both sides of the centre.
	local function edge(normal: Vector3, side: number): number
		local inside = -center:Dot(normal) / center.Z
		local outside = inside + side
		for _ = 1, 50 do
			local middle = (inside + outside) / 2
			local plane = normal + Vector3.new(0, 0, middle)
			if math.abs(center:Dot(plane)) < reach(plane) then
				inside = middle
			else
				outside = middle
			end
		end
		return inside
	end
	local widest, narrowest = 0, math.huge
	for i = 1, OUTLINE_POINTS do
		local angle = i / OUTLINE_POINTS * math.pi
		local normal = Vector3.new(math.cos(angle), math.sin(angle), 0)
		local width = edge(normal, 1) - edge(normal, -1)
		widest = math.max(widest, width)
		narrowest = math.min(narrowest, width)
	end
	return widest / narrowest
end

return {
	name = "orb_round_on_screen",

	run = function(ctx: any)
		local block = LetterBlocks.spawn("A", "red", SPAWN_AT, workspace)
		local plate, body = OrbBody.find(block)
		local rim = block:FindFirstChild(OrbConstants.RIM_NAME) :: BasePart?
		local lens = body and body:FindFirstChildOfClass("SpecialMesh")
		ctx.complete = plate ~= nil and rim ~= nil and lens ~= nil
		if plate and body and rim and lens then
			ctx.sticksOut = rim.Size.Y > body.Size.Y
			ctx.tappable = rim.CanQuery
			ctx.worstBall, ctx.worstRim, ctx.gap, ctx.sphere = 1, 1, 0, 1
			ctx.letterOff = 0
			ctx.billboard = block:FindFirstChildWhichIsA("BillboardGui", true) ~= nil
			local camera = Instance.new("Camera")
			for _, seenAt in SEEN_AT do
				camera.CFrame = CAMERA_TURN + (body.Position - CAMERA_TURN:VectorToWorldSpace(seenAt))
				OrbBody.faceCamera(plate, body, camera)
				local ballRadii = body.Size * lens.Scale / 2
				ctx.worstBall = math.max(ctx.worstBall, stretchOf(body.CFrame, ballRadii, camera.CFrame))
				ctx.worstRim = math.max(ctx.worstRim, stretchOf(rim.CFrame, rim.Size / 2, camera.CFrame))
				ctx.sphere = math.max(ctx.sphere, stretchOf(body.CFrame, body.Size / 2, camera.CFrame))
				ctx.gap = math.max(ctx.gap, (rim.Position - body.Position).Magnitude)
				local eye = camera.CFrame.Position
				ctx.letterOff = math.max(ctx.letterOff, (plate.Position - eye):Angle(body.Position - eye))
			end
			camera:Destroy()
		end
		block:Destroy()
	end,

	verify = function(ctx: any): (boolean, string?)
		if not ctx.complete then
			return false, "an orb has no letter plate, rim or lens"
		end
		if not ctx.sticksOut then
			return false, "the rim is hidden inside the ball"
		end
		if ctx.tappable then
			return false, "the rim takes taps meant for the hitbox"
		end
		if ctx.gap > MAX_CENTER_GAP_STUDS then
			return false, "the rim is off the ball's centre by " .. ctx.gap .. " studs"
		end
		if ctx.billboard then
			return false, "something on the orb is a BillboardGui, which jitters"
		end
		if ctx.letterOff > MAX_LETTER_OFF_RADIANS then
			return false, "the letter is off the ball's middle by " .. ctx.letterOff .. " radians"
		end
		if ctx.sphere < MAX_STRETCH then
			return false, "the check itself is blind: a full sphere measured " .. ctx.sphere
		end
		if ctx.worstBall > MAX_STRETCH then
			return false, "the ball is stretched " .. ctx.worstBall .. " times"
		end
		if ctx.worstRim > MAX_STRETCH then
			return false, "the rim is stretched " .. ctx.worstRim .. " times"
		end
		return true, nil
	end,
}
