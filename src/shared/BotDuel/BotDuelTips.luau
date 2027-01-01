--!strict

----------------------------------------------------------------------
-- BotDuelTips
----------------------------------------------------------------------
-- The one tip shown after losing a bot duel, picked by the spell that dealt
-- the killing blow (wiki/design/bot-duel.md § How the bot plays).
----------------------------------------------------------------------

local BotDuelTips = {}

local TIPS: { [string]: string } = {
	["Firebolt"] = "Walls stop Firebolts. Keep moving and use cover!",
	["Fireball"] = "Fireballs splash! See the orb? Get all the way behind a wall.",
	["Inferno"] = "Red glow? Inferno is coming! Hide, or tap blue twice to Shield.",
	["Frost Nip"] = "Frost Nip can't hit what it can't see. Hide, or tap blue to Shield.",
	["Stone Wall"] = "Wall shaking? Get off the orange lane! A Fireball breaks it.",
	["Blizzard"] = "Walls don't stop a Blizzard. Walk out of the ring!",
	["Pootunia"] = "Pootunia's stink bombs fly over walls. Tap it, then Fireball it!",
}

local DEFAULT_TIP = "See the orb? Hide! Then spell your next word behind cover."

function BotDuelTips.forCause(cause: string): string
	return TIPS[cause] or DEFAULT_TIP
end

return BotDuelTips
