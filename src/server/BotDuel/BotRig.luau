--!strict

----------------------------------------------------------------------
-- BotRig
----------------------------------------------------------------------
-- The duel bot's body: an R15 rig built at runtime from a plain
-- HumanoidDescription (nothing to sync), where it stands, and its
-- locomotion clips. `BotDuelService` decides when one exists.
--
-- The joints are whatever the engine builds (AnimationConstraint); only
-- welded cosmetic parts are added, and no joint is edited.
----------------------------------------------------------------------

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Arena = require(ReplicatedStorage.Shared.GameMode.Arena)
local BotDuelTags = require(ReplicatedStorage.Shared.BotDuel.BotDuelTags)
local Combatant = require(ReplicatedStorage.Shared.GameMode.Combatant)
local Logger = require(ReplicatedStorage.Shared.Core.Logger)
local NPCConstants = require(ReplicatedStorage.Shared.NPC.NPCConstants)
local SkillConstants = require(ReplicatedStorage.Shared.Skills.SkillConstants)

local BotDuelConstants = require(script.Parent.BotDuelConstants)

local log = Logger.new("BotRig")

-- Marks the welded parts that glow while the bot is alive.
local GLOW_ATTRIBUTE = "BotGlow"

export type Body = {
	model: Model,
	humanoid: Humanoid,
	root: BasePart,
	connections: { RBXScriptConnection },
}

local BotRig = {}

local template: Model? = nil

----------------------------------------------------------------------
-- Template
----------------------------------------------------------------------

local function weldCosmetic(head: BasePart, name: string, size: Vector3, offset: CFrame, parent: Model): Part
	local part = Instance.new("Part")
	part.Name = name
	part.Size = size
	part.CFrame = head.CFrame * offset
	part.CanCollide = false
	-- Off so a projectile's sweep and a player's taps see only the body.
	part.CanQuery = false
	part.CanTouch = false
	part.Massless = true

	local weld = Instance.new("WeldConstraint")
	weld.Part0 = head
	weld.Part1 = part
	weld.Parent = part
	part.Parent = parent
	return part
end

local function addGlow(part: Part)
	part.Material = Enum.Material.Neon
	part.Color = BotDuelConstants.GLOW_COLOR
	part:SetAttribute(GLOW_ATTRIBUTE, true)
end

local function dressAsRobot(model: Model)
	local head = model:FindFirstChild("Head")
	if not head or not head:IsA("BasePart") then
		log:warn("Bot rig has no Head — no visor or antenna")
		return
	end

	local size = head.Size
	local visor = weldCosmetic(head, "Visor", Vector3.new(
		size.X * BotDuelConstants.VISOR_WIDTH_SCALE,
		size.Y * BotDuelConstants.VISOR_HEIGHT_SCALE,
		BotDuelConstants.VISOR_DEPTH_STUDS
	), CFrame.new(0, 0, -size.Z / 2), model)
	addGlow(visor)

	local stemSize = BotDuelConstants.ANTENNA_STEM_SIZE
	local stem = weldCosmetic(head, "AntennaStem", stemSize, CFrame.new(0, (size.Y + stemSize.Y) / 2, 0), model)
	stem.Color = BotDuelConstants.LIMB_COLOR
	stem.Material = Enum.Material.Metal

	local diameter = BotDuelConstants.ANTENNA_BULB_DIAMETER_STUDS
	local bulb = weldCosmetic(head, "AntennaBulb", Vector3.one * diameter,
		CFrame.new(0, size.Y / 2 + stemSize.Y + diameter / 2, 0), model)
	bulb.Shape = Enum.PartType.Ball
	addGlow(bulb)
end

local function buildTemplate(): Model
	local description = Instance.new("HumanoidDescription")
	description.HeadColor = BotDuelConstants.BODY_COLOR
	description.TorsoColor = BotDuelConstants.BODY_COLOR
	description.LeftArmColor = BotDuelConstants.LIMB_COLOR
	description.RightArmColor = BotDuelConstants.LIMB_COLOR
	description.LeftLegColor = BotDuelConstants.LIMB_COLOR
	description.RightLegColor = BotDuelConstants.LIMB_COLOR

	local model = Players:CreateHumanoidModelFromDescriptionAsync(description, Enum.HumanoidRigType.R15)
	description:Destroy()

	-- The rig arrives with character scripts; the server animates it.
	for _, child in model:GetDescendants() do
		if child:IsA("LuaSourceContainer") then
			child:Destroy()
		end
	end
	dressAsRobot(model)
	return model
end

local builder: () -> Model = buildTemplate

-- Test seam: replaces what builds the template; nil restores the real one.
function BotRig.setBuilder(replacement: (() -> Model)?)
	builder = replacement or buildTemplate
end

-- Builds the template on first use. YIELDS then; returns nil if the engine
-- could not build a rig, and the next call tries again.
function BotRig.loadTemplate(): Model?
	if template then
		return template
	end
	local ok, built = pcall(builder)
	if not ok then
		log:warnThrottled("build", BotDuelConstants.BUILD_WARN_INTERVAL_SEC,
			"Could not build the bot rig: " .. tostring(built))
		return nil
	end
	-- Another caller may have finished while this one was yielding.
	if template then
		(built :: Model):Destroy()
	else
		template = built :: Model
	end
	return template
end

function BotRig.destroyTemplate()
	if template then
		template:Destroy()
		template = nil
	end
end

----------------------------------------------------------------------
-- Spawn point
----------------------------------------------------------------------

local function padsOf(tag: string, arenaId: string): { BasePart }
	local pads: { BasePart } = {}
	for _, instance in CollectionService:GetTagged(tag) do
		if instance:IsA("BasePart") and instance:IsDescendantOf(workspace) and Arena.idOf(instance) == arenaId then
			table.insert(pads, instance)
		end
	end
	return pads
