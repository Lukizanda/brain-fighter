--!strict

----------------------------------------------------------------------
-- cutscene_gives_camera_back — a player always gets their own view back
----------------------------------------------------------------------
-- Runs a stand-in scene on the real CutsceneStage. Ended in the ordinary way
-- or by an error in its step, the camera is Roblox's again and follows the
-- character the player has now: one who died and respawned during the scene
-- was left watching the dead one's last spot (seen 2027-01-01).
--
-- NOT covered: a real respawn (the old subject is faked), and the scenes
-- themselves.
----------------------------------------------------------------------

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")

local VIEW = CFrame.new(0, 1000, 0)

local function frames()
	for _ = 1, 3 do
		RunService.RenderStepped:Wait()
	end
end

return {
	name = "cutscene_gives_camera_back",

	run = function(ctx: any)
		local player = Players.LocalPlayer
		local client = player:WaitForChild("PlayerScripts"):WaitForChild("Client")
		local stage = require(client:WaitForChild("Arena"):WaitForChild("CutsceneStage") :: ModuleScript) :: any
		local camera = workspace.CurrentCamera :: Camera
		local character = player.Character or player.CharacterAdded:Wait()
		local humanoid = character:WaitForChild("Humanoid") :: Humanoid
		ctx.stage, ctx.camera, ctx.humanoid = stage, camera, humanoid
		-- Never in the world, like the character of a player who has respawned.
		local dead = Instance.new("Humanoid")
		ctx.dead = dead

		local function check(how: string)
			assert(camera.CameraType == Enum.CameraType.Custom, how .. ": the camera was not handed back")
			assert(camera.CameraSubject == humanoid, how .. ": the camera does not follow the player")
		end

		local scene = {} :: any
		ctx.scene = scene
		scene.step = function()
			stage.show(VIEW)
		end
		scene.stop = function()
			stage.release(scene)
		end
		stage.begin(scene)
		frames()
		assert(camera.CameraType == Enum.CameraType.Scriptable, "the scene never took the camera")
		camera.CameraSubject = dead
		scene.stop()
		check("ended")

		scene.step = function()
			stage.show(VIEW)
			camera.CameraSubject = dead
			error("thrown on purpose by cutscene_gives_camera_back")
		end
		stage.begin(scene)
		frames()
		check("failed")
	end,

	teardown = function(ctx: any)
		if ctx.scene then
			ctx.stage.release(ctx.scene)
		end
		if ctx.camera then
			ctx.camera.CameraType = Enum.CameraType.Custom
			ctx.camera.CameraSubject = ctx.humanoid
		end
		if ctx.dead then
			ctx.dead:Destroy()
		end
	end,
}
