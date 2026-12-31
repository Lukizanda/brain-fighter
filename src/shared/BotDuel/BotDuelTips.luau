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
	["Inferno"] = "When the orb grows, hide behind cover, or tap blue twice to Shield.",
	["Frost Nip"] = "Frost Nip needs to see you. Hide when the orb appears, or tap blue to block the damage.",
	["Stone Wall"] = "When the wall shakes, step off the orange lane. A Fireball breaks it.",
	["Blizzard"] = "A Blizzard stays where it lands, and walls do not stop it. Walk out of the ring.",
	["Pootunia"] = "Step out of the circles: its bombs fly over cover and leave a stink cloud. Tap the plant to aim at it. One Fireball destroys it.",
}

local DEFAULT_TIP = "Watch for the orb, then hide. Spell your next word behind cover."

function BotDuelTips.forCause(cause: string): string
	return TIPS[cause] or DEFAULT_TIP
end

return BotDuelTips
