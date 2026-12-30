--!strict

----------------------------------------------------------------------
-- wall_cover_per_arena
----------------------------------------------------------------------
-- Cover authored in an arena template: the template's own piece is never
-- registered; breaking one arena's piece leaves another clone's alone; and an
-- arena closed while its cover waits to return leaves nothing that comes
-- back.
----------------------------------------------------------------------

local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")
local ServerStorage = game:GetService("ServerStorage")

local Arena = require(ReplicatedStorage.Shared.GameMode.Arena)
local C = require(ReplicatedStorage.Shared.Arena.BreakableWallConstants)
local GameModes = require(ReplicatedStorage.Shared.GameMode.Modes)
local arenaTemplateFixture = require(ServerStorage.Tests.Helpers.arenaTemplateFixture)
local breakableWallFixture = require(ServerStorage.Tests.Helpers.breakableWallFixture)
local ArenaInstancer = require(ServerScriptService.Server.Arena.ArenaInstancer)
local ArenaTemplate = require(ServerScriptService.Server.Arena.ArenaTemplate)

local COVER_NAME = "TestCover"
local OTHER_ARENA = "BreakableWallTestOtherClone"
local OTHER_PIVOT = CFrame.new(0, 4000, 1000)
local MAX_HEALTH = 2
local REGEN_SEC = 0.5
local COVER_SIZE = Vector3.new(4, 8, 12)
local COVER_POSITION = Vector3.new(-10, 5, 10)

local function addCover(template: Model)
	local cover = Instance.new("Part")
	cover.Name = COVER_NAME
	cover.Anchored = true
	cover.Size = COVER_SIZE
	cover.Position = COVER_POSITION
	cover:SetAttribute(Arena.ID_ATTRIBUTE, arenaTemplateFixture.SENTINEL)
	cover:SetAttribute(C.Authored.SpellDamage, true)
	cover:SetAttribute(C.Authored.MaxHealth, MAX_HEALTH)
	cover:SetAttribute(C.Authored.RegenSec, REGEN_SEC)
	CollectionService:AddTag(cover, C.TAG)
	cover.Parent = template
end

return {
	name = "wall_cover_per_arena",

	setup = function(ctx: any)
		ctx.bwFixture = breakableWallFixture.new(OTHER_ARENA)
		ctx.template = arenaTemplateFixture.build()
		addCover(ctx.template)
	end,

	run = function(ctx: any)
		local fixture = ctx.bwFixture :: breakableWallFixture.Fixture
		local template = ctx.template :: Model
		local mode = GameModes.find(arenaTemplateFixture.MODE_KEY)
		local arenaId = if ctx.player and mode then ArenaInstancer.open(mode, ctx.player, template) else nil
		if not arenaId then
			ctx.failure = "no player on the server, or open refused (see the log)"
			return
		end
		ctx.arenaId = arenaId
		local mine = (ArenaInstancer.modelOf(arenaId) :: Model):FindFirstChild(COVER_NAME) :: BasePart

		local clone = template:Clone()
		-- Not an arena anyone plays in: only its cover matters here.
		CollectionService:RemoveTag(clone, Arena.SLOT_TAG)
		ArenaTemplate.stamp(clone, OTHER_ARENA)
		clone:PivotTo(OTHER_PIVOT)
		clone.Parent = fixture.folder
		local other = clone:FindFirstChild(COVER_NAME) :: BasePart
		fixture:settle()

		local authored = template:FindFirstChild(COVER_NAME) :: BasePart
		if fixture:stateOf(authored) ~= nil then
			ctx.failure = "the template's own cover was registered"
			return
		end

		local duelist = fixture:duelist(arenaId)
		fixture:shots(other, "Fireball", duelist, 1)
		if fixture:stateOf(other) ~= C.State.Intact then
			ctx.failure = "a caster of one arena damaged another's cover"
			return
		end
		fixture:shots(mine, "Fireball", duelist, 1)
		if fixture:stateOf(mine) ~= C.State.Broken or fixture:stateOf(other) ~= C.State.Intact then
			ctx.failure = string.format("mine=%s other=%s, expected broken/intact",
				tostring(fixture:stateOf(mine)), tostring(fixture:stateOf(other)))
			return
		end

		ArenaInstancer.close(arenaId, "test")
		task.wait(REGEN_SEC + C.REGEN_RETRY_SEC)
		if mine:IsDescendantOf(game) or fixture:stateOf(mine) ~= C.State.Broken or mine.CanCollide then
			ctx.failure = "cover of a closed arena came back"
		end
	end,

	verify = function(ctx: any): (boolean, string?)
		return ctx.failure == nil, ctx.failure
	end,

	teardown = function(ctx: any)
		if ctx.arenaId then
			ArenaInstancer.close(ctx.arenaId, "test teardown")
		end
		if ctx.template then
			ctx.template:Destroy()
		end
		if ctx.bwFixture then
			ctx.bwFixture:destroy()
		end
	end,
}