end

-- The arena's bot pad; failing that, its duel pad farthest from `avoid`
-- (the human). The second value is true for the fallback. Nil when the
-- arena has neither.
function BotRig.findSpawnPad(arenaId: string, avoid: Vector3?): (BasePart?, boolean)
	local own = padsOf(Arena.SpawnTags.BotDuel, arenaId)
	if own[1] then
		return own[1], false
	end

	local best: BasePart? = nil
	local bestDistance = -1
	for _, pad in padsOf(Arena.SpawnTags.PvPArena, arenaId) do
		local distance = if avoid then (pad.Position - avoid).Magnitude else 0
		if distance > bestDistance then
			best, bestDistance = pad, distance
		end
	end
	return best, true
end

----------------------------------------------------------------------
-- Body
----------------------------------------------------------------------

local function loadTrack(animator: Animator, animationId: string, priority: Enum.AnimationPriority): AnimationTrack?
	local animation = Instance.new("Animation")
	animation.AnimationId = animationId
	local ok, track = pcall(function()
		return animator:LoadAnimation(animation)
	end)
	if not ok then
		log:warn(string.format("Failed to load bot animation %s: %s", animationId, tostring(track)))
		return nil
	end
	local loaded = track :: AnimationTrack
	loaded.Looped = true
	loaded.Priority = priority
	return loaded
end

local function animate(body: Body)
	local animator = body.humanoid:FindFirstChildOfClass("Animator")
	if not animator then
		animator = Instance.new("Animator")
		animator.Parent = body.humanoid
	end
	local idle = loadTrack(animator :: Animator, BotDuelConstants.IDLE_ANIMATION_ID, Enum.AnimationPriority.Idle)
	local walk = loadTrack(animator :: Animator, BotDuelConstants.WALK_ANIMATION_ID, Enum.AnimationPriority.Movement)
	local fade = BotDuelConstants.ANIMATION_FADE_SEC

	if idle then
		idle:Play(fade)
	end
	table.insert(body.connections, body.humanoid.Running:Connect(function(speed: number)
		if not walk then
			return
		end
		local moving = speed > BotDuelConstants.WALK_ANIMATION_MIN_SPEED
		if moving and not walk.IsPlaying then
			walk:Play(fade)
		elseif not moving and walk.IsPlaying then
			walk:Stop(fade)
		end
	end))
end

-- A new rig for `combatant`, standing on `pad`, parented to the workspace.
-- `prepare` runs before it is parented, so nothing sees it without whatever
-- that sets. The caller owns `combatant.Character`.
function BotRig.spawn(
	source: Model,
	combatant: Combatant.Combatant,
	arenaId: string,
	pad: BasePart,
	prepare: ((model: Model) -> ())?
): Body?
	local model = source:Clone()
	local humanoid = model:FindFirstChildOfClass("Humanoid")
	local root = model:FindFirstChild("HumanoidRootPart")
	if not humanoid or not root or not root:IsA("BasePart") then
		log:warn("Bot rig template has no Humanoid or HumanoidRootPart")
		model:Destroy()
		return nil
	end

	model.Name = combatant.Name
	model.PrimaryPart = root
	-- The whole rig streams in at once, so a nameplate never waits on a Head.
	model.ModelStreamingMode = Enum.ModelStreamingMode.Atomic

	humanoid.DisplayName = combatant.Name
	-- The client nameplate is the only readout.
	humanoid.DisplayDistanceType = Enum.HumanoidDisplayDistanceType.None
	humanoid.BreakJointsOnDeath = false
	humanoid.MaxHealth = BotDuelConstants.MAX_HEALTH
	humanoid.Health = BotDuelConstants.MAX_HEALTH
	humanoid.WalkSpeed = BotDuelConstants.WALK_SPEED

	model:SetAttribute(Arena.ID_ATTRIBUTE, arenaId)
	model:SetAttribute(BotDuelTags.ACTOR_ID_ATTRIBUTE, combatant.UserId)
	model:SetAttribute(BotDuelTags.NAMEPLATE_LABEL_ATTRIBUTE, combatant.Name)
	-- What a thawing freeze puts WalkSpeed back to.
	model:SetAttribute(SkillConstants.BASE_WALK_SPEED_ATTRIBUTE, BotDuelConstants.WALK_SPEED)
	CollectionService:AddTag(model, BotDuelTags.RIG_TAG)
	CollectionService:AddTag(model, NPCConstants.TAG_NPC)

	local height = pad.Size.Y / 2 + humanoid.HipHeight + root.Size.Y / 2 + BotDuelConstants.SPAWN_CLEARANCE_STUDS
	local position = pad.Position + Vector3.yAxis * height
	local look = pad.CFrame.LookVector * Vector3.new(1, 0, 1)
	model:PivotTo(if look.Magnitude > 0
		then CFrame.lookAt(position, position + look.Unit)
		else CFrame.new(position))

	if prepare then
		prepare(model)
	end
	model.Parent = workspace
	root:SetNetworkOwner(nil)

	local body: Body = { model = model, humanoid = humanoid, root = root, connections = {} }
	animate(body)
	return body
end

-- Turns the glow off on a destroyed bot, the visible half of its death.
function BotRig.powerDown(body: Body)
	for _, part in body.model:GetDescendants() do
		if part:IsA("BasePart") and part:GetAttribute(GLOW_ATTRIBUTE) then
			part.Material = Enum.Material.Metal
			part.Color = BotDuelConstants.POWERED_DOWN_COLOR
		end
	end
end

function BotRig.destroy(body: Body)
	for _, connection in body.connections do
		connection:Disconnect()
	end
	table.clear(body.connections)
	body.model:Destroy()
end

return BotRig
