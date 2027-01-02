--!strict

----------------------------------------------------------------------
-- BotDuelTips
----------------------------------------------------------------------
-- The one tip shown after losing a bot duel, picked by the spell that dealt
-- the killing blow (wiki/design/bot-duel.md § How the bot plays).
----------------------------------------------------------------------

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Locale = require(ReplicatedStorage.Shared.Localization.Locale)

local L = Locale.line

local BotDuelTips = {}

local TIPS: { [string]: Locale.Line } = {
	["Firebolt"] = L("tip.firebolt", "Walls stop Firebolts. Keep moving and use cover!"),
	["Inferno"] = L("tip.inferno", "Red glow? Inferno is coming! Hide, or tap blue twice to Shield."),
	["Frost Nip"] = L("tip.frost_nip", "Frost Nip can't hit what it can't see. Hide, or tap blue to Shield."),
	["Stone Wall"] = L("tip.stone_wall", "Wall shaking? Get off the orange lane! Two Firebolts break it."),
	["Blizzard"] = L("tip.blizzard", "Walls don't stop a Blizzard. Walk out of the ring!"),
	["Pootunia"] = L("tip.pootunia", "Pootunia's stink bombs fly over walls. Tap it, then shoot it!"),
}

local DEFAULT_TIP = L("tip.default", "Rival powering up? Hide! Then spell your next word behind cover.")

function BotDuelTips.forCause(cause: string): Locale.Line
	return TIPS[cause] or DEFAULT_TIP
end

return BotDuelTips
