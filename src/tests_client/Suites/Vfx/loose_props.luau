--!strict

----------------------------------------------------------------------
-- loose_props — a cone is knocked over, lies still, and can be hit again
----------------------------------------------------------------------
-- The running game's LooseProps, with a prop built on this client over its own
-- floor, high above the level. NOT covered: how it looks, and what each spell
-- sends (LoosePropController).
----------------------------------------------------------------------

local Players = game:GetService("Players")

-- Over the player. Clear of every arena, and near enough to be simulated: a
-- client leaves a part 1,500 studs away hanging (measured 2027-01-02).
local FLOOR_ABOVE = Vector3.new(0, 500, 0)
local FLOOR_SIZE = Vector3.new(120, 2, 120)
local PROP_SIZE = Vector3.new(1.7, 2.2, 1.7)
local SETTLE_SEC = 8
-- The boards drawn over the solid floor, as in the lobby.
local BOARDS_STUDS = 0.15
local SLACK_STUDS = 0.05
local WALK = Vector3.new(16, 0, 0)

local function part(size: Vector3, position: Vector3, parent: Instance): Part
	local made = Instance.new("Part")
	made.Size = size
	made.Position = position
	made.Anchored = true
	made.Parent = parent
	return made
end

local function waitUntil(isDone: () -> boolean): boolean
	local deadline = os.clock() + SETTLE_SEC
	while not isDone() do
		if os.clock() > deadline then
			return false
		end
		task.wait()
	end
	return true
end

return {
	name = "loose_props",
	timeoutSec = 40,

	run = function(ctx: any)
		local arena = Players.LocalPlayer:WaitForChild("PlayerScripts"):WaitForChild("Client"):WaitForChild("Arena")
		local C = require(arena:WaitForChild("LoosePropConstants") :: ModuleScript) :: any
		local LooseProps = require(arena:WaitForChild("LooseProps") :: ModuleScript) :: any

		local character = Players.LocalPlayer.Character or Players.LocalPlayer.CharacterAdded:Wait()
		local floorAt = character:GetPivot().Position + FLOOR_ABOVE
		local top = floorAt.Y + FLOOR_SIZE.Y / 2
		local holder = Instance.new("Folder")
		holder.Parent = workspace
		ctx.holder = holder
		part(FLOOR_SIZE, floorAt, holder)

		local model = Instance.new("Model")
		local home = Vector3.new(floorAt.X, top + BOARDS_STUDS + PROP_SIZE.Y / 2, floorAt.Z)
		local original = part(PROP_SIZE, home, model)
		original.CanCollide = false
		model.Parent = holder
		model:AddTag(C.TAG)
		task.wait()

		local feet = home - Vector3.new(1.8, PROP_SIZE.Y / 2, 0)
		LooseProps.walkInto(feet, 1, WALK * 0.1)
		assert(LooseProps.copyOf(model) == nil, "a slow step kicked it")
		LooseProps.walkInto(feet, 1, -WALK)
		assert(LooseProps.copyOf(model) == nil, "walking away kicked it")
		LooseProps.blast(home + Vector3.new(30, 0, 0), 10, 50)
		assert(LooseProps.copyOf(model) == nil, "a blast out of reach moved it")

		LooseProps.walkInto(feet, 1, WALK)
		local copy = LooseProps.copyOf(model) :: Model?
		assert(copy, "a kick did nothing")
		local body = copy:FindFirstChildWhichIsA("BasePart") :: BasePart
		assert(original.Transparency == 1, "the prop is drawn twice")
		assert(original.Anchored and original.Position == home, "the original moved")
		local function isResting(): boolean
			return not LooseProps.isLoose(model)
		end
		assert(not isResting(), "a kicked prop has no body")
		assert(waitUntil(isResting), "it never came to rest")
		assert(body.Position.X - home.X > 1, "the kick did not carry it forward")
		assert(not body.CanCollide, "the drawn copy is in the way")
		local lowest = math.huge
		for _, x in { -1, 1 } do
			for _, y in { -1, 1 } do
				for _, z in { -1, 1 } do
					lowest = math.min(lowest, (body.CFrame * (PROP_SIZE / 2 * Vector3.new(x, y, z))).Y)
				end
			end
		end
		assert(
			math.abs(lowest - top - BOARDS_STUDS) < SLACK_STUDS,
			string.format("it lies %.2f studs off the boards", lowest - top - BOARDS_STUDS)
		)

		local before = body.Position
		LooseProps.blast(before - Vector3.new(0, 0, 3), 12, 45)
		assert(not isResting(), "a blast left it lying")
		assert(waitUntil(isResting), "it never came to rest after the blast")
		assert(body.Position.Z - before.Z > 1, "the blast did not throw it away from its middle")

		model:RemoveTag(C.TAG)
		task.wait()
		assert(original.Transparency == 0 and copy.Parent == nil, "the original did not come back")
		ctx.isDone = true
	end,

	verify = function(ctx: any): (boolean, string?)
		return ctx.isDone == true, if ctx.isDone then nil else "the test did not finish"
	end,

	teardown = function(ctx: any)
		if ctx.holder then
			ctx.holder:Destroy()
		end
	end,
}
