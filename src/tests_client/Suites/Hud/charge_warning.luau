--!strict

----------------------------------------------------------------------
-- charge_warning — the incoming-Inferno glow points at the rival
----------------------------------------------------------------------
-- A rig built on this client, its warning attribute written here in the
-- server's place, seen by the real camera: the glow sits on the edge facing
-- the rig, follows the camera and goes when the warning does.
--
-- NOT covered: when the server warns (duel_charge_warning) and the sound.
----------------------------------------------------------------------

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local ChargeWarningConfig = require(ReplicatedStorage.Shared.Hud.ChargeWarningConfig)
local SkillConstants = require(ReplicatedStorage.Shared.Skills.SkillConstants)
local ChargeWarningConstants = require(ReplicatedStorage.Shared.SpellCast.ChargeWarningConstants)

local EYE = Vector3.new(400, 1500, 400)
local AWAY = 30
local SETTLE_SEC = 0.6
local MIDDLE = 0.5

return {
	name = "charge_warning",

	run = function(_ctx: any)
		local player = Players.LocalPlayer
		local camera = workspace.CurrentCamera :: Camera
		local typeBefore, cameraBefore = camera.CameraType, camera.CFrame
		local gui = player:WaitForChild("PlayerGui"):WaitForChild(ChargeWarningConfig.GUI_NAME)
		local glow = gui:WaitForChild(ChargeWarningConfig.GLOW_NAME) :: Frame

		local rig = Instance.new("Model")
		rig.Name = "ChargeWarningRival"
		Instance.new("Humanoid").Parent = rig
		local root = Instance.new("Part")
		root.Name = "HumanoidRootPart"
		root.Anchored = true
		root.CanCollide = false
		root.Position = EYE + Vector3.new(AWAY, 0, 0)
		root.Parent = rig
		rig.PrimaryPart = root
		rig.Parent = workspace
		CollectionService:AddTag(rig, SkillConstants.DAMAGEABLE_TAGS[1])

		-- Looking down -Z from EYE, so +X is to the right.
		local function look(direction: Vector3)
			camera.CameraType = Enum.CameraType.Scriptable
			camera.CFrame = CFrame.lookAt(EYE, EYE + direction)
			RunService.RenderStepped:Wait()
		end

		local ok, problem = pcall(function()
			look(-Vector3.zAxis)
			rig:SetAttribute(ChargeWarningConstants.ATTRIBUTE, player.UserId + 1)
			task.wait(SETTLE_SEC)
			assert(not glow.Visible, "warned about a rig that warns someone else")

			rig:SetAttribute(ChargeWarningConstants.ATTRIBUTE, player.UserId)
			task.wait(SETTLE_SEC)
			look(-Vector3.zAxis)
			assert(glow.Visible, "no glow")
			assert(glow.Position.X.Scale > MIDDLE, "a rival on the right is not on the right edge")

			look(Vector3.zAxis)
			assert(glow.Position.X.Scale < MIDDLE, "turning round did not move the glow to the left")

			look(Vector3.xAxis)
			assert(glow.Position.Y.Scale < MIDDLE, "a rival ahead is not at the top")

			look(-Vector3.xAxis)
			assert(glow.Position.Y.Scale > MIDDLE, "a rival behind is not at the bottom")

			rig:SetAttribute(ChargeWarningConstants.ATTRIBUTE, nil)
			task.wait(SETTLE_SEC)
			assert(not glow.Visible, "the glow outlived the warning")
		end)

		rig:Destroy()
		camera.CameraType, camera.CFrame = typeBefore, cameraBefore
		assert(ok, problem)
	end,
}
