--!strict

----------------------------------------------------------------------
-- keyreach_range_check — a key letter has no tap limit; one with a reach of its own is refused beyond it; ordinary blocks keep the general limit
----------------------------------------------------------------------
-- Drives BlockShootValidation.checkRange directly with a stand-in character
-- (a Model with a HumanoidRootPart) and stand-in blocks (a Model with one
-- part), as the other Hardening tests do. A block carrying a pop reach
-- (KeyConstants.POP_REACH_ATTRIBUTE) is accepted inside the reach, accepted
-- inside the reach plus the server's tolerance, and refused beyond it; a
-- block without one is accepted at the same distances.
-- A key letter (KeyConstants.KEY_LETTER_ATTRIBUTE) with no reach is accepted
-- beyond the server's general bound, where an ordinary block is refused; in
-- another arena it is still refused (checkArena). The client's rule
-- (BlockShoot.maxTapDistanceFor) answers the same way.
----------------------------------------------------------------------

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")

local BlockShoot = require(ReplicatedStorage.Shared.BlockShoot)
local Arena = require(ReplicatedStorage.Shared.GameMode.Arena)
local KeyConstants = require(ReplicatedStorage.Shared.BlockSpawner.KeyConstants)
local BlockShootConstants = require(ServerScriptService.Server.BlockShoot.BlockShootConstants)
local BlockShootValidation = require(ServerScriptService.Server.BlockShoot.BlockShootValidation)

local ORIGIN = Vector3.new(0, 6200, 0)
local REACH_STUDS = 40
local INSIDE_STUDS = 30
local BEYOND_MARGIN_STUDS = 2
local FAR_STUDS = BlockShootConstants.MAX_CONSUME_DISTANCE_STUDS + 100
local ARENA_ID = "KeyReachArena"
local OTHER_ARENA_ID = "KeyReachOtherArena"

local function standIn(name: string, position: Vector3, partName: string): Model
	local model = Instance.new("Model")
	model.Name = name
	local part = Instance.new("Part")
	part.Name = partName
	part.Anchored = true
	part.Size = Vector3.one
	part.Position = position
	part.Parent = model
	model.PrimaryPart = part
	return model
end

return {
	name = "keyreach_range_check",

	run = function(ctx: any)
		local folder = Instance.new("Folder")
		folder.Name = "KeyReachTestFixture"
		folder.Parent = workspace
		ctx.folder = folder

		local character = standIn("KeyReachCharacter", ORIGIN, "HumanoidRootPart")
		character.Parent = folder
		local tolerance = BlockShootConstants.OWN_REACH_TOLERANCE_STUDS
		local function blockAt(distance: number, reach: number?): Model
			local block = standIn("KeyReachBlock", ORIGIN + Vector3.new(distance, 0, 0), "Body")
			if reach then
				block:SetAttribute(KeyConstants.POP_REACH_ATTRIBUTE, reach)
			end
			block.Parent = folder
			return block
		end

		ctx.inside = BlockShootValidation.checkRange(character, blockAt(INSIDE_STUDS, REACH_STUDS))
		ctx.inTolerance = BlockShootValidation.checkRange(character, blockAt(REACH_STUDS + tolerance / 2, REACH_STUDS))
		local beyondOk, beyondReason = BlockShootValidation.checkRange(
			character, blockAt(REACH_STUDS + tolerance + BEYOND_MARGIN_STUDS, REACH_STUDS)
		)
		ctx.beyond = beyondOk
		ctx.beyondReason = beyondReason
		ctx.plainFar = BlockShootValidation.checkRange(character, blockAt(REACH_STUDS + tolerance + BEYOND_MARGIN_STUDS, nil))

		local function keyLetterAt(distance: number, reach: number?): Model
			local block = blockAt(distance, reach)
			block:SetAttribute(KeyConstants.KEY_LETTER_ATTRIBUTE, true)
			block:SetAttribute(Arena.ID_ATTRIBUTE, ARENA_ID)
			return block
		end
		local farKey = keyLetterAt(FAR_STUDS, nil)
		local farPlain = blockAt(FAR_STUDS, nil)
		ctx.farKey = BlockShootValidation.checkRange(character, farKey)
		ctx.farPlain = BlockShootValidation.checkRange(character, farPlain)
		ctx.farKeyReach = BlockShootValidation.checkRange(character, keyLetterAt(FAR_STUDS, REACH_STUDS))
		ctx.ownArena = BlockShootValidation.checkArena(ARENA_ID, farKey)
		ctx.otherArena = BlockShootValidation.checkArena(OTHER_ARENA_ID, farKey)
		ctx.keyLimit = BlockShoot.maxTapDistanceFor(farKey)
		ctx.plainLimit = BlockShoot.maxTapDistanceFor(farPlain)
		ctx.done = true
	end,

	verify = function(ctx: any): (boolean, string?)
		if not ctx.done then
			return false, "the test did not finish"
		end
		if not ctx.inside then
			return false, "a key letter inside its reach was refused"
		end
		if not ctx.inTolerance then
			return false, "a key letter inside the reach plus the tolerance was refused"
		end
		if ctx.beyond or type(ctx.beyondReason) ~= "string" then
			return false, "a key letter beyond its reach was accepted"
		end
		if not ctx.plainFar then
			return false, "an ordinary block was refused at a distance only a key letter's reach forbids"
		end
		if not ctx.farKey then
			return false, "a key letter was refused beyond the general bound"
		end
		if ctx.farPlain then
			return false, "an ordinary block was accepted beyond the general bound"
		end
		if ctx.farKeyReach then
			return false, "a key letter with a reach of its own was accepted beyond it"
		end
		if not ctx.ownArena or ctx.otherArena then
			return false, "the arena check did not hold for a key letter"
		end
		if ctx.keyLimit ~= math.huge or ctx.plainLimit ~= BlockShoot.MAX_RAYCAST_DISTANCE then
			return false, "the shared tap limit is wrong for a key letter or an ordinary block"
		end
		return true, nil
	end,

	teardown = function(ctx: any)
		if ctx.folder then
			ctx.folder:Destroy()
		end
	end,
}
