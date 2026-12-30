--!strict

----------------------------------------------------------------------
-- laserBeamEffect
----------------------------------------------------------------------
-- A beam that grows from one point to another. The template
-- (`Shared.Weapon.Objects.LaserBeam`) exists only in the place file, so it is
-- looked up when a beam is drawn: without it one beam is missing, rather than
-- every world effect of the client that requires this module.
----------------------------------------------------------------------

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")
local Workspace = game:GetService("Workspace")

local Logger = require(ReplicatedStorage.Shared.Core.Logger)

local log = Logger.new("laserBeamEffect")

local LASER_BEAM_VISUAL_SPEED = 200 -- studs/sec; beam travels from muzzle to hit point
local MIN_BEAM_STUDS = 0.01

local warnedMissing = false

local TEMPLATE_PATH = { "Weapon", "Objects", "LaserBeam" }

type LaserBeam = BasePart & {
	StartAttachment: Attachment,
	EndAttachment: Attachment,
	CoreBeam: Beam,
	OtherBeam: Beam,
}

local function cloneTemplate(): LaserBeam?
	local found: Instance? = ReplicatedStorage.Shared
	for _, name in TEMPLATE_PATH do
		found = found and found:FindFirstChild(name)
	end
	if not found or not found:IsA("BasePart") then
		return nil
	end
	local laser = found:Clone()
	local complete = laser:FindFirstChild("StartAttachment")
		and laser:FindFirstChild("EndAttachment")
		and laser:FindFirstChild("CoreBeam")
		and laser:FindFirstChild("OtherBeam")
	if not complete then
		laser:Destroy()
		return nil
	end
	return laser :: any
end

local function laserBeamEffect(startPosition: Vector3, endPosition: Vector3)
	local distance = (startPosition - endPosition).Magnitude
	if distance < MIN_BEAM_STUDS then
		return
	end

	local tweenTime = distance / LASER_BEAM_VISUAL_SPEED
	local tweenInfo = TweenInfo.new(tweenTime, Enum.EasingStyle.Linear, Enum.EasingDirection.Out)

	local laser = cloneTemplate()
	if not laser then
		if not warnedMissing then
			warnedMissing = true
			log:warn("Shared.Weapon.Objects.LaserBeam is missing or incomplete — beams are not drawn")
		end
		return
	end
	laser.CFrame = CFrame.lookAt(startPosition, endPosition)
	laser.StartAttachment.Position = Vector3.zero
	laser.EndAttachment.Position = Vector3.zero -- start at muzzle, grow outward
	laser.CoreBeam.Attachment0 = laser.StartAttachment
	laser.CoreBeam.Attachment1 = laser.EndAttachment
	laser.OtherBeam.Attachment0 = laser.StartAttachment
	laser.OtherBeam.Attachment1 = laser.EndAttachment
	laser.Parent = Workspace

	local tween = TweenService:Create(laser.EndAttachment, tweenInfo, { Position = Vector3.new(0, 0, -distance) })
	tween:Play()
	tween.Completed:Once(function()
		laser:Destroy()
	end)
end

return laserBeamEffect
