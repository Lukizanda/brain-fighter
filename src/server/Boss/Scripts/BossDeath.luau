--!strict

----------------------------------------------------------------------
-- BossDeath
----------------------------------------------------------------------
-- What a boss's death does to the world: the corpse stays put, the players in
-- the fight are held and cannot be hurt while they watch. BossService decides
-- what happens next; clients draw all of it (BossPoses/Ceremony the body,
-- BossDeathScene the camera).
--
-- Only a boss with an animated body has a death worth watching; any other just
-- falls down and nobody waits.
----------------------------------------------------------------------

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")

local BossConstants = require(ReplicatedStorage.Shared.Boss.BossConstants)
local BossLocator = require(ReplicatedStorage.Shared.Boss.BossLocator)
local BrainBody = require(ReplicatedStorage.Shared.Boss.BrainBody)
local C = require(ReplicatedStorage.Shared.Boss.BossDeathConstants)
local Protection = require(ReplicatedStorage.Shared.Health.Protection)
local SessionRegistry = require(ServerScriptService.Server.GameMode.Scripts.SessionRegistry)

local SkipBallot = require(script.Parent.SkipBallot)

local BossDeath = {}

function BossDeath.hasFinale(boss: Model): boolean
	return boss:GetAttribute(BrainBody.BODY_ATTRIBUTE) == BrainBody.BODY_NAME
end

-- How long the corpse stays in the workspace.
function BossDeath.corpseSec(boss: Model): number
	return if BossDeath.hasFinale(boss) then C.CORPSE_SEC else C.PLAIN_CORPSE_SEC
end

-- The wait for the next boss, in an arena that gets one without a round.
function BossDeath.respawnDelaySec(boss: Model, configuredSec: number): number
	return if BossDeath.hasFinale(boss) then math.max(configuredSec, C.END_SEC + C.RESPAWN_MARGIN_SEC) else configuredSec
end

-- A boss nothing drives sags to the floor, and the camera is on it.
local function pin(boss: Model)
	local root = boss:FindFirstChild("HumanoidRootPart")
	if root and root:IsA("BasePart") then
		root.AssemblyLinearVelocity = Vector3.zero
		root.AssemblyAngularVelocity = Vector3.zero
		root.Anchored = true
	end
end

-- Call as the boss dies, once.
function BossDeath.begin(boss: Model, arenaId: string)
	if not BossDeath.hasFinale(boss) then
		return
	end
	pin(boss)
	local label = boss:FindFirstChild(BossConstants.LABEL_NAME, true)
	if label and label:IsA("BillboardGui") then
		label.Enabled = false
	end
	boss:SetAttribute(C.DIED_AT_ATTRIBUTE, workspace:GetServerTimeNow())

	local session = SessionRegistry.forArena(arenaId)
	if not session then
		return
	end
	-- The boss's own attacks went with its controller; this is for what is
	-- still in the air.
	for _, player in session:getPlayers() do
		if player.Character then
			Protection.grant(player.Character, C.END_SEC)
		end
	end
	task.delay(C.HOLD_AFTER_SEC, function()
		local leftSec = C.END_SEC - C.HOLD_AFTER_SEC
		session:holdFor(leftSec)
		local point = BossLocator.pointFor(arenaId)
		if point then
			SkipBallot.open(arenaId, point, leftSec, function()
				session:endHold()
				session:shortenIntermission(C.SKIPPED_CARD_SEC)
			end)
		end
	end)
end

return BossDeath
