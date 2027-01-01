--!strict

----------------------------------------------------------------------
-- attack_warning — a player is told of every boss attack before it lands
----------------------------------------------------------------------
-- A stand-in boss in this player's arena, its two intent attributes written
-- here in the server's place, seen by the running BossWarningGui: each of the
-- Brain's attacks has its own card and its own sound, a boss out of view is
-- pointed at, and the warning goes at once when the attack will not come.
--
-- NOT covered: how it looks, and the body tells at the boss.
----------------------------------------------------------------------

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local SoundService = game:GetService("SoundService")

local BossConstants = require(ReplicatedStorage.Shared.Boss.BossConstants)
local Arena = require(ReplicatedStorage.Shared.GameMode.Arena)
local BossWarningConfig = require(ReplicatedStorage.Shared.Hud.BossWarningConfig)
local SkillConstants = require(ReplicatedStorage.Shared.Skills.SkillConstants)

local EYE = Vector3.new(400, 1500, 400)
local AWAY = Vector3.new(0, 0, -60)
local LEAD_SEC = 3
local SHORT_LEAD_SEC = 0.6
local BRAIN_ATTACKS = {
	BossConstants.EYE_LASER_ATTACK,
	BossConstants.BOMB_LOB_ATTACK,
	BossConstants.GROUND_SLAM_ATTACK,
}

local function frames()
	for _ = 1, 3 do
		RunService.RenderStepped:Wait()
	end
end

local function playing(): Sound?
	for _, sound in SoundService:GetChildren() do
		if sound:IsA("Sound") and sound.Name == BossWarningConfig.SOUND_NAME and sound.IsPlaying then
			return sound
		end
	end
	return nil
end

return {
	name = "attack_warning",

	run = function(ctx: any)
		local player = Players.LocalPlayer
		local camera = workspace.CurrentCamera :: Camera
		ctx.camera, ctx.cameraType, ctx.cameraCFrame = camera, camera.CameraType, camera.CFrame
		local gui = player:WaitForChild("PlayerGui"):WaitForChild(BossWarningConfig.GUI_NAME)
		local card = gui:WaitForChild(BossWarningConfig.CARD_NAME) :: Frame
		local pointer = gui:WaitForChild(BossWarningConfig.POINTER_NAME) :: Frame

		local boss = Instance.new("Model")
		ctx.boss = boss
		boss.Name = "AttackWarningBoss"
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

		local function announce(attack: string?, leadSec: number)
			boss:SetAttribute(BossConstants.PENDING_ATTACK_ATTRIBUTE, attack)
			boss:SetAttribute(BossConstants.WINDUP_ENDS_AT_ATTRIBUTE,
				if attack then workspace:GetServerTimeNow() + leadSec else nil)
			frames()
		end
		local function look(direction: Vector3)
			camera.CameraType = Enum.CameraType.Scriptable
			camera.CFrame = CFrame.lookAt(EYE, EYE + direction)
			frames()
		end

		look(AWAY)
		assert(not card.Visible, "a card with nothing coming")

		local titles: { [string]: boolean } = {}
		local sounds: { [string]: boolean } = {}
		for _, attack in BRAIN_ATTACKS do
			announce(attack, LEAD_SEC)
			assert(card.Visible, attack .. " has no card")
			assert(not pointer.Visible, attack .. " points at a boss in view")
			local title = (card:FindFirstChild("Title") :: TextLabel).Text
			assert(not titles[title], attack .. " is called the same as another attack")
			titles[title] = true
			-- A sound may wait for the body: the bomb's for its first gulp.
			local spec = BossWarningConfig.ATTACKS[attack].sound
			assert(spec, attack .. " has no sound")
			task.wait(spec.beats[1])
			frames()
			local sound = playing()
			assert(sound, attack .. " makes no sound")
			assert(not sounds[sound.SoundId], attack .. " sounds the same as another attack")
			sounds[sound.SoundId] = true
			announce(nil, 0)
			assert(not card.Visible, attack .. "'s card outlived the attack being taken back")
			assert(not playing(), attack .. "'s sound outlived it")
		end

		-- The leap sounds like the slam it is, but asks for something else.
		announce(BossConstants.LEAP_SLAM_ATTACK, LEAD_SEC)
		assert(card.Visible and not titles[(card:FindFirstChild("Title") :: TextLabel).Text], "the leap has no card of its own")
		assert(playing(), "the leap makes no sound")
		announce(nil, 0)

		-- Its target is told to get out and shown the boss; anyone else is told to
		-- stay out and shown the circle.
		local advice = card:FindFirstChild("Advice") :: TextLabel
		local leapCard = BossWarningConfig.ATTACKS[BossConstants.LEAP_SLAM_ATTACK]
		boss:SetAttribute(BossConstants.LEAP_TO_ATTRIBUTE, EYE - AWAY)
		boss:SetAttribute(BossConstants.LEAP_TARGET_ATTRIBUTE, player.UserId)
		announce(BossConstants.LEAP_SLAM_ATTACK, LEAD_SEC)
		assert(advice.Text == leapCard.advice, "its target is not told to get out")
		assert(not pointer.Visible, "its target is pointed away from the boss")
		announce(nil, 0)
		boss:SetAttribute(BossConstants.LEAP_TARGET_ATTRIBUTE, player.UserId + 1)
		announce(BossConstants.LEAP_SLAM_ATTACK, LEAD_SEC)
		assert(advice.Text == leapCard.adviceNotTarget, "a bystander is told to get out of the circle")
		assert(pointer.Visible, "a bystander is not pointed at the circle")
		announce(nil, 0)
		boss:SetAttribute(BossConstants.LEAP_TO_ATTRIBUTE, nil)
		boss:SetAttribute(BossConstants.LEAP_TARGET_ATTRIBUTE, nil)

		announce(BossConstants.EYE_LASER_ATTACK, LEAD_SEC)
		look(-AWAY)
		assert(pointer.Visible, "no pointer to a boss behind the player")
		look(AWAY)
		assert(not pointer.Visible, "the pointer stayed with the boss in view")

		boss:SetAttribute(SkillConstants.FROZEN_ATTRIBUTE, true)
		frames()
		assert(not card.Visible, "a frozen boss still warns")
		boss:SetAttribute(SkillConstants.FROZEN_ATTRIBUTE, nil)
		announce(nil, 0)

		boss:SetAttribute(Arena.ID_ATTRIBUTE, "SomeOtherArena")
		announce(BossConstants.EYE_LASER_ATTACK, LEAD_SEC)
		assert(not card.Visible, "warned about another arena's boss")
		boss:SetAttribute(Arena.ID_ATTRIBUTE, Arena.idOf(player))

		announce(BossConstants.GROUND_SLAM_ATTACK, SHORT_LEAD_SEC)
		assert(card.Visible, "no card for a short warning")
		task.wait(SHORT_LEAD_SEC)
		frames()
		assert(not card.Visible, "the card outlived the landing")

		announce(BossConstants.BOMB_LOB_ATTACK, LEAD_SEC)
		boss:Destroy()
		frames()
		assert(not card.Visible, "the card outlived the boss")
	end,

	teardown = function(ctx: any)
		if ctx.boss then
			ctx.boss:Destroy()
		end
		if ctx.camera then
			ctx.camera.CameraType, ctx.camera.CFrame = ctx.cameraType, ctx.cameraCFrame
		end
	end,
}
