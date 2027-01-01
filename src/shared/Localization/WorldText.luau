--!strict

----------------------------------------------------------------------
-- WorldText
----------------------------------------------------------------------
-- Every line authored in the Studio place rather than in code: door names
-- (the portal pads' `ModeLabel` attribute) and the practice-room signs (the
-- `LocKey` attribute on labels tagged `LocalizedText`). The place carries the
-- key; the client reads the line here.
----------------------------------------------------------------------

local Locale = require(script.Parent.Locale)
local L = Locale.line

local WorldText = {}

WorldText.LINES = {
	["door.boss"] = L("door.boss", "Boss Fight"),
	["door.duel"] = L("door.duel", "Duel"),
	["door.practice"] = L("door.practice", "Practice Duel"),
	["door.tutorial"] = L("door.tutorial", "Tutorial"),
	["door.back_to_lobby"] = L("door.back_to_lobby", "Back to Lobby"),
	["sign.practice_room"] = L("sign.practice_room", "PRACTICE ROOM"),
	["sign.mistakes_free"] = L("sign.mistakes_free", "Mistakes are free in here!"),
	["sign.tip"] = L("sign.tip", "TIP"),
	["sign.tip_orb"] = L("sign.tip_orb", "Watch for the charge orb, then get behind cover"),
	["sign.tip_sight"] = L("sign.tip_sight", "Out of sight? Inferno and Frost Nip can't hit you"),
	["sign.back_to_lobby"] = L("sign.back_to_lobby", "BACK TO THE LOBBY"),
} :: { [string]: Locale.Line }

-- The translated line for a known key. Anything else comes back unchanged, so
-- a place whose attribute still holds the English keeps working.
function WorldText.textFor(keyOrText: string): string
	local line = WorldText.LINES[keyOrText]
	return if line then Locale.text(line) else keyOrText
end

return WorldText
