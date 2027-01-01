--!strict

----------------------------------------------------------------------
-- BossEntrance
----------------------------------------------------------------------
-- What a boss's entrance does to the world: the sleeping boss and the tell on
-- its BossPoint. BossService decides when; clients draw all of it
-- (BossPoses/Ceremony the body, BossIntro the story).
----------------------------------------------------------------------

local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Arena = require(ReplicatedStorage.Shared.GameMode.Arena)
local BossConstants = require(ReplicatedStorage.Shared.Boss.BossConstants)
local BossTypes = require(ReplicatedStorage.Shared.Boss.BossTypes)
local C = require(ReplicatedStorage.Shared.Boss.BossEntranceConstants)
local Protection = require(ReplicatedStorage.Shared.Health.Protection)

local LEVEL = Vector3.new(1, 0, 1)
local FLOOR_PROBE_STUDS = 12

local BossEntrance = {}

-- The boss types each player has watched wake up since joining this server.
local seen: { [Player]: { [string]: true } } = setmetatable({}, { __mode = "k" }) :: any

-- How long this entrance runs, and whether it is the short one: only when
-- nobody watching would miss the story.
function BossEntrance.lengthFor(typeSpec: BossTypes.BossTypeSpec, audience: { Player }): (number, boolean)
	local full = typeSpec.entranceDelaySec or 0
	local short = typeSpec.entranceRepeatSec
	if not short or #audience == 0 then
		return full, false
	end
	for _, player in audience do
		local types = seen[player]
		if not types or not types[typeSpec.name] then
			return full, false
		end
	end
	return short, true
end

function BossEntrance.markSeen(typeSpec: BossTypes.BossTypeSpec, audience: { Player })
	for _, player in audience do
		local types = seen[player] or {}
		types[typeSpec.name] = true
		seen[player] = types
	end
end

-- The top of the BossPoint, where the boss stands.
function BossEntrance.groundPoint(bossPoint: BasePart): Vector3
	return bossPoint.Position + Vector3.yAxis * bossPoint.Size.Y / 2
end

-- Level, toward the middle of the arena's opening pads; the BossPoint's own
-- front where none are authored.
local function facingFor(bossPoint: BasePart): Vector3
	local arenaId = Arena.idOf(bossPoint)
	local sum, count = Vector3.zero, 0
	for _, pad in CollectionService:GetTagged(Arena.SpawnTags.BossOpening) do
		if pad:IsA("BasePart") and pad:IsDescendantOf(workspace) and Arena.idOf(pad) == arenaId then
			sum += pad.Position - bossPoint.Position
			count += 1
		end
	end
	local toward = if count > 0 then sum * LEVEL else bossPoint.CFrame.LookVector * LEVEL
	return if toward.Magnitude > 0 then toward.Unit else -Vector3.zAxis
end

-- The floor under the point, which hangs a little above it.
local function floorHeight(bossPoint: BasePart, boss: Model): number
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = { boss }
	params.RespectCanCollide = true
	local top = BossEntrance.groundPoint(bossPoint)
	local hit = workspace:Raycast(top + Vector3.yAxis, -Vector3.yAxis * FLOOR_PROBE_STUDS, params)
	return if hit then hit.Position.Y else top.Y
end

local function setLabelShown(boss: Model, shown: boolean)
	local label = boss:FindFirstChild(BossConstants.LABEL_NAME, true)
	if label and label:IsA("BillboardGui") then
		label.Enabled = shown
	end
end

-- Seats the boss at its point, asleep: it faces the players, cannot be moved
-- or hurt, and wakes in time for the entrance to end at `endsAt`.
function BossEntrance.layDown(boss: Model, bossPoint: BasePart, endsAt: number)
	local root = boss:FindFirstChild("HumanoidRootPart")
	local humanoid = boss:FindFirstChildOfClass("Humanoid")
	boss:SetAttribute(C.AWAKE_AT_ATTRIBUTE, endsAt - C.AWAKE_BEFORE_END_SEC)
	Protection.grant(boss, endsAt - workspace:GetServerTimeNow())
	setLabelShown(boss, false)
	if root and root:IsA("BasePart") and humanoid then
		local standing = Vector3.new(
			bossPoint.Position.X,
			floorHeight(bossPoint, boss) + humanoid.HipHeight + root.Size.Y / 2,
			bossPoint.Position.Z
		)
		boss:PivotTo(CFrame.lookAlong(standing, facingFor(bossPoint)) * root.CFrame:ToObjectSpace(boss:GetPivot()))
		root.Anchored = true
	end
end

-- The entrance was skipped: it is up as if it had run its time.
function BossEntrance.wakeNow(boss: Model)
	boss:SetAttribute(C.AWAKE_AT_ATTRIBUTE, workspace:GetServerTimeNow() - C.AWAKE_BEFORE_END_SEC)
end

-- Awake and fair game, though still in its place.
function BossEntrance.getUp(boss: Model)
	Protection.clear(boss)
	setLabelShown(boss, true)
end

-- Free to move. Only as its tick begins: a boss nothing drives sags to the
-- floor (seen 2027-01-01).
function BossEntrance.letGo(boss: Model)
	local root = boss:FindFirstChild("HumanoidRootPart")
	if root and root:IsA("BasePart") then
		root.Anchored = false
	end
end

function BossEntrance.showTell(bossPoint: BasePart, endsAt: number, isRepeat: boolean)
	-- Attributes before the tag: a client reads them the moment it arrives.
	bossPoint:SetAttribute(C.ENDS_AT_ATTRIBUTE, endsAt)
	bossPoint:SetAttribute(C.REPEAT_ATTRIBUTE, isRepeat)
	CollectionService:AddTag(bossPoint, C.TAG)
end

-- Safe to call when no tell is up.
function BossEntrance.clearTell(bossPoint: BasePart)
	CollectionService:RemoveTag(bossPoint, C.TAG)
	bossPoint:SetAttribute(C.ENDS_AT_ATTRIBUTE, nil)
	bossPoint:SetAttribute(C.REPEAT_ATTRIBUTE, nil)
end

return BossEntrance
