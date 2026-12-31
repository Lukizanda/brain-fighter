--!strict

----------------------------------------------------------------------
-- TargetChoice
----------------------------------------------------------------------
-- The target this player tapped, and its mark on screen. The rival is the
-- default and needs no choice; choosing their plant lasts until the plant is
-- gone or the rival is tapped. SpellCastController hands `current` to
-- AutoTarget, which is still what decides.
----------------------------------------------------------------------

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local C = require(ReplicatedStorage.Shared.Vfx.PootuniaConstants)
local CharacterRefs = require(ReplicatedStorage.Shared.Skills.CharacterRefs)
local Logger = require(ReplicatedStorage.Shared.Core.Logger)
local Plants = require(ReplicatedStorage.Shared.Skills.Plants)
local TargetMarkerVfx = require(script.Parent.Vfx.TargetMarkerVfx)

local log = Logger.new("TargetChoice")

local chosen: Model? = nil
local watching: RBXScriptConnection? = nil

local TargetChoice = {}

local function clear()
	chosen = nil
	TargetMarkerVfx.hide()
	if watching then
		watching:Disconnect()
		watching = nil
	end
end

-- The plant attack spells go to, or nil for the rival.
function TargetChoice.current(): Model?
	return if chosen and CharacterRefs.isAlive(chosen) then chosen else nil
end

-- A tap picked `target`: the rival's plant, or the rival.
function TargetChoice.choose(target: Model)
	local marker = Plants.markerOf(target)
	local root = CharacterRefs.rootOf(target)
	if marker then
		chosen = target
		TargetMarkerVfx.show(marker, "plant")
	elseif root then
		chosen = nil
		TargetMarkerVfx.show(root, "player")
	else
		return
	end
	log:info("target: " .. target.Name)

	-- With no plant left there is nothing to choose between.
	watching = watching or CollectionService:GetInstanceRemovedSignal(C.TAG):Connect(function()
		local character = Players.LocalPlayer.Character
		if (chosen and not TargetChoice.current()) or #Plants.hostileTo(character) == 0 then
			clear()
		end
	end)
end

return TargetChoice
