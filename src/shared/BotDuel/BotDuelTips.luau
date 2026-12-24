--!strict

----------------------------------------------------------------------
-- BotDuelTips
----------------------------------------------------------------------
-- The one tip shown after losing a bot duel, picked by the spell that dealt
-- the killing blow (wiki/design/bot-duel.md § How the bot plays).
----------------------------------------------------------------------

local BotDuelTips = {}

local TIPS: { [string]: string } = {
	["Firebolt"] = "Firebolts stop at walls. Keep moving, and duck behind cover.",
	["Fireball"] = "A Fireball splashes. Get fully behind a wall when the orb appears.",
	["Inferno"] = "Inferno needs to see you. When the orb grows, hide behind cover.",
	["Frost Nip"] = "Frost Nip needs to see you. Stay near cover between words.",
	["Stasis"] = "Stasis needs to see you. Break sight while it is charging.",
}

local DEFAULT_TIP = "Watch for the orb, then hide. Spell your next word behind cover."

function BotDuelTips.forCause(cause: string): string
	return TIPS[cause] or DEFAULT_TIP
end

return BotDuelTips
