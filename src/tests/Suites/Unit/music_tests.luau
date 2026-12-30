--!strict

----------------------------------------------------------------------
-- music_tests — autorunner wrapper for Music.__tests
----------------------------------------------------------------------
-- Which background track each player state and arena mode asks for.
----------------------------------------------------------------------

local ReplicatedStorage = game:GetService("ReplicatedStorage")

return {
	name = "music_tests",

	run = function(_ctx: any)
		require(ReplicatedStorage.Shared.Music:FindFirstChild("__tests") :: ModuleScript).run()
	end,
}
