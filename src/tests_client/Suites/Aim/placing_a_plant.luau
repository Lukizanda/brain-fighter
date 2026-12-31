--!strict

----------------------------------------------------------------------
-- placing_a_plant — the marker a placed spell waits behind
----------------------------------------------------------------------
-- The player is stood on a floor high over everything and asked where to
-- plant: white ahead of them, red at a wall, every tap taken meanwhile, and
-- nothing left behind when they give up.
--
-- NOT covered: the tap itself, which TapInput owns, and the cast it makes
-- (Skills/pootunia_placed).
----------------------------------------------------------------------

local Players = game:GetService("Players")

local ORIGIN = Vector3.new(400, 1200, 700)
local FLOOR_SIZE = Vector3.new(80, 1, 80)
local WALL_SIZE = Vector3.new(80, 30, 1)
local ROOT_OVER_FLOOR = 3
local AHEAD = 12
local MARKER_NAME = "CosmeticRing"
local WHITE = Color3.new(1, 1, 1)
local NEAR = 0.5
local FRAMES_SEC = 0.2

return {
	name = "placing_a_plant",

	run = function(_ctx: any)
		local player = Players.LocalPlayer
		local client = player:WaitForChild("PlayerScripts"):WaitForChild("Client")
		local SpellPlacing = require(client:WaitForChild("SpellPlacing") :: ModuleScript) :: any
		local TapInput = require(client:WaitForChild("TapInput") :: ModuleScript) :: any
		local character = player.Character or player.CharacterAdded:Wait()
		local root = character:WaitForChild("HumanoidRootPart") :: BasePart
		local before = character:GetPivot()
		local made: { Instance } = {}

		local function solid(size: Vector3, at: CFrame)
			local part = Instance.new("Part")
			part.Anchored = true
			part.Size = size
			part.CFrame = at
			part.Parent = workspace
			table.insert(made, part)
		end
		-- The markers standing near the stage, the white or red one last.
		local function markers(): { BasePart }
			local found: { BasePart } = {}
			for _, item in workspace:GetChildren() do
				if item.Name == MARKER_NAME and item:IsA("BasePart") and (item.Position - ORIGIN).Magnitude < FLOOR_SIZE.X then
					table.insert(found, item)
				end
			end
			table.sort(found, function(a: BasePart, b: BasePart): boolean
				return a.Position.Y < b.Position.Y
			end)
			return found
		end
		local function colorOf(marker: BasePart): Color3
			return (marker:FindFirstChildWhichIsA("UIStroke", true) :: UIStroke).Color
		end

		local function scenario()
			solid(FLOOR_SIZE, CFrame.new(ORIGIN - Vector3.yAxis * FLOOR_SIZE.Y / 2))
			root.Anchored = true
			character:PivotTo(CFrame.new(ORIGIN + Vector3.yAxis * ROOT_OVER_FLOOR))
			task.wait(FRAMES_SEC)

			SpellPlacing.begin({
				aheadStuds = AHEAD,
				place = function(): boolean
					return true
				end,
			})
			task.wait(FRAMES_SEC)
			assert(SpellPlacing.isActive() and TapInput.isTaken(), "it is not waiting for a tap")
			local found = markers()
			assert(#found == 2, #found .. " rings, not the marker and its rim")
			local marker = found[2]
			assert(colorOf(marker) == WHITE, "not white on an open floor")
			local look = (workspace.CurrentCamera :: Camera).CFrame.LookVector
			local heading = Vector3.new(look.X, 0, look.Z).Unit
			local off = (marker.Position - (ORIGIN + heading * AHEAD)).Magnitude
			assert(off < NEAR, `the marker is {off} studs from the spot ahead`)

			solid(WALL_SIZE, CFrame.lookAlong(ORIGIN + heading * AHEAD / 2 + Vector3.yAxis * WALL_SIZE.Y / 2, heading))
			task.wait(FRAMES_SEC)
			assert(colorOf(marker) ~= WHITE, "still white through a wall")

			-- A wall's marker is a box, across the player's view.
			local BOX = Vector2.new(16, 2)
			SpellPlacing.begin({
				aheadStuds = AHEAD,
				footprint = BOX,
				place = function(): boolean
					return true
				end,
			})
			task.wait(FRAMES_SEC)
			local box = markers()[2]
			assert(box and box.Size.X == BOX.X and box.Size.Z == BOX.Y, "the box is not the wall's footprint")
			assert(math.abs(box.CFrame.LookVector:Dot(heading)) > 0.99, "the box does not lie across the view")

			SpellPlacing.cancel("the test is done")
			task.wait(FRAMES_SEC)
			assert(not SpellPlacing.isActive() and not TapInput.isTaken(), "it still takes the taps")
			assert(#markers() == 0, "a marker is left on the floor")
		end

		local ok, problem = pcall(scenario :: () -> any)
		SpellPlacing.cancel("the test is over")
		for _, instance in made do
			instance:Destroy()
		end
		character:PivotTo(before)
		root.Anchored = false
		assert(ok, problem)
	end,
}
