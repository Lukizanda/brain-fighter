--!strict

----------------------------------------------------------------------
-- CameraController
----------------------------------------------------------------------
-- Keeps the camera out of floors and walls, and makes what stands between
-- it and the player see-through.
--
-- Roblox's PlayerModule still owns the camera: mouse, touch, gamepad, shift
-- lock, zoom input, the character's own fade and `Camera.CFrame`. It asks an
-- occlusion module where the camera ends up, and that one answer is ours
-- (`Poppercam.Update` is replaced). So nothing here writes `Camera.CFrame`
-- and there is no second camera to keep in step.
--
-- If Roblox ever moves that module, we run right after its camera step and
-- correct the CFrame instead, and say so in the log.
--
-- Rules: CameraBoom. Fading: SeeThrough. See wiki/systems/Camera.md.
----------------------------------------------------------------------

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Logger = require(ReplicatedStorage.Shared.Core.Logger)
local CameraBoom = require(script.Parent.CameraBoom)
local SeeThrough = require(script.Parent.SeeThrough)
local C = require(script.Parent.CameraConstants)

local log = Logger.new("CameraController")

local player = Players.LocalPlayer
local boom = CameraBoom.new()
local seeThrough = SeeThrough.get()

local ignore: { Instance } = {}
-- Puts the stock behaviour back; nil while disabled.
local uninstall: (() -> ())? = nil

-- Same view direction, at the distance the level allows.
local function place(dt: number, desired: CFrame, focus: CFrame): CFrame
	table.clear(ignore)
	if player.Character then
		table.insert(ignore, player.Character)
	end

	local back = -desired.LookVector
	local wanted = (desired.Position - focus.Position).Magnitude
	local distance = boom:update(dt, focus.Position, back, wanted, ignore)
	local position = focus.Position + back * distance
	seeThrough:update(dt, position, focus.Position, boom.crossed, boom.lookDepth)
	return desired.Rotation + position
end

local function findPoppercam(): any
	local playerScripts = player:WaitForChild("PlayerScripts")
	local playerModule = playerScripts:WaitForChild("PlayerModule", C.PLAYER_MODULE_TIMEOUT_SEC)
	local cameraModule = playerModule and playerModule:WaitForChild("CameraModule", C.PLAYER_MODULE_TIMEOUT_SEC)
	local source = cameraModule and cameraModule:WaitForChild("Poppercam", C.PLAYER_MODULE_TIMEOUT_SEC)
	if not (source and source:IsA("ModuleScript")) then
		return nil
	end
	local ok, module = pcall(require, source)
	if ok and type(module) == "table" and type((module :: any).Update) == "function" then
		return module
	end
	return nil
end

local poppercam = findPoppercam()

local function enable()
	if uninstall then
		return
	end
	player.CameraMaxZoomDistance = C.MAX_ZOOM
	boom:reset()
	seeThrough:enable()

	if poppercam then
		local stock = poppercam.Update
		poppercam.Update = function(_self: any, dt: number, desired: CFrame, focus: CFrame): (CFrame, CFrame)
			return place(dt, desired, focus), focus
		end
		uninstall = function()
			poppercam.Update = stock
		end
		log:info("installed in the stock camera")
		return
	end

	log:warn("the stock camera's Poppercam module was not found - correcting the camera after it instead")
	RunService:BindToRenderStep(C.FALLBACK_STEP_NAME, Enum.RenderPriority.Camera.Value + 1, function(dt: number)
		local camera = workspace.CurrentCamera
		if camera and camera.CameraType == Enum.CameraType.Custom then
			camera.CFrame = place(dt, camera.CFrame, camera.Focus)
		end
	end)
	uninstall = function()
		RunService:UnbindFromRenderStep(C.FALLBACK_STEP_NAME)
	end
end

local function disable()
	if uninstall then
		uninstall()
		uninstall = nil
	end
	seeThrough:disable()
end

local function destroy()
	disable()
	seeThrough:destroy()
end

enable()
script.Destroying:Connect(destroy)
