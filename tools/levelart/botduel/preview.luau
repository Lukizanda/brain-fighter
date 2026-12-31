-- Bot duel arena: Workspace.PREVIEW_BotDuel, the copy of the template that stands
-- in the world to be looked at. No gameplay tags or ArenaId, so no system
-- picks it up. Run it last, after botduel/arena.luau and botduel/cover.luau.
-- Players download whatever is in the Workspace: when you have looked at it, move
-- it to ServerStorage.DevContent.
--
-- Run: return require(game.ServerStorage.LevelArtRun:Clone())("botduel/preview.luau")
local CollectionService = game:GetService("CollectionService")
local ServerStorage = game:GetService("ServerStorage")

local ART = require(ServerStorage.LevelArtPrelude:Clone())

local PREVIEW_NAME = "PREVIEW_BotDuel"

local template = assert(ServerStorage.ArenaTemplates:FindFirstChild("BotDuel"), "the BotDuel template is missing")
local parts = 0

local function strip(instance: Instance)
	for _, tag in CollectionService:GetTags(instance) do
		CollectionService:RemoveTag(instance, tag)
	end
	for name in instance:GetAttributes() do
		instance:SetAttribute(name, nil)
	end
end

ART.run("Bot duel arena: preview copy", function()
	for _, place in { workspace, ART.devContent() or workspace } do
		local old = place:FindFirstChild(PREVIEW_NAME)
		if old then
			old:Destroy()
		end
	end
	local preview = template:Clone()
	preview.Name = PREVIEW_NAME
	strip(preview)
	for _, instance in preview:GetDescendants() do
		strip(instance)
		if instance:IsA("BasePart") then
			parts += 1
		end
	end
	preview.DeathZone:Destroy()
	preview:SetAttribute("PreviewOnly", true)
	preview.Parent = workspace
end)
return string.format("%s: %d parts", PREVIEW_NAME, parts - 1)
