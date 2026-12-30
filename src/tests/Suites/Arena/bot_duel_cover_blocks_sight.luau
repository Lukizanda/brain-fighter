--!strict

----------------------------------------------------------------------
-- bot_duel_cover_blocks_sight — the authored bot duel cover
----------------------------------------------------------------------
-- Every `Cover` box of the place's bot duel template stops an instant spell,
-- whatever its art pass did to the box. Checked with the real sight rule on
-- a copy of each box, with a rig on either side of its thin axis. Without
-- the template it is skipped.
----------------------------------------------------------------------

local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")
local ServerStorage = game:GetService("ServerStorage")

local BreakableWallConstants = require(ReplicatedStorage.Shared.Arena.BreakableWallConstants)
local LineOfSight = require(ReplicatedStorage.Shared.Skills.LineOfSight)
local PvPBotDuel = require(ReplicatedStorage.Shared.GameMode.Modes.PvPBotDuel)
local TestConstants = require(ReplicatedStorage.TestHarness.TestConstants)
local breakableWallFixture = require(ServerStorage.Tests.Helpers.breakableWallFixture)
local ArenaInstancer = require(ServerScriptService.Server.Arena.ArenaInstancer)

local TEST_ARENA = "BotDuelCoverSightTest"
local COVER_FOLDER = "Cover"
local TEST_POSITION = Vector3.new(0, 4000, 2000)
local GAP_STUDS = 6

return {
	name = "bot_duel_cover_blocks_sight",

	setup = function(ctx: any)
		ctx.bwFixture = breakableWallFixture.new(TEST_ARENA)
	end,

	run = function(ctx: any)
		local fixture = ctx.bwFixture :: breakableWallFixture.Fixture
		local template = ArenaInstancer.findTemplate((PvPBotDuel :: any).getConfig().arenaTemplate)
		local folder = template and template:FindFirstChild(COVER_FOLDER)
		if not folder then
			ctx.skipped = true
			return
		end

		ctx.checked = 0
		ctx.open = {} :: { string }
		for _, authored in folder:GetChildren() do
			if not authored:IsA("BasePart") then
				continue
			end
			local box = authored:Clone()
			-- Only the box matters here, not the breaking.
			CollectionService:RemoveTag(box, BreakableWallConstants.TAG)
			box.CFrame = CFrame.new(TEST_POSITION)
			box.Parent = fixture.folder
			local alongX = box.Size.X > box.Size.Z
			local out = if alongX
				then Vector3.zAxis * (box.Size.Z / 2 + GAP_STUDS)
				else Vector3.xAxis * (box.Size.X / 2 + GAP_STUDS)
			local a = fixture:character(TEST_POSITION - out)
			local b = fixture:character(TEST_POSITION + out)
			if LineOfSight.canSee(a, b) or LineOfSight.canSee(b, a) then
				table.insert(ctx.open, authored.Name)
			end
			ctx.checked += 1
			a:Destroy()
			b:Destroy()
			box:Destroy()
		end
	end,

	verify = function(ctx: any): (boolean | "SKIP", string?)
		if ctx.skipped then
			return TestConstants.SKIP, "no template with a Cover folder in this place"
		end
		if ctx.checked == 0 then
			return false, "the Cover folder holds no parts"
		end
		if #ctx.open > 0 then
			return false, "spells pass through " .. table.concat(ctx.open, ", ")
		end
		return true, nil
	end,

	teardown = function(ctx: any)
		if ctx.bwFixture then
			ctx.bwFixture:destroy()
		end
	end,
}
