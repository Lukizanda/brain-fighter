--!strict

----------------------------------------------------------------------
-- see_through_box — which parts stand between the camera and the player
----------------------------------------------------------------------

local Players = game:GetService("Players")

return {
	name = "see_through_box",

	run = function(_ctx: any)
		local scripts = Players.LocalPlayer:WaitForChild("PlayerScripts")
		local source = scripts:WaitForChild("Client"):WaitForChild("Camera"):WaitForChild("SeeThrough")
		local hits = (require(source :: ModuleScript) :: any).segmentHitsBox

		local from, to = Vector3.new(0, 0, -10), Vector3.new(0, 0, 10)
		local half = Vector3.new(4, 4, 0.5)
		local turned = CFrame.Angles(0, math.rad(45), 0)

		assert(hits(from, to, CFrame.identity, half, 0), "a panel across the line")
		assert(hits(from, to, turned, half, 0), "a turned panel across the line")
		assert(hits(Vector3.zero, to, CFrame.identity, half, 0), "a camera inside the box")
		assert(not hits(from, to, CFrame.new(5, 0, 0), half, 0), "a panel beside the line")
		assert(hits(from, to, CFrame.new(5, 0, 0), half, 1.5), "a panel beside the line, inflated")
		assert(not hits(from, to, CFrame.new(0, 0, 12), half, 0), "a panel beyond the end")
		assert(not hits(from, to, CFrame.new(0, 0, -12), half, 0), "a panel behind the start")
		-- The world-aligned box around this turned panel covers the end of the
		-- line; the panel itself does not.
		assert(not hits(from, to, CFrame.new(2, 0, 11.5) * turned, Vector3.new(4, 4, 0.1), 0), "turned panel edge")
	end,
}
