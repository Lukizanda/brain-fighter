--!strict

----------------------------------------------------------------------
-- cutscene_skip_button — the Skip button comes late and always goes away
----------------------------------------------------------------------
-- A stand-in scene on the real CutsceneStage. The button is not there at once,
-- comes, goes when the scene says it is too late, and is gone once the scene
-- ends, also by an error. A scene that cannot be skipped never has one.
--
-- NOT covered: pressing it, which needs real input.
----------------------------------------------------------------------

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local C = require(ReplicatedStorage.Shared.Hud.CutsceneSkipConfig)

local SLACK_SEC = 0.2

local function frames()
	for _ = 1, 3 do
		RunService.RenderStepped:Wait()
	end
end

return {
	name = "cutscene_skip_button",

	run = function(ctx: any)
		local player = Players.LocalPlayer
		local client = player:WaitForChild("PlayerScripts"):WaitForChild("Client")
		local stage = require(client:WaitForChild("Arena"):WaitForChild("CutsceneStage") :: ModuleScript) :: any
		local gui = player:WaitForChild("PlayerGui"):WaitForChild("CutsceneSkipGui") :: ScreenGui
		ctx.stage = stage

		local isOpen, isBroken = true, false
		local function begin(canSkip: boolean)
			local scene = {} :: any
			scene.step = function()
				if isBroken then
					error("thrown on purpose by cutscene_skip_button")
				end
			end
			scene.stop = function()
				stage.release(scene)
			end
			if canSkip then
				scene.skip = {
					isOpen = function()
						return isOpen
					end,
					press = function() end,
				}
			end
			ctx.scene = scene
			stage.begin(scene)
		end

		begin(true)
		frames()
		assert(not gui.Enabled, "the button was there at once")
		task.wait(C.DELAY_SEC + SLACK_SEC)
		assert(gui.Enabled, "the button never came")
		isOpen = false
		frames()
		assert(not gui.Enabled, "the button outlived its use")
		isOpen = true
		frames()
		ctx.scene.stop()
		assert(not gui.Enabled, "the button outlived its scene")

		begin(true)
		task.wait(C.DELAY_SEC + SLACK_SEC)
		isBroken = true
		frames()
		assert(not gui.Enabled, "the button outlived a scene that failed")

		isBroken = false
		begin(false)
		task.wait(C.DELAY_SEC + SLACK_SEC)
		assert(not gui.Enabled, "a scene that cannot be skipped has a button")
		ctx.scene.stop()
	end,

	teardown = function(ctx: any)
		if ctx.scene then
			ctx.stage.release(ctx.scene)
		end
	end,
}
