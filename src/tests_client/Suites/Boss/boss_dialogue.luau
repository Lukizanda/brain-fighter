--!strict

----------------------------------------------------------------------
-- boss_dialogue — the boss speaks up, and shuts up
----------------------------------------------------------------------
-- A stand-in boss in this player's arena, its attributes written here in the
-- server's place, seen by the running BossDialogueGui: the ward going up gets
-- a line in a bubble that is on the screen and takes no taps, an attack
-- warning silences it that frame, and a dying boss says nothing.
--
-- NOT covered: how it looks, and the lines' timing (Unit/boss_dialogue_rules).
----------------------------------------------------------------------

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local BossConstants = require(ReplicatedStorage.Shared.Boss.BossConstants)
local DeathConstants = require(ReplicatedStorage.Shared.Boss.BossDeathConstants)
local Arena = require(ReplicatedStorage.Shared.GameMode.Arena)
local C = require(ReplicatedStorage.Shared.Hud.BossDialogueConfig)
local Locale = require(ReplicatedStorage.Shared.Localization.Locale)
local SkillConstants = require(ReplicatedStorage.Shared.Skills.SkillConstants)

local EYE = Vector3.new(-400, 1500, 400)
local AWAY = Vector3.new(0, -10, -60)
local LEAD_SEC = 3
-- Long enough for a line to come up, short enough that it is still there.
local SPEAK_SEC = C.TRIGGERS.wardUp.delaySec + C.BIG_GAP_SEC + 0.5

-- Whether `text` is one of the trigger's lines, in this client's language.
local function isLineOf(trigger: C.Trigger, text: string): boolean
	for _, line in trigger.lines do
		if Locale.text(line) == text then
			return true
		end
	end
	return false
end

local function frames()
	for _ = 1, 3 do
		RunService.RenderStepped:Wait()
	end
end

return {
	name = "boss_dialogue",

	run = function(ctx: any)
		local player = Players.LocalPlayer
		local camera = workspace.CurrentCamera :: Camera
		ctx.camera, ctx.cameraType, ctx.cameraCFrame = camera, camera.CameraType, camera.CFrame
		camera.CameraType = Enum.CameraType.Scriptable
		camera.CFrame = CFrame.lookAt(EYE, EYE + AWAY)

		local gui = player:WaitForChild("PlayerGui"):WaitForChild(C.GUI_NAME)
		local bubble = gui:WaitForChild(C.BUBBLE_NAME) :: Frame
		local label = bubble:WaitForChild(C.TEXT_NAME) :: TextLabel

		local boss = Instance.new("Model")
		ctx.boss = boss
		boss.Name = "DialogueBoss"
		Instance.new("Humanoid").Parent = boss
		local root = Instance.new("Part")
		root.Name = "HumanoidRootPart"
		root.Anchored = true
		root.CanCollide = false
		root.Position = EYE + AWAY
		root.Parent = boss
		boss.PrimaryPart = root
		boss:SetAttribute(Arena.ID_ATTRIBUTE, Arena.idOf(player))
		boss.Parent = workspace
		CollectionService:AddTag(boss, SkillConstants.BOSS_TAG)
		frames()
		assert(not bubble.Visible, "he talks about nothing")

		boss:SetAttribute(BossConstants.WARD_UP_ATTRIBUTE, true)
		task.wait(SPEAK_SEC)
		assert(bubble.Visible, "no line for the ward going up")
		assert(isLineOf(C.TRIGGERS.wardUp, label.Text), "not a ward line: " .. label.Text)
		local low, high = bubble.AbsolutePosition, bubble.AbsolutePosition + bubble.AbsoluteSize
		local view = camera.ViewportSize
		assert(low.X >= 0 and high.X <= view.X and high.Y <= view.Y, "the bubble is off the screen")
		for _, part in gui:GetDescendants() do
			assert(not (part:IsA("GuiObject") and part.Active), part.Name .. " takes taps")
		end

		boss:SetAttribute(BossConstants.PENDING_ATTACK_ATTRIBUTE, BossConstants.EYE_LASER_ATTACK)
		boss:SetAttribute(BossConstants.WINDUP_ENDS_AT_ATTRIBUTE, workspace:GetServerTimeNow() + LEAD_SEC)
		frames()
		assert(not bubble.Visible, "he talks over a warning")

		-- Taken back: nothing to say about that attack, but the ward's end is
		-- a moment of its own.
		boss:SetAttribute(BossConstants.PENDING_ATTACK_ATTRIBUTE, nil)
		boss:SetAttribute(BossConstants.WARD_UP_ATTRIBUTE, nil)
		task.wait(SPEAK_SEC)
		assert(bubble.Visible and isLineOf(C.TRIGGERS.wardBroken, label.Text), "no line for the ward breaking")

		-- Long enough ago that the death cutscene is over: it would start for this
		-- boss too, and hold the camera into the next test.
		boss:SetAttribute(DeathConstants.DIED_AT_ATTRIBUTE, workspace:GetServerTimeNow() - DeathConstants.END_SEC)
		frames()
		assert(not bubble.Visible, "he talks through his death")
	end,

	verify = function(): (boolean, string?)
		return true, "a line for the ward, silence under a warning and in death"
	end,

	teardown = function(ctx: any)
		if ctx.boss then
			ctx.boss:Destroy()
		end
		if ctx.camera then
			ctx.camera.CameraType = ctx.cameraType
			ctx.camera.CFrame = ctx.cameraCFrame
		end
	end,
}
