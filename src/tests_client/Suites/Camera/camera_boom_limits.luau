--!strict

----------------------------------------------------------------------
-- camera_boom_limits — how far the camera may sit behind the player
----------------------------------------------------------------------
-- Every part here is an invisible collider, because that is what our levels
-- are made of and what the stock Roblox camera looks straight through.
----------------------------------------------------------------------

local Players = game:GetService("Players")

-- Far from every arena, so nothing else is in the way.
local ORIGIN = Vector3.new(0, 5000, 5000)
local FOCUS = ORIGIN + Vector3.new(0, 6, 0)
local WANTED = 20
local FRAME = 1 / 60
local SETTLE_FRAMES = 240
local TOLERANCE = 0.1

local LEVEL_BACK = Vector3.new(0, 0, 1)
local LOW_BACK = Vector3.new(0, -1, 1).Unit

local function part(parent: Instance, size: Vector3, offset: Vector3): Part
	local made = Instance.new("Part")
	made.Anchored = true
	made.Transparency = 1
	made.Size = size
	made.CFrame = CFrame.new(ORIGIN + offset)
	made.Parent = parent
	return made
end

return {
	name = "camera_boom_limits",

	setup = function(ctx: any)
		local scripts = Players.LocalPlayer:WaitForChild("PlayerScripts")
		local camera = scripts:WaitForChild("Client"):WaitForChild("Camera")
		ctx.Boom = require(camera:WaitForChild("CameraBoom") :: ModuleScript) :: any
		ctx.C = require(camera:WaitForChild("CameraConstants") :: ModuleScript) :: any
		local folder = Instance.new("Folder")
		folder.Name = "CameraBoomTest"
		folder.Parent = workspace
		ctx.folder = folder
	end,

	run = function(ctx: any)
		local Boom, C = ctx.Boom, ctx.C
		local folder: Folder = ctx.folder
		local function distance(back: Vector3): number
			return Boom.sweep(FOCUS, back, WANTED, {}).distance
		end
		local function expect(what: string, got: number, low: number, high: number)
			assert(got >= low - TOLERANCE and got <= high + TOLERANCE,
				string.format("%s: expected %.1f to %.1f, got %.2f", what, low, high, got))
		end

		-- Nothing in the way.
		expect("open space", distance(LEVEL_BACK), WANTED, WANTED)

		-- An invisible floor (top at the origin) is never crossed, and easing
		-- does not get past it either.
		local floor = part(folder, Vector3.new(30, 2, 30), Vector3.new(0, -1, 0))
		local low = distance(LOW_BACK)
		assert((FOCUS + LOW_BACK * low).Y > ORIGIN.Y, "the camera went through the floor")
		local boom = Boom.new()
		boom:update(FRAME, FOCUS, LEVEL_BACK, WANTED, {})
		local eased = boom:update(FRAME, FOCUS, LOW_BACK, WANTED, {})
		assert((FOCUS + LOW_BACK * eased).Y > ORIGIN.Y, "the camera eased through the floor")

		-- Lying on the floor: the probe ball starts inside it.
		local lying = ORIGIN + Vector3.new(0, C.PROBE_RADIUS / 2, 0)
		local lyingAt = Boom.sweep(lying, LOW_BACK, WANTED, {}).distance
		assert(lyingAt <= C.PROBE_RADIUS, string.format("lying down let the camera %.2f studs into the floor", lyingAt))

		-- The arena's edge, no ground behind it: pulled in to the wall...
		local wall = part(folder, Vector3.new(30, 40, 1), Vector3.new(0, 10, 14.5))
		expect("far wall", distance(LEVEL_BACK), 14 - 2 * C.PROBE_RADIUS, 14)
		-- ...but with the player's back to it, no closer than comfortable.
		wall.CFrame = CFrame.new(ORIGIN + Vector3.new(0, 10, 3))
		expect("wall at the back", distance(LEVEL_BACK), C.COMFORT_DISTANCE, C.COMFORT_DISTANCE)

		-- Pressed right against it, where the probe ball already touches it.
		wall.CFrame = CFrame.new(ORIGIN + Vector3.new(0, 10, 0.9))
		expect("wall touching the player", distance(LEVEL_BACK), C.COMFORT_DISTANCE, C.COMFORT_DISTANCE)
		-- Looking up through it, past the end of the floor.
		floor.Size = Vector3.new(30, 2, 1)
		local beyond = Boom.sweep(FOCUS, LOW_BACK, WANTED, {}).distance
		assert((FOCUS + LOW_BACK * beyond).Y > ORIGIN.Y, "the camera dropped below the ground beyond the arena's edge")
		wall.CFrame = CFrame.new(ORIGIN + Vector3.new(0, 10, 3))

		-- The same wall with ground under the camera is cover: looked through.
		floor.Size = Vector3.new(60, 2, 60)
		expect("cover", distance(LEVEL_BACK), WANTED, WANTED)
		boom = Boom.new()
		boom:update(FRAME, FOCUS, LEVEL_BACK, WANTED, {})
		assert(table.find(boom.crossed, wall), "the wall in the way was not reported as crossed")

		-- A part that does not collide never matters.
		wall.CanCollide = false
		boom:update(FRAME, FOCUS, LEVEL_BACK, WANTED, {})
		assert(#boom.crossed == 0, "a part without collision was reported as crossed")

		-- A character in the way never matters.
		wall.CanCollide = true
		local rig = Instance.new("Model")
		Instance.new("Humanoid").Parent = rig
		rig.Parent = folder
		wall.Parent = rig
		boom:update(FRAME, FOCUS, LEVEL_BACK, WANTED, {})
		assert(#boom.crossed == 0, "a character was reported as crossed")
		wall.Parent = folder
		rig:Destroy()

		-- Loose debris does not count as floor.
		local head = part(folder, Vector3.new(4, 1, 4), Vector3.new(0, 1.5, 4))
		local free = distance(LOW_BACK)
		assert(free < low - TOLERANCE, "test setup: the anchored block is not in the way")
		head.Anchored = false
		assert(math.abs(distance(LOW_BACK) - low) < TOLERANCE, "debris stopped the camera")
		head:Destroy()

		-- Once an edge wall is gone the boom goes all the way back out.
		floor.Size = Vector3.new(30, 2, 30)
		wall.CFrame = CFrame.new(ORIGIN + Vector3.new(0, 10, 14.5))
		boom = Boom.new()
		boom:update(FRAME, FOCUS, LEVEL_BACK, WANTED, {})
		wall:Destroy()
		local last = 0
		for _ = 1, SETTLE_FRAMES do
			local now = boom:update(FRAME, FOCUS, LEVEL_BACK, WANTED, {})
			assert(now >= last - TOLERANCE, "the boom went back in while easing out")
			last = now
		end
		expect("eased out", last, WANTED, WANTED)

		-- The way into first person from a wide shot stays above the floor.
		boom:reset()
		boom:update(FRAME, FOCUS, LOW_BACK, WANTED, {})
		local entering = boom:update(FRAME, FOCUS, LOW_BACK, C.MIN_DISTANCE, {})
		assert((FOCUS + LOW_BACK * entering).Y > ORIGIN.Y, "entering first person went through the floor")

		-- First person is left alone.
		boom:reset()
		local first = boom:update(FRAME, FOCUS, LOW_BACK, C.MIN_DISTANCE, {})
		expect("first person", first, C.MIN_DISTANCE, C.MIN_DISTANCE)
	end,

	teardown = function(ctx: any)
		if ctx.folder then
			ctx.folder:Destroy()
		end
	end,
}
