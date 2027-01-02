--!strict

----------------------------------------------------------------------
-- SceneTemplates
----------------------------------------------------------------------
-- Arena templates copied from an arena that stands in the scene
-- (ArenaInstancerConstants.SCENE_TEMPLATES), rather than authored a second time
-- in ServerStorage. LobbyService asks for each at boot, before any round can
-- have broken a wall. See wiki/design/solo-boss.md.
----------------------------------------------------------------------

local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Arena = require(ReplicatedStorage.Shared.GameMode.Arena)
local Logger = require(ReplicatedStorage.Shared.Core.Logger)
local ArenaInstancerConstants = require(script.Parent.ArenaInstancerConstants)
local ArenaTemplate = require(script.Parent.ArenaTemplate)

local log = Logger.new("SceneTemplates")

local SceneTemplates = {}

local function slotOf(arenaId: string): Model?
	for _, slot in CollectionService:GetTagged(Arena.SLOT_TAG) do
		if slot:IsA("Model") and slot:IsDescendantOf(workspace) and Arena.idOf(slot) == arenaId then
			return slot
		end
	end
	return nil
end

-- A new, unparented template, or nil when `name` has no scene source or the
-- scene lacks it. The caller owns it.
function SceneTemplates.build(name: string): Model?
	local source = ArenaInstancerConstants.SCENE_TEMPLATES[name]
	local slot = source and slotOf(source.arenaId)
	if not source or not slot then
		return nil
	end
	local template = slot:Clone() :: Model?
	if not template then
		log:error(string.format("%s is not Archivable", slot:GetFullName()))
		return nil
	end
	-- Read before the art joins: without a PrimaryPart a pivot can follow the bounds.
	local pivot = slot:GetPivot()
	for _, artName in source.art do
		local art = workspace:FindFirstChild(artName)
		if art then
			local copy = art:Clone()
			copy.Parent = template
		else
			log:warn(string.format("Template %s: no Workspace.%s, so copies go without it", name, artName))
		end
	end
	template.Name = name
	template.WorldPivot = pivot
	template:SetAttribute(Arena.MODE_ATTRIBUTE, source.modeKey)
	ArenaTemplate.stamp(template, "Template:" .. name)
	log:info(string.format("Template %s copied from %s (%d instances)",
		name, slot:GetFullName(), #template:GetDescendants()))
	return template
end

return SceneTemplates
