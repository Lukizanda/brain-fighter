--!strict

----------------------------------------------------------------------
-- StartHold
----------------------------------------------------------------------
-- Keeps a character on its mark until the round starts: it cannot walk,
-- jump or be pushed, and can still look around. RoundManager says when, for
-- a mode whose config has `holdsUntilStart`.
--
-- Holding is anchoring the root part, not a walk speed of 0: WalkSpeed
-- belongs to SkillEffects, and neither a jump nor a dash asks for it. This
-- module is the only writer of a player root's `Anchored`, and of
-- `Arena.START_HOLD_ATTRIBUTE`, which tells the client which way to look
-- and that a dash would go nowhere.
----------------------------------------------------------------------

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Arena = require(ReplicatedStorage.Shared.GameMode.Arena)
local GameModeConstants = require(ReplicatedStorage.Shared.GameMode.GameModeConstants)

local StartHold = {}

-- A pad places its player a little above itself; an anchored one would hang
-- there, so put the feet down first.
local function standOnGround(character: Model, root: BasePart, humanoid: Humanoid)
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = { character }
	params.RespectCanCollide = true
	local hit = workspace:Raycast(root.Position,
		-Vector3.yAxis * GameModeConstants.START_HOLD_GROUND_PROBE_STUDS, params)
	if not hit then
		return
	end
	local height = hit.Position.Y + humanoid.HipHeight + root.Size.Y / 2
	character:PivotTo(character:GetPivot() + Vector3.yAxis * (height - root.Position.Y))
end

function StartHold.isHeld(character: Model): boolean
	return character:GetAttribute(Arena.START_HOLD_ATTRIBUTE) ~= nil
end

function StartHold.hold(character: Model)
	local root = character:FindFirstChild("HumanoidRootPart")
	local humanoid = character:FindFirstChildOfClass("Humanoid")
	if not root or not root:IsA("BasePart") or not humanoid or StartHold.isHeld(character) then
		return
	end
	standOnGround(character, root, humanoid)
	root.AssemblyLinearVelocity = Vector3.zero
	root.Anchored = true
	character:SetAttribute(Arena.START_HOLD_ATTRIBUTE, root.CFrame.LookVector)
end

function StartHold.release(character: Model)
	if not StartHold.isHeld(character) then
		return
	end
	character:SetAttribute(Arena.START_HOLD_ATTRIBUTE, nil)
	local root = character:FindFirstChild("HumanoidRootPart")
	if not root or not root:IsA("BasePart") then
		return
	end
	root.Anchored = false
	-- Hand it straight back rather than wait for the engine to.
	local player = Players:GetPlayerFromCharacter(character)
	if player and root:CanSetNetworkOwnership() then
		root:SetNetworkOwner(player)
	end
end

return StartHold
