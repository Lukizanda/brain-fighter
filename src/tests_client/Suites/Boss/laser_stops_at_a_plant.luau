--!strict

----------------------------------------------------------------------
-- laser_stops_at_a_plant — the drawn beam ends where the server's hit does
----------------------------------------------------------------------
-- The eye laser's own drawing, on a bare stand-in boss with two eyes in the
-- open air, burning at one still aim: it ends on a Pootunia in between, and
-- runs on to the aim without one. A plant of another arena stops nothing.
----------------------------------------------------------------------

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Arena = require(ReplicatedStorage.Shared.GameMode.Arena)
local BossConstants = require(ReplicatedStorage.Shared.Boss.BossConstants)
local BrainBody = require(ReplicatedStorage.Shared.Boss.BrainBody)
local C = require(ReplicatedStorage.Shared.Vfx.PootuniaConstants)
local SkillConstants = require(ReplicatedStorage.Shared.Skills.SkillConstants)

local AT = Vector3.new(700, 1800, 700)
local AIM = AT + Vector3.new(0, 0, 40)
local PLANT = AT + Vector3.new(0, 0, 20)
local EYE_GAP = Vector3.new(2, 0, 0)
local ARENA, OTHER_ARENA = "LaserPlantTest", "LaserPlantElsewhere"
local BURN_SEC = 30
local FRAMES = 3
local NEAR = 0.1

local function anchored(name: string, size: Vector3, position: Vector3, parent: Instance): Part
	local part = Instance.new("Part")
	part.Name = name
	part.Anchored = true
	part.CanCollide = false
	part.CanQuery = false
	part.Transparency = 1
	part.Size = size
	part.Position = position
	part.Parent = parent
	return part
end

return {
	name = "laser_stops_at_a_plant",

	run = function(_ctx: any)
		local client = Players.LocalPlayer:WaitForChild("PlayerScripts"):WaitForChild("Client")
		local poses = client:WaitForChild("Vfx"):WaitForChild("BossPoses")
		local EyeLaser = require(poses:WaitForChild("EyeLaser") :: ModuleScript) :: any

		local boss = Instance.new("Model")
		boss.Name = "LaserTestBoss"
		boss:SetAttribute(Arena.ID_ATTRIBUTE, ARENA)
		boss.PrimaryPart = anchored("HumanoidRootPart", Vector3.one, AT, boss)
		anchored(BrainBody.Name.LeftEye, Vector3.one, AT - EYE_GAP, boss)
		anchored(BrainBody.Name.RightEye, Vector3.one, AT + EYE_GAP, boss)
		local humanoid = Instance.new("Humanoid")
		humanoid.Parent = boss

		local plant = Instance.new("Model")
		plant.Name = "LaserTestPlant"
		plant.PrimaryPart = anchored("HumanoidRootPart", C.BODY_SIZE, PLANT, plant)
		local marker = anchored(C.MARKER_NAME, Vector3.one, PLANT - Vector3.yAxis * C.BODY_SIZE.Y / 2, plant)
		local now = workspace:GetServerTimeNow()
		marker:SetAttribute(C.Attribute.OWNER_ID, 0)
		marker:SetAttribute(C.Attribute.HEAL_RADIUS, 1)
		marker:SetAttribute(C.Attribute.PLANTED_AT, now)
		marker:SetAttribute(C.Attribute.ENDS_AT, now + BURN_SEC)
		marker:SetAttribute(C.Attribute.HEALTH, 1)
		Instance.new("Humanoid").Parent = plant
		CollectionService:AddTag(marker, C.TAG)

		local drawing: any = nil
		local function scenario()
			boss.Parent = workspace
			CollectionService:AddTag(boss, SkillConstants.BOSS_TAG)
			drawing = EyeLaser.attach(boss)
			boss:SetAttribute(BossConstants.LASER_AIM_ATTRIBUTE, AIM)
			boss:SetAttribute(BossConstants.LASER_ENDS_AT_ATTRIBUTE, now + BURN_SEC)
			boss:SetAttribute(BossConstants.LASER_FIRES_AT_ATTRIBUTE, now)

			local function endsAt(): number
				for _ = 1, FRAMES do
					RunService.PreRender:Wait()
				end
				RunService.Heartbeat:Wait()
				return drawing.impact.Position.Z - AT.Z
			end

			local open = endsAt()
			assert(open >= AIM.Z - AT.Z - NEAR, `in the open the beam ends {open} studs out`)

			plant:SetAttribute(Arena.ID_ATTRIBUTE, OTHER_ARENA)
			plant.Parent = workspace
			local elsewhere = endsAt()
			assert(elsewhere >= AIM.Z - AT.Z - NEAR, `another arena's plant stopped the beam at {elsewhere}`)

			plant:SetAttribute(Arena.ID_ATTRIBUTE, ARENA)
			local stopped = endsAt()
			local face = PLANT.Z - AT.Z - C.BODY_SIZE.Z / 2
			assert(math.abs(stopped - face) < NEAR, `the beam ends {stopped} studs out, the plant's near side is at {face}`)
		end

		local ok, problem = pcall(scenario :: () -> any)
		if drawing then
			EyeLaser.detach(drawing)
		end
		boss:Destroy()
		plant:Destroy()
		assert(ok, problem)
	end,
}
