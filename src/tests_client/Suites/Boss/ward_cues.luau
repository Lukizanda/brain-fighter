--!strict

----------------------------------------------------------------------
-- ward_cues — the player is told about the word ward
----------------------------------------------------------------------
-- A letter marked as a ward letter glows and an ordinary one does not (the
-- running WardLetterVisuals), and the boss bar asks for the letters that are
-- left, on a stand-in boss in this player's arena (the running BossHudGui).
--
-- NOT covered: how either looks.
----------------------------------------------------------------------

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Arena = require(ReplicatedStorage.Shared.GameMode.Arena)
local BossConstants = require(ReplicatedStorage.Shared.Boss.BossConstants)
local LetterBlocks = require(ReplicatedStorage.Shared.LetterBlocks)
local SkillConstants = require(ReplicatedStorage.Shared.Skills.SkillConstants)
local WardConstants = require(ReplicatedStorage.Shared.BlockSpawner.WardConstants)

local SPAWN_AT = Vector3.new(500, 1300, 500)
local APART = Vector3.new(20, 0, 0)
local SETTLE_SEC = 0.3

return {
	name = "ward_cues",

	run = function(ctx: any)
		local player = Players.LocalPlayer
		local hud = player:WaitForChild("PlayerGui"):WaitForChild("BossHudGui")
		local label = hud:FindFirstChild("WardLabel", true) :: TextLabel?
		assert(label, "the boss bar has no ward message")
		local made: { Instance } = {}
		ctx.made = made

		local ward = LetterBlocks.spawn("A", "red", CFrame.new(SPAWN_AT), workspace)
		table.insert(made, ward)
		ward:SetAttribute(WardConstants.ATTRIBUTE, true)
		local plain = LetterBlocks.spawn("B", "red", CFrame.new(SPAWN_AT + APART), workspace)
		table.insert(made, plain)

		-- Not in the world of the pose layers: attributes and a tag only.
		local boss = Instance.new("Folder")
		table.insert(made, boss)
		boss.Name = "WardCueBoss"
		boss:SetAttribute(Arena.ID_ATTRIBUTE, Arena.idOf(player))
		CollectionService:AddTag(boss, SkillConstants.BOSS_TAG)
		boss.Parent = workspace
		task.wait(SETTLE_SEC)
		assert(ward:FindFirstChild(WardConstants.HIGHLIGHT_NAME), "a ward letter does not glow")
		assert(not plain:FindFirstChild(WardConstants.HIGHLIGHT_NAME), "an ordinary letter glows")
		assert(not label.Visible, "the bar asks for ward letters with no ward up")

		boss:SetAttribute(BossConstants.WARD_LETTERS_LEFT_ATTRIBUTE, 3)
		task.wait(SETTLE_SEC)
		assert(label.Visible and label.Text:find("3") ~= nil, "the bar does not ask for the 3 letters left")

		boss:SetAttribute(BossConstants.WARD_LETTERS_LEFT_ATTRIBUTE, nil)
		task.wait(SETTLE_SEC)
		assert(not label.Visible, "the message stayed after the ward broke")
	end,

	teardown = function(ctx: any)
		for _, instance in ctx.made or {} do
			instance:Destroy()
		end
	end,
}
