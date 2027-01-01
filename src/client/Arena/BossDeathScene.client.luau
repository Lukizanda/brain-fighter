--!strict

----------------------------------------------------------------------
-- BossDeathScene
----------------------------------------------------------------------
-- The boss's death as the player sees it: the camera on it from the last hit,
-- in as it swells, thrown back by the burst, the victory card, then back to
-- where they were looking.
--
-- The server (BossDeath) stamps the instant of death on the boss and holds the
-- players; this only watches. It runs on the server's clock, so the team sees
-- one death together and a late arrival joins it part-way, and it needs no
-- character: someone dead or respawning watches too. The body animates itself
-- (BossPoses/Ceremony).
--
-- Skipping gives this player their view at once; the team goes home sooner once
-- all of them have (the server's SkipBallot).
----------------------------------------------------------------------

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local SoundService = game:GetService("SoundService")

local Arena = require(ReplicatedStorage.Shared.GameMode.Arena)
local BossDeathConfig = require(ReplicatedStorage.Shared.Hud.BossDeathConfig)
local BossIntroBuilder = require(ReplicatedStorage.Shared.Hud.BossIntroBuilder)
local DeathConstants = require(ReplicatedStorage.Shared.Boss.BossDeathConstants)
local HudConstants = require(ReplicatedStorage.Shared.Hud.HudConstants)
local Logger = require(ReplicatedStorage.Shared.Core.Logger)
local ScreenImpact = require(ReplicatedStorage.Shared.Vfx.ScreenImpact)
local Settings = require(ReplicatedStorage.Shared.Settings)
local SkillConstants = require(ReplicatedStorage.Shared.Skills.SkillConstants)
local VfxConfig = require(ReplicatedStorage.Shared.Vfx.VfxConfig)
local C = require(script.Parent.BossDeathSceneConstants)
local CutsceneStage = require(script.Parent.CutsceneStage)

local log = Logger.new("BossDeathScene")

local skipRemote = ReplicatedStorage.Shared.Boss.BossEvents.SkipCutscene :: RemoteEvent

local LEVEL = Vector3.new(1, 0, 1)
local ROOT_NAME = "HumanoidRootPart"

type Show = {
	scene: CutsceneStage.Scene,
	arenaId: string,
	diedAt: number,
	-- Where the shots are taken from: on the boss, level, turned to a clear side.
	frame: CFrame,
	boss: Model,
	-- The player's own view, to give back.
	look: Vector3,
	zoom: number,
	burst: boolean,
	carded: boolean,
	-- Whether the camera flies back to the player; nil until it is time to.
	returning: boolean?,
}

local player = Players.LocalPlayer
local gui = BossIntroBuilder.build({
	guiName = BossDeathConfig.GUI_NAME,
	name = BossDeathConfig.NAME,
	title = BossDeathConfig.TITLE,
})
gui.screenGui.DisplayOrder = HudConstants.LAYERS.Cutscene
-- Made once and kept: a new Sound is silent while it loads.
local sting = Instance.new("Sound")
sting.Name = C.STING_NAME
sting.SoundId = VfxConfig.SFX.bossDeathSting
sting.Volume = C.STING_VOLUME
sting.Parent = SoundService
gui.screenGui.Parent = player:WaitForChild("PlayerGui")

local connections: { RBXScriptConnection } = {}
local watched: { [Instance]: { RBXScriptConnection } } = {}
local show: Show? = nil
-- The death this player skipped: it does not come back.
local skippedBoss: Model? = nil

-- ---------------------------------------------------------------
-- Camera
-- ---------------------------------------------------------------

local function shotView(frame: CFrame, t: number): CFrame
	local index = 1
	for i, shot in C.SHOTS do
		if t >= shot.fromSec then
			index = i
		end
	end
	local shot = C.SHOTS[index]
	local following = C.SHOTS[index + 1]
	local to = if following then following.fromSec else DeathConstants.END_SEC
	local k = math.clamp((t - shot.fromSec) / (to - shot.fromSec), 0, 1)
	k = if shot.isThrown then 1 - (1 - k) ^ C.THROWN_POWER else CutsceneStage.ease(k)
	return CFrame.lookAt(
		frame:PointToWorldSpace(shot.from:Lerp(shot.to, k)),
		frame:PointToWorldSpace(shot.lookFrom:Lerp(shot.lookTo, k))
	)
end

-- A kick of `studs`, `since` seconds ago.
local function swing(since: number, studs: number): number
	if since < 0 then
		return 0
	end
	return math.sin(since * C.JOLT_HZ * 2 * math.pi) * math.exp(-C.JOLT_DECAY * since) * studs
end

local function jolt(t: number): Vector3
	if Settings.isReducedVfx() then
		return Vector3.zero
	end
	return -Vector3.yAxis * (swing(t, C.HIT_JOLT_STUDS) + swing(t - DeathConstants.BURST_AT_SEC, C.BURST_JOLT_STUDS))
end

-- The boss's frame turned to the first side the whole scene can be seen from,
-- or the one with the fewest shots blocked.
local function clearFrame(boss: Model, root: BasePart): CFrame
	local facing = root.CFrame.LookVector * LEVEL
	local level = CFrame.lookAlong(root.Position, if facing.Magnitude > 0 then facing else -Vector3.zAxis)
	local params = CutsceneStage.arenaParams(boss)
	local best, fewest = level, math.huge
	for _, turn in C.TURNS_DEG do
		local frame = level * CFrame.Angles(0, math.rad(turn), 0)
		local blocked = 0
		for _, shot in C.SHOTS do
			for _, place in { shot.from, shot.to } do
				if workspace:Raycast(root.Position, frame:VectorToWorldSpace(place), params) then
					blocked += 1
				end
			end
		end
		if blocked < fewest then
			best, fewest = frame, blocked
		end
		if blocked == 0 then
			break
		end
	end
	return best
end

-- ---------------------------------------------------------------
-- The show
-- ---------------------------------------------------------------

local function playerRoot(): BasePart?
	local root = player.Character and player.Character:FindFirstChild(ROOT_NAME)
	return if root and root:IsA("BasePart") then root else nil
end

local function stop()
	local current = show
	if not current then
		return
	end
	show = nil
	gui:setBars(false)
	gui:setNameShown(false)
	local root = playerRoot()
	if root and Arena.idOf(player) == current.arenaId then
		CutsceneStage.show(CutsceneStage.behindPlayer(root, current.look, current.zoom))
	end
	CutsceneStage.release(current.scene)
	log:info("The player has their view back")
end

-- Near enough, and facing closely enough the same way, not to be a whip.
local function canFlyTo(view: CFrame, own: CFrame): boolean
	return (own.Position - view.Position).Magnitude < C.RETURN_MAX_STUDS
		and math.deg(view.LookVector:Angle(own.LookVector)) < C.RETURN_MAX_TURN_DEG
end

local function step()
	local current = show
	if not current then
		return
	end
	local t = workspace:GetServerTimeNow() - current.diedAt
	if t >= DeathConstants.END_SEC or Arena.idOf(player) ~= current.arenaId then
		stop()
		return
	end

	local target = current.frame.Position
	local view = CutsceneStage.clearOfWalls(shotView(current.frame, t), target, CutsceneStage.arenaParams(current.boss))
		+ jolt(t)
	local left = DeathConstants.END_SEC - t
	if left < C.RETURN_SEC then
		local root = playerRoot()
		local own = root and CutsceneStage.behindPlayer(root, current.look, current.zoom)
		-- Settled once: a flight begun part-way would jump.
		if current.returning == nil then
			local flies = own ~= nil and canFlyTo(view, own)
			current.returning = flies
			if flies then
				gui:setNameShown(false)
				gui:setBars(false)
			end
		end
		if own and current.returning then
			view = view:Lerp(own, CutsceneStage.ease(1 - left / C.RETURN_SEC))
		end
	end
	CutsceneStage.show(view)

	if t >= DeathConstants.BURST_AT_SEC and not current.burst then
		current.burst = true
		if t < DeathConstants.BURST_AT_SEC + C.BURST_IMPACT.releaseSec then
			ScreenImpact.play(C.BURST_IMPACT, 1)
		end
	end
	if t >= C.CARD_AT_SEC and not current.carded then
		current.carded = true
		gui:popName()
		if t < C.CARD_AT_SEC + C.STING_LATE_SEC then
			sting:Play()
		end
	end
end

local function consider(boss: Model)
	local diedAt = boss:GetAttribute(DeathConstants.DIED_AT_ATTRIBUTE)
	local root = boss:FindFirstChild(ROOT_NAME)
	local camera = workspace.CurrentCamera
	if show or boss == skippedBoss or typeof(diedAt) ~= "number" or not root or not root:IsA("BasePart") or not camera then
		return
	end
	local arenaId = Arena.idOf(boss)
	local left = diedAt + DeathConstants.END_SEC - workspace:GetServerTimeNow()
	if Arena.idOf(player) ~= arenaId or left < C.MIN_LEFT_SEC then
		return
	end
	local scene: CutsceneStage.Scene = {
		step = step,
		stop = stop,
		skip = {
			isOpen = function(): boolean
				return diedAt + DeathConstants.END_SEC - workspace:GetServerTimeNow() > C.RETURN_SEC
			end,
			press = function()
				skippedBoss = boss
				skipRemote:FireServer()
				stop()
			end,
		},
	}
	show = {
		scene = scene,
		arenaId = arenaId,
		diedAt = diedAt,
		frame = clearFrame(boss, root),
		boss = boss,
		look = camera.CFrame.LookVector,
		zoom = CutsceneStage.playerZoom(),
		burst = false,
		carded = false,
		returning = nil,
	}
	gui:setBars(true)
	CutsceneStage.begin(scene)
	log:info(string.format("Watching the boss die (%.1f s left)", left))
end

local function considerAll()
	for boss in watched do
		consider(boss :: Model)
	end
end

-- ---------------------------------------------------------------
-- Lifecycle
-- ---------------------------------------------------------------

local function unwatch(boss: Instance)
	local bossConnections = watched[boss]
	if not bossConnections then
		return
	end
	for _, connection in bossConnections do
		connection:Disconnect()
	end
	watched[boss] = nil
	if skippedBoss == boss then
		skippedBoss = nil
	end
end

local function watch(boss: Instance)
	if not boss:IsA("Model") or watched[boss] then
		return
	end
	watched[boss] = {
		boss:GetAttributeChangedSignal(DeathConstants.DIED_AT_ATTRIBUTE):Connect(function()
			consider(boss)
		end),
		-- It can arrive after the boss itself.
		boss.ChildAdded:Connect(function(child: Instance)
			if child.Name == ROOT_NAME then
				consider(boss)
			end
		end),
	}
	consider(boss)
end

local function destroy()
	for _, connection in connections do
		connection:Disconnect()
	end
	table.clear(connections)
	for boss in table.clone(watched) do
		unwatch(boss)
	end
	stop()
	sting:Destroy()
	gui:destroy()
end

table.insert(connections, CollectionService:GetInstanceAddedSignal(SkillConstants.BOSS_TAG):Connect(watch))
table.insert(connections, CollectionService:GetInstanceRemovedSignal(SkillConstants.BOSS_TAG):Connect(unwatch))
-- Arrived in an arena whose boss is dying.
table.insert(connections, player:GetAttributeChangedSignal(Arena.ID_ATTRIBUTE):Connect(considerAll))
for _, boss in CollectionService:GetTagged(SkillConstants.BOSS_TAG) do
	watch(boss)
end
script.Destroying:Connect(destroy)
