--!strict

----------------------------------------------------------------------
-- dash_into_a_wall_stays_low — no dash or roll throws the player up
----------------------------------------------------------------------
-- The real DashController on the local character, against walls built on this
-- client, far from every level. Before DashPath, about half of these dashes
-- tipped the body over and threw it up to 37 studs high.
----------------------------------------------------------------------

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local DashController = require(ReplicatedStorage.Shared.Character.DashController)

local ORIGIN = Vector3.new(2000, 300, 2000)
-- The wall's face is ORIGIN.Z; another closes its right end, for the corner.
local WALL_SIZE = Vector3.new(80, 80, 4)
local CORNER_X = 40
local OPEN_X = -100
local STAND_STUDS = 3.1

local ANGLES = { 0, 25, 50 }
local GAPS = { 0.6, 2, 5 }
local SETTLE_SEC = 0.25
local RISE_SEC = 0.12
local WATCH_SEC = 0.45
-- A jump rises 7.2; a roll stays on the floor.
local MAX_AIR_RISE = 8.5
local MAX_ROLL_RISE = 1.5
local MAX_TILT_DEG = 45
-- An open roll travels about 16 studs: the fix must not shorten it.
local MIN_OPEN_ROLL_STUDS = 14

local function part(parent: Instance, size: Vector3, position: Vector3)
	local made = Instance.new("Part")
	made.Anchored = true
	made.Size = size
	made.Position = position
	made.Parent = parent
end

return {
	name = "dash_into_a_wall_stays_low",

	setup = function(ctx: any)
		local character = Players.LocalPlayer.Character :: Model
		ctx.root = character:FindFirstChild("HumanoidRootPart") :: BasePart
		ctx.humanoid = character:FindFirstChildOfClass("Humanoid") :: Humanoid
		ctx.home = ctx.root.CFrame
		local folder = Instance.new("Folder")
		folder.Name = "DashWallTest"
		folder.Parent = workspace
		ctx.folder = folder
		part(folder, Vector3.new(300, 2, 300), ORIGIN - Vector3.yAxis)
		part(folder, WALL_SIZE, ORIGIN + Vector3.new(0, WALL_SIZE.Y / 2, -WALL_SIZE.Z / 2))
		part(folder, Vector3.new(4, 80, 40), ORIGIN + Vector3.new(CORNER_X + 2, 40, 20))
		-- Its own controller, so the player's cooldowns are not in the way.
		ctx.dash = DashController.new(character) :: any
		ctx.dash._enabled = true
	end,

	run = function(ctx: any)
		local root: BasePart, humanoid: Humanoid, dash = ctx.root, ctx.humanoid, ctx.dash
		ctx.failures = {}

		local function trial(label: string, x: number, gap: number, angle: number, air: boolean): number
			local forward = CFrame.Angles(0, math.rad(angle), 0).LookVector
			root.AssemblyLinearVelocity = Vector3.zero
			root.AssemblyAngularVelocity = Vector3.zero
			root.CFrame = CFrame.lookAlong(ORIGIN + Vector3.new(x, STAND_STUDS, gap), forward)
			task.wait(SETTLE_SEC)
			local floor = root.Position.Y
			if air then
				humanoid:ChangeState(Enum.HumanoidStateType.Jumping)
				task.wait(RISE_SEC)
				dash._canDash = true
				dash:_performDash()
			else
				dash._lastRollTime = -math.huge
				dash:_performRoll()
			end
			local start, top, tilt = root.Position, 0, 0
			local stopAt = os.clock() + WATCH_SEC
			while os.clock() < stopAt do
				RunService.Heartbeat:Wait()
				top = math.max(top, root.Position.Y - floor)
				tilt = math.max(tilt, math.deg(math.acos(math.clamp(root.CFrame.UpVector.Y, -1, 1))))
			end
			if top > (if air then MAX_AIR_RISE else MAX_ROLL_RISE) or tilt > MAX_TILT_DEG then
				table.insert(ctx.failures, string.format("%s: rose %.1f, tipped %.0f deg", label, top, tilt))
			end
			local moved = root.Position - start
			return Vector3.new(moved.X, 0, moved.Z).Magnitude
		end

		for _, air in { true, false } do
			local move = if air then "dash" else "roll"
			for _, angle in ANGLES do
				for _, gap in GAPS do
					trial(string.format("%s at %d deg from %.1f", move, angle, gap), 0, gap, angle, air)
				end
			end
			trial(move .. " into a corner", CORNER_X - 2, 2, -45, air)
		end
		ctx.openRoll = trial("open roll", OPEN_X, 20, 180, false)
	end,

	verify = function(ctx: any): (boolean, string?)
		if #ctx.failures > 0 then
			return false, table.concat(ctx.failures, "; ")
		end
		if ctx.openRoll < MIN_OPEN_ROLL_STUDS then
			return false, string.format("an open roll went %.1f studs", ctx.openRoll)
		end
		return true, string.format("20 into walls stayed low, open roll %.1f studs", ctx.openRoll)
	end,

	teardown = function(ctx: any)
		if ctx.root and ctx.home then
			ctx.root.AssemblyLinearVelocity = Vector3.zero
			ctx.root.CFrame = ctx.home
		end
		if ctx.folder then
			ctx.folder:Destroy()
		end
	end,
}
