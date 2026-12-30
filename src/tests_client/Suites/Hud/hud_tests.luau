--!strict

----------------------------------------------------------------------
-- hud_tests — runs Hud.__tests (HudGate) on a client
----------------------------------------------------------------------
-- Hud.__tests needs Players.LocalPlayer, so it lives in a client suite.
----------------------------------------------------------------------

local ReplicatedStorage = game:GetService("ReplicatedStorage")

return {
	name = "hud_tests",

	run = function(_ctx: any)
		require(ReplicatedStorage.Shared.Hud:FindFirstChild("__tests") :: ModuleScript).run()
	end,
}
