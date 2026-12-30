--!strict

----------------------------------------------------------------------
-- bot_duel_cover_is_authored — the bot duel template's breakable cover
----------------------------------------------------------------------
-- Place-file content: every `Cover` part is breakable by spells and comes
-- back, and carries its own art. Art parented anywhere else would stay
-- standing when the piece breaks. Skipped while no piece is marked.
----------------------------------------------------------------------

local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")
local ServerStorage = game:GetService("ServerStorage")

local C = require(ReplicatedStorage.Shared.Arena.BreakableWallConstants)
local PvPBotDuel = require(ReplicatedStorage.Shared.GameMode.Modes.PvPBotDuel)
local TestConstants = require(ServerStorage.Tests.TestConstants)
local ArenaInstancer = require(ServerScriptService.Server.Arena.ArenaInstancer)

local COVER_FOLDER = "Cover"

local function hasOwnArt(cover: BasePart): boolean
	for _, child in cover:GetChildren() do
		if string.find(child.Name, C.Art.DECO_PATTERN) then
			return true
		end
	end
	return false
end

return {
	name = "bot_duel_cover_is_authored",

	verify = function(_ctx: any): (boolean | "SKIP", string?)
		local template = ArenaInstancer.findTemplate((PvPBotDuel :: any).getConfig().arenaTemplate)
		local folder = template and template:FindFirstChild(COVER_FOLDER)
		if not folder then
			return TestConstants.SKIP, "no template with a Cover folder in this place"
		end

		local marked = 0
		local problems: { string } = {}
		for _, cover in folder:GetChildren() do
			if not cover:IsA("BasePart") then
				continue
			end
			if not CollectionService:HasTag(cover, C.TAG) then
				table.insert(problems, cover.Name .. " is not tagged")
				continue
			end
			marked += 1
			local regenSec = cover:GetAttribute(C.Authored.RegenSec)
			if cover:GetAttribute(C.Authored.SpellDamage) ~= true then
				table.insert(problems, cover.Name .. " takes no spell damage")
			end
			if type(regenSec) ~= "number" or regenSec <= 0 then
				table.insert(problems, cover.Name .. " never returns")
			end
			if cover.Transparency >= 1 and not hasOwnArt(cover) then
				table.insert(problems, cover.Name .. " is invisible and has no Deco_<n> art of its own")
			end
		end
		if marked == 0 then
			return TestConstants.SKIP, "no cover is marked breakable"
		end
		return #problems == 0, if #problems > 0 then table.concat(problems, "; ") else nil
	end,
}
