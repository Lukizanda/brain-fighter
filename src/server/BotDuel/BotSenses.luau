--!strict

----------------------------------------------------------------------
-- BotSenses
----------------------------------------------------------------------
-- What the duel bot can see and may take. Reads the world, writes nothing.
-- It plans from blocks in its own arena that its head has a clear line to,
-- never a special block, never one in the human's home zones and never the
-- one nearest the human.
----------------------------------------------------------------------

local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Arena = require(ReplicatedStorage.Shared.GameMode.Arena)
local BlockShoot = require(ReplicatedStorage.Shared.BlockShoot)
local BotVocabulary = require(ReplicatedStorage.Shared.Playtest.BotVocabulary)
local LetterBlocks = require(ReplicatedStorage.Shared.LetterBlocks)
local WardConstants = require(ReplicatedStorage.Shared.BlockSpawner.WardConstants)

local BotDuelConstants = require(script.Parent.BotDuelConstants)

local BotSenses = {}

-- A ray through solid geometry only, so block volumes and triggers never
-- count as cover.
local function sightParams(ignore: { Instance }): RaycastParams
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = ignore
	params.RespectCanCollide = true
	return params
end

-- Is there nothing solid between `from` and `to`, apart from `ignore`?
function BotSenses.hasLine(from: Vector3, to: Vector3, ignore: { Instance }): boolean
	return workspace:Raycast(from, to - from, sightParams(ignore)) == nil
end

function BotSenses.canSeeBlock(eye: Vector3, rig: Model, block: Model): boolean
	local position = block:GetPivot().Position
	if (position - eye).Magnitude > BlockShoot.MAX_RAYCAST_DISTANCE then
		return false
	end
	local hit = workspace:Raycast(eye, position - eye, sightParams({ rig }))
	return hit == nil or hit.Instance:IsDescendantOf(block)
end

-- Spores, ward letters and key letters belong to the boss fight's rules.
function BotSenses.isSpecial(block: Model): boolean
	return BlockShoot.isSpore(block)
		or block:GetAttribute(WardConstants.ATTRIBUTE) == true
		or BlockShoot.reachOf(block) ~= nil
end

function BotSenses.isInHumanHome(frame: CFrame, position: Vector3): boolean
	local offset = frame:PointToObjectSpace(position)
	local half = BotDuelConstants.HUMAN_HOME_HALF_SIZE
	for _, centre in BotDuelConstants.HUMAN_HOME_ZONES do
		if math.abs(offset.X - centre.X) <= half.X and math.abs(offset.Z - centre.Z) <= half.Z then
			return true
		end
	end
	return false
end

local function blocksOf(arenaId: string): { Model }
	local blocks: { Model } = {}
	for _, instance in CollectionService:GetTagged(LetterBlocks.TAG) do
		if instance:IsA("Model") and instance:IsDescendantOf(workspace) and Arena.idOf(instance) == arenaId then
			table.insert(blocks, instance)
		end
	end
	return blocks
end

-- The arena's block nearest the human: theirs by right.
function BotSenses.nearestBlock(arenaId: string, position: Vector3?): Model?
	if not position then
		return nil
	end
	local nearest: Model? = nil
	local nearestDistance = math.huge
	for _, block in blocksOf(arenaId) do
		local distance = (block:GetPivot().Position - position).Magnitude
		if distance < nearestDistance then
			nearest, nearestDistance = block, distance
		end
	end
	return nearest
end

-- Whether the bot may want this block at all, seen or not.
function BotSenses.mayTake(frame: CFrame, block: Model, humansBlock: Model?): boolean
	return block ~= humansBlock
		and not BotSenses.isSpecial(block)
		and not BotSenses.isInHumanHome(frame, block:GetPivot().Position)
end

-- The blocks a word may be planned from, in BotVocabulary's shape.
function BotSenses.visibleBlocks(
	rig: Model,
	eye: Vector3,
	arenaId: string,
	frame: CFrame,
	humanPosition: Vector3?
): { BotVocabulary.Visible }
	local humans = BotSenses.nearestBlock(arenaId, humanPosition)
	local visible: { BotVocabulary.Visible } = {}
	for _, block in blocksOf(arenaId) do
		if BotSenses.mayTake(frame, block, humans) and BotSenses.canSeeBlock(eye, rig, block) then
			local letter, color = BlockShoot.readBlock(block)
			if letter and color then
				table.insert(visible, { model = block, letter = letter:upper(), color = color })
			end
		end
	end
	return visible
end

return BotSenses
