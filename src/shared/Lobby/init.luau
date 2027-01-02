--!strict

----------------------------------------------------------------------
-- Lobby
----------------------------------------------------------------------
-- Portal vocabulary — the tag and attribute names the hub geometry, the
-- client panel and the server service all have to agree on, plus the
-- ranges that decide when a portal is usable.
--
-- Same job `Arena.luau` does for arena identity, and for the same reason:
-- these names are read by authored Studio parts, one LocalScript and one
-- server Script. As literals they would be three copies of a coupling
-- with nothing holding them in step.
--
-- See `wiki/design/lobby.md` § Mode selection UX.
----------------------------------------------------------------------

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Locale = require(ReplicatedStorage.Shared.Localization.Locale)
local L = Locale.line

local Lobby = {}

-- Carried by the portal pad BaseParts authored in stage 4b.
Lobby.PORTAL_TAG = "ModePortal"

Lobby.Attributes = {
	-- Arena id this portal sends you to. Empty string means "queue only,
	-- no slot exists yet" — the PvP portal until stage 6 authors pads.
	TargetArenaId = "TargetArenaId",
	-- For a portal with no TargetArenaId: the mode key (Modes/init.luau)
	-- whose sessions this portal fills — "PvPDuel" for the duel pads. The
	-- queue holds until one of those sessions has room and enough are
	-- waiting to start it (Phase 6 stage 6).
	TargetMode = "TargetMode",
	-- Player-facing name, drawn on the sign and the panel.
	ModeLabel = "ModeLabel",
	-- Published by LobbyService, read by the sign.
	Occupancy = "Occupancy",
	Capacity = "Capacity",
	Waiting = "Waiting",
	-- Published by LobbyService on a portal that gives each player an arena of
	-- their own (no queue); read by the panel's button.
	Instanced = "Instanced",
	-- Published by LobbyService on a portal whose mode can also be played alone
	-- (`soloMode`); the panel then offers Solo as well.
	OffersSolo = "OffersSolo",
	-- Published by LobbyService on a door that gathers a team: how many have to
	-- be ready, and while the countdown runs when it ends (GetServerTimeNow).
	TeamMin = "TeamMin",
	StartsAt = "StartsAt",
	-- Display name of whoever has waited longest there, while more are needed.
	Caller = "Caller",
	-- Optional per-portal override for the floating sign's height, in
	-- studs above the pad centre. Authored on portals whose geometry is
	-- taller than the default clears -- the lobby arches, whose lintels
	-- the sign would otherwise hang inside.
	SignHeight = "SignHeight",
	-- Optional Vector3, in world studs from the pad centre: mounts the sign flat,
	-- this far out and facing that way, instead of turning it to the camera.
	-- Authored on portals with a door behind the sign: a turning sign swings
	-- its ends into the door frame when seen from the side.
	SignMount = "SignMount",
	-- Optional share of the full sign size, for a mounted sign in a room too
	-- small for one made to be read across the hub.
	SignScale = "SignScale",
}

-- On the player: the ModeLabel of the door they are waiting at, or DEPARTING
-- from the moment their team's countdown ends until they are in the arena.
Lobby.WAITING_AT_ATTRIBUTE = "WaitingAt"
Lobby.DEPARTING = "departing"

-- How close the player must be for the confirm panel to appear. The pad
-- is 18 studs across, so this is "standing on it or stepping onto it"
-- rather than "somewhere in the room".
Lobby.PANEL_RANGE_STUDS = 22

-- What the server will accept. Deliberately looser than the client's
-- range: the client decides when to *offer* the portal, the server
-- decides whether to honour it, and a player walking as they tap should
-- not be refused for a stud of latency. Still far too tight to use a
-- portal from across the hub, which is the thing being prevented.
Lobby.SERVER_RANGE_STUDS = 34

-- Minimum seconds between accepted portal requests from one player.
-- A transfer moves a character and re-picks a spawn; letting it run at
-- click speed is a physics problem, not a fairness one.
Lobby.REQUEST_COOLDOWN_SEC = 1

-- How often LobbyService retries moving queued players into a session
-- that has since opened up (a duel pad whose round ended, the boss arena
-- leaving its intermission). Once a second is plenty for a queue a few
-- players long, and it is the same cadence the round loop ticks at.
Lobby.QUEUE_FLUSH_SEC = 1

-- How often a gathering team's countdown is looked at.
Lobby.TEAM_STEP_SEC = 0.25

-- Studs above the pad centre for the floating sign, when the portal does
-- not carry a `SignHeight` of its own. Tuned for a bare pad ringed by
-- waist-to-shoulder geometry, which is what the return pads are.
Lobby.SIGN_HEIGHT_STUDS = 16

-- Why a portal did not start an arena. LobbyService sends the key
-- back on PortalRequest; the panel shows the text for REFUSAL_SHOW_SEC.
Lobby.Refusal = {
	Preparing = "Preparing",
	StillClosing = "StillClosing",
	Unavailable = "Unavailable",
}
Lobby.RefusalText = {
	[Lobby.Refusal.Preparing] = L("lobby.preparing_arena", "Preparing your arena..."),
	[Lobby.Refusal.StillClosing] = L("lobby.arena_still_closing", "Your last arena is still closing. Try again."),
	[Lobby.Refusal.Unavailable] = L("lobby.arena_unavailable", "Couldn't open an arena. Try again."),
}
Lobby.REFUSAL_SHOW_SEC = 3

-- What is different in a duel, on the panel of every portal whose TargetMode is
-- one (approved by the user, 2027-01-01). Each line has to stay true of the
-- spells: wiki/design/pvp-spells.md § Panel text.
Lobby.DuelNotes = {
	L("duel.notes_title", "In duels:"),
	L("duel.spells_harder", "Spells hit harder."),
	L("duel.shield_pushes", "Shield pushes rivals back."),
	L("duel.stone_wall_charges", "Stone Wall charges at your rival."),
	L("duel.red_glow", "Red glow? Inferno is coming!"),
}

-- "cancel" stops waiting wherever the player is waiting; it needs no portal.
export type Action = "join" | "cancel" | "solo"

return Lobby
