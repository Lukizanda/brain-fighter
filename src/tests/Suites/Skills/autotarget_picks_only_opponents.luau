--!strict

----------------------------------------------------------------------
-- autotarget_picks_only_opponents — which players a spell may lock
----------------------------------------------------------------------
-- Another player is a target only in the caster's own arena, and only when
-- that arena's mode allows PvP. Stand-in rigs are passed as the other
-- participants; a real second player needs a two-client check.
----------------------------------------------------------------------

local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Arena = require(ReplicatedStorage.Shared.GameMode.Arena)
local AutoTarget = require(ReplicatedStorage.Shared.Skills.AutoTarget)

-- Far above everything else, so no scene dummy or boss is in range.
local ORIGIN = Vector3.new(0, 900, 0)
local NEAR = Vector3.new(0, 0, 20)
local FAR = Vector3.new(30, 0, 30)
local WALL_SIZE = Vector3.new(12, 30, 2)

local DUEL = "AutoTargetDuel"
local OTHER_DUEL = "AutoTargetOtherDuel"
local BOT_DUEL = "AutoTargetBotDuel"

type Pick = { model: Model?, seen: boolean }

type Ctx = {
	made: { Instance },
	picks: { [string]: Pick },
	near: Model?,
	far: Model?,
}

local function makeSlot(ctx: Ctx, arenaId: string, mode: string)
	local slot = Instance.new("Model")
	slot.Name = arenaId
	slot:SetAttribute(Arena.ID_ATTRIBUTE, arenaId)
	slot:SetAttribute(Arena.MODE_ATTRIBUTE, mode)
	CollectionService:AddTag(slot, Arena.SLOT_TAG)
	slot.Parent = workspace
	table.insert(ctx.made, slot)
end

local function makePart(name: string, at: Vector3, size: Vector3): Part
	local part = Instance.new("Part")
	part.Name = name
	part.Anchored = true
	part.Size = size
	part.Position = at
	return part
end

local function makeRig(ctx: Ctx, name: string, at: Vector3): Model
	local model = Instance.new("Model")
	model.Name = name
	Instance.new("Humanoid").Parent = model
	local root = makePart("HumanoidRootPart", at, Vector3.new(2, 2, 1))
	root.CanCollide = false
	root.Parent = model
	model.PrimaryPart = root
	model.Parent = workspace
	table.insert(ctx.made, model)
	return model
end

return {
	name = "autotarget_picks_only_opponents",

	setup = function(ctx: Ctx)
		ctx.made = {}
		ctx.picks = {}
		makeSlot(ctx, DUEL, "PvPDuel")
		makeSlot(ctx, OTHER_DUEL, "PvPDuel")
		makeSlot(ctx, BOT_DUEL, "PvPBotDuel")
	end,

	run = function(ctx: Ctx)
		local caster = makeRig(ctx, "AutoTargetCaster", ORIGIN)
		local near = makeRig(ctx, "AutoTargetNear", ORIGIN + NEAR)
		local far = makeRig(ctx, "AutoTargetFar", ORIGIN + FAR)
		ctx.near, ctx.far = near, far

		local function pick(label: string, mine: string, nearIn: string, farIn: string?, sight: boolean)
			local others: { AutoTarget.Participant } = { { arenaId = nearIn, character = near } }
			if farIn then
				table.insert(others, { arenaId = farIn, character = far })
			end
			local model, seen = AutoTarget.find(caster, mine, others, sight)
			ctx.picks[label] = { model = model, seen = seen }
		end

		pick("opponent", DUEL, DUEL, nil, false)
		pick("teammate", Arena.DEFAULT_ID, Arena.DEFAULT_ID, nil, false)
		pick("hub", Arena.LOBBY_ID, Arena.LOBBY_ID, nil, false)
		pick("botDuel", BOT_DUEL, BOT_DUEL, nil, false)
		pick("otherArena", DUEL, OTHER_DUEL, nil, false)
		pick("pastOtherArena", DUEL, OTHER_DUEL, DUEL, false)

		-- A wall between the caster and the near rig only.
		local wall = makePart("AutoTargetWall", ORIGIN + NEAR / 2, WALL_SIZE)
		wall.Parent = workspace
		table.insert(ctx.made, wall)
		pick("visibleFarther", DUEL, DUEL, DUEL, true)
		pick("onlyHidden", DUEL, DUEL, nil, true)
		pick("noSightNeeded", DUEL, DUEL, DUEL, false)
	end,

	verify = function(ctx: Ctx): (boolean, string?)
		local expected: { [string]: { model: Model?, seen: boolean } } = {
			opponent = { model = ctx.near, seen = true },
			teammate = { model = nil, seen = false },
			hub = { model = nil, seen = false },
			botDuel = { model = nil, seen = false },
			otherArena = { model = nil, seen = false },
			pastOtherArena = { model = ctx.far, seen = true },
			visibleFarther = { model = ctx.far, seen = true },
			onlyHidden = { model = ctx.near, seen = false },
			noSightNeeded = { model = ctx.near, seen = true },
		}
		for label, want in expected do
			local got = ctx.picks[label]
			if not got then
				return false, label .. " did not run"
			end
			if got.model ~= want.model or got.seen ~= want.seen then
				return false, string.format("%s: picked %s seen=%s", label, tostring(got.model), tostring(got.seen))
			end
		end
		if Arena.slotModeOf(DUEL) ~= "PvPDuel" or Arena.slotModeOf(Arena.LOBBY_ID) ~= nil then
			return false, "slot mode lookup is wrong"
		end
		return true, "duel opponent picked; teammate, hub, bot-duel and other-arena players ignored"
	end,

	teardown = function(ctx: Ctx)
		for _, instance in ctx.made or {} do
			instance:Destroy()
		end
	end,
}
