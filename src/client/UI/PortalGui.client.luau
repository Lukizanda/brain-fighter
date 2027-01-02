--!strict

----------------------------------------------------------------------
-- PortalGui
----------------------------------------------------------------------
-- The player-facing half of mode selection: a floating sign over every
-- portal, and a confirm panel when you walk onto one.
--
-- Phase 6 stage 4c — see `wiki/design/lobby.md` § Mode selection UX.
--
-- Reads the counts straight off the portal's attributes, which
-- LobbyService publishes. No remote in the read path, so a late-joining
-- client sees current numbers the moment it asks and there is no
-- subscription to leak.
--
-- The panel's policy is `Always`, not `LobbyOnly`. That looks wrong until
-- you remember the return pad: it is a portal standing in the arena, and
-- it needs the same panel. Proximity is what decides whether the panel is
-- on screen; the zone decides which portals exist near you.
----------------------------------------------------------------------

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Arena = require(ReplicatedStorage.Shared.GameMode.Arena)
local HudGate = require(ReplicatedStorage.Shared.Hud.HudGate)
local HudLayoutManager = require(ReplicatedStorage.Shared.Hud.HudLayoutManager)
local Lobby = require(ReplicatedStorage.Shared.Lobby)
local Locale = require(ReplicatedStorage.Shared.Localization.Locale)
local Modes = require(ReplicatedStorage.Shared.GameMode.Modes)
local Logger = require(ReplicatedStorage.Shared.Core.Logger)
local PortalPanelBuilder = require(ReplicatedStorage.Shared.Hud.PortalPanelBuilder)
local PortalPanelConfig = require(ReplicatedStorage.Shared.Hud.PortalPanelConfig)
local TeamStatusRules = require(ReplicatedStorage.Shared.Hud.TeamStatusRules)
local CharacterRefs = require(ReplicatedStorage.Shared.Skills.CharacterRefs)
local WorldText = require(ReplicatedStorage.Shared.Localization.WorldText)

local log = Logger.new("PortalGui")

local player = Players.LocalPlayer
local portalRequestRemote = ReplicatedStorage.Shared.Lobby.Remotes.PortalRequest :: RemoteEvent

local ATTR = Lobby.Attributes

-- Proximity is checked on a timer rather than every frame: the panel
-- appears when you walk onto a 18-stud pad, which no player crosses in
-- under a tenth of a second.
local PROXIMITY_POLL_SEC = 0.1

local panel = PortalPanelBuilder.build()
HudLayoutManager:register("Center", panel.gui, HudGate.Policy.Always)

local connections: { RBXScriptConnection } = {}
local proximityPoll: thread? = nil

----------------------------------------------------------------------
-- Signs
----------------------------------------------------------------------

type SignEntry = {
	sign: PortalPanelBuilder.PortalSign,
	connections: { RBXScriptConnection },
}

local signs: { [BasePart]: SignEntry } = {}

local function readNumber(portal: BasePart, name: string): number
	local value = portal:GetAttribute(name)
	return type(value) == "number" and value or 0
end

-- A portal standing under an arch has to hang its sign above the arch,
-- not at the default height, which is inside the doorway. The clearance
-- is a property of the authored geometry, so the geometry carries it.
local function signHeightOf(portal: BasePart): number
	local override = portal:GetAttribute(ATTR.SignHeight)
	return type(override) == "number" and override or Lobby.SIGN_HEIGHT_STUDS
end

-- Set on portals with a door behind the sign; nil means the sign turns.
local function signMountOf(portal: BasePart): Vector3?
	local mount = portal:GetAttribute(ATTR.SignMount)
	if typeof(mount) ~= "Vector3" or mount.Magnitude == 0 then
		return nil
	end
	return mount
end

local function signScaleOf(portal: BasePart): number
	local scale = portal:GetAttribute(ATTR.SignScale)
	return if type(scale) == "number" and scale > 0 then scale else 1
end

local function labelOf(portal: BasePart): string
	local label = portal:GetAttribute(ATTR.ModeLabel)
	-- The attribute is a WorldText key; anything else is shown as written.
	return type(label) == "string" and WorldText.textFor(label) or portal.Name
end

-- Nil for a door that gathers no team.
local function teamMinOf(portal: BasePart): number?
	local teamMin = portal:GetAttribute(ATTR.TeamMin)
	return if type(teamMin) == "number" then teamMin else nil
end

local function startsAtOf(portal: BasePart): number?
	local startsAt = portal:GetAttribute(ATTR.StartsAt)
	return if type(startsAt) == "number" then startsAt else nil
end

-- "2/2 playing - 1 waiting" for a capped portal, "3 playing" for an
-- uncapped one; on a team door, where the team stands once somebody is ready.
-- A portal with no numbers on it reads as broken when
-- nobody else is on, which is why the zero case still prints.
local function countsTextFor(portal: BasePart): string
	local occupancy = readNumber(portal, ATTR.Occupancy)
	local capacity = readNumber(portal, ATTR.Capacity)
	local waiting = readNumber(portal, ATTR.Waiting)

	local teamMin = teamMinOf(portal)
	if teamMin and waiting > 0 then
		local startsAt = startsAtOf(portal)
		if startsAt then
			local left = TeamStatusRules.secondsLeft(startsAt, workspace:GetServerTimeNow())
			return Locale.format(PortalPanelConfig.TEAM_STARTING_TEXT, { waiting, left })
		end
		return Locale.format(PortalPanelConfig.TEAM_NEED_TEXT, { waiting, math.max(1, teamMin - waiting) })
	end

	local head: string
	if capacity > 0 then
		head = Locale.format(PortalPanelConfig.PLAYING_OF_TEXT, { occupancy, capacity })
	else
		head = Locale.format(PortalPanelConfig.PLAYING_TEXT, { occupancy })
	end

	if waiting > 0 then
		return Locale.format(PortalPanelConfig.WAITING_TEXT, { head, tostring(waiting) })
	end
	return head
end

local function refreshSign(portal: BasePart)
	local entry = signs[portal]
	if not entry then
		return
	end
	entry.sign:setLabel(labelOf(portal))
	entry.sign:setCounts(countsTextFor(portal))
end

local function addSign(portal: BasePart)
	if signs[portal] then
		return
	end

	local sign = PortalPanelBuilder.buildSign(portal, signHeightOf(portal), signMountOf(portal), signScaleOf(portal))

	local connections = {}
	for _, name in { ATTR.ModeLabel, ATTR.Occupancy, ATTR.Capacity, ATTR.Waiting, ATTR.TeamMin, ATTR.StartsAt } do
		table.insert(connections, portal:GetAttributeChangedSignal(name):Connect(function()
			refreshSign(portal)
		end))
	end

	signs[portal] = { sign = sign, connections = connections }
	refreshSign(portal)
end

local function removeSign(portal: BasePart)
	local entry = signs[portal]
	if not entry then
		return
	end
	for _, connection in entry.connections do
		connection:Disconnect()
	end
	entry.sign:destroy()
	signs[portal] = nil
end

----------------------------------------------------------------------
-- Panel
----------------------------------------------------------------------

local nearestPortal: BasePart? = nil
-- A portal the player dismissed with "Not now". Cleared when they walk
-- out of range, so stepping back on offers it again. Without this the
-- proximity poll re-shows the panel a tenth of a second after dismissal
-- and the button reads as broken.
local dismissedPortal: BasePart? = nil
-- The portal whose Start or Solo was last pressed. `Queued` alone does not
-- say the arena is being prepared: the player may be in a queue.
local startedPortal: BasePart? = nil
-- The server's last refusal, shown in place of the counts until it expires.
local refusal: { portal: BasePart, text: Locale.Line, expiresAt: number }? = nil

local function statusFor(portal: BasePart): string
	if refusal and refusal.portal == portal and os.clock() < refusal.expiresAt then
		return Locale.text(refusal.text)
	end
	return countsTextFor(portal)
end

local NO_NOTES: { string } = {}

local function notesFor(portal: BasePart): { string }
	local modeKey = portal:GetAttribute(ATTR.TargetMode)
	local mode = if type(modeKey) == "string" then Modes.find(modeKey) else nil
	if not (mode and mode.getConfig().isDuel) then
		return NO_NOTES
	end
	local notes = {}
	for _, line in Lobby.DuelNotes do
		table.insert(notes, Locale.text(line))
	end
	return notes
end

local function isInstanced(portal: BasePart): boolean
	return portal:GetAttribute(ATTR.Instanced) == true
end

local function offersSolo(portal: BasePart): boolean
	return portal:GetAttribute(ATTR.OffersSolo) == true
end

-- LobbyService says which door the player is waiting at, by its label.
local function isWaitingAt(portal: BasePart): boolean
	local waitingAt = player:GetAttribute(Lobby.WAITING_AT_ATTRIBUTE)
	return waitingAt ~= nil and waitingAt == portal:GetAttribute(ATTR.ModeLabel)
end

-- An arena is on its way: the one asked for at this door, or a team's.
local function isPreparing(portal: BasePart): boolean
	return player:GetAttribute(Lobby.WAITING_AT_ATTRIBUTE) == Lobby.DEPARTING
		or (startedPortal == portal and not isWaitingAt(portal) and HudGate.getState() == Arena.PlayerState.Queued)
end

local function refreshPanel()
	local portal = nearestPortal
	if not portal then
		panel:setShown(false)
		return
	end

	local targetArenaId = portal:GetAttribute(ATTR.TargetArenaId)
	targetArenaId = type(targetArenaId) == "string" and targetArenaId or ""

	panel:setTitle(labelOf(portal))
	panel:setStatus(statusFor(portal))
	panel:setNotes(notesFor(portal))

	local preparing = isPreparing(portal)
	local waitingHere = isWaitingAt(portal)
	panel:setSoloText(
		if not offersSolo(portal) then nil
			elseif preparing then PortalPanelConfig.PREPARING_LABEL
			else PortalPanelConfig.SOLO_LABEL
	)

	if isInstanced(portal) then
		panel:setPrimaryText(if preparing then PortalPanelConfig.PREPARING_LABEL else PortalPanelConfig.START_LABEL)
	elseif targetArenaId == "" then
		panel:setPrimaryText(
			if waitingHere then PortalPanelConfig.LEAVE_QUEUE_LABEL else PortalPanelConfig.JOIN_QUEUE_LABEL
		)
	elseif targetArenaId == Arena.LOBBY_ID then
		panel:setPrimaryText(PortalPanelConfig.BACK_TO_LOBBY_LABEL)
	elseif teamMinOf(portal) then
		panel:setPrimaryText(
			if preparing then PortalPanelConfig.PREPARING_LABEL
				elseif waitingHere then PortalPanelConfig.CANCEL_WAIT_LABEL
				else PortalPanelConfig.TEAM_LABEL
		)
	else
		panel:setPrimaryText(PortalPanelConfig.PRIMARY_LABEL)
	end

	panel:setAccent(portal.Color)
	panel:setShown(true)
end

local function livingRoot(): BasePart?
	local character = player.Character
	if not character then
		return nil
	end
	local humanoid = character:FindFirstChildOfClass("Humanoid")
	if not humanoid or humanoid.Health <= 0 then
		return nil
	end
	return CharacterRefs.rootOf(character)
end

local function updateProximity()
	local root = livingRoot()
	if not root then
		if nearestPortal then
			nearestPortal = nil
			refreshPanel()
		end
		return
	end

	for portal in signs do
		if startsAtOf(portal) then
			refreshSign(portal) -- a countdown; the rest changes with its attributes
		end
	end

	local playerArenaId = player:GetAttribute(Arena.ID_ATTRIBUTE)
	local best: BasePart? = nil
	local bestDistance = Lobby.PANEL_RANGE_STUDS

	for portal in signs do
		-- Same arena check the server makes. Without it a player standing
		-- near the boundary could be offered a portal the server will
		-- refuse, which reads as a broken button.
		if Arena.idOf(portal) == playerArenaId then
			local distance = (root.Position - portal.Position).Magnitude
			if distance <= bestDistance then
				best = portal
				bestDistance = distance
			end
		end
	end

	if dismissedPortal and dismissedPortal ~= best then
		dismissedPortal = nil -- walked away; the offer is live again
	end
	if best == dismissedPortal then
		best = nil
	end

	if best ~= nearestPortal then
		startedPortal = nil
		nearestPortal = best
		refreshPanel()
	elseif best then
		-- Same portal, but its counts may have moved.
		panel:setStatus(statusFor(best))
	end
end

local function onConfirmed()
	local portal = nearestPortal
	if not portal then
		return
	end
	if isInstanced(portal) then
		-- There is no queue to leave; the server refuses a second request.
		startedPortal = portal
	end
	portalRequestRemote:FireServer(portal, if isWaitingAt(portal) then "cancel" else "join")
end

local function onSoloChosen()
	local portal = nearestPortal
	if portal and offersSolo(portal) then
		startedPortal = portal
		portalRequestRemote:FireServer(portal, "solo")
	end
end

local function onRefused(portal: any, key: any)
	local text = Lobby.RefusalText[key]
	if typeof(portal) ~= "Instance" or not portal:IsA("BasePart") or not text then
		return
	end
	refusal = { portal = portal, text = text, expiresAt = os.clock() + Lobby.REFUSAL_SHOW_SEC }
	-- Nothing is being prepared for this press, so the button must not say so.
	if key ~= Lobby.Refusal.Preparing then
		startedPortal = nil
	end
	refreshPanel()
end

local function onCancelled()
	-- Dismiss only. Queue membership is untouched — that is what the
	-- primary button is for when it reads "Leave queue" or "Cancel".
	dismissedPortal = nearestPortal
	nearestPortal = nil
	panel:setShown(false)
end

----------------------------------------------------------------------
-- Lifecycle
----------------------------------------------------------------------

local function onPortalAdded(portal: Instance)
	if portal:IsA("BasePart") and portal:IsDescendantOf(workspace) then
		addSign(portal)
	end
end

local function enable()
	if proximityPoll then
		return
	end

	table.insert(connections, panel.confirmed:Connect(onConfirmed))
	table.insert(connections, panel.cancelled:Connect(onCancelled))
	table.insert(connections, panel.soloChosen:Connect(onSoloChosen))
	table.insert(connections, portalRequestRemote.OnClientEvent:Connect(onRefused))

	-- Listen first, then scan: tags replicate to the client asynchronously,
	-- and a portal that arrived between a scan and the Connect would be
	-- caught by neither. `addSign` is idempotent.
	table.insert(connections, CollectionService:GetInstanceAddedSignal(Lobby.PORTAL_TAG):Connect(onPortalAdded))
	table.insert(connections, CollectionService:GetInstanceRemovedSignal(Lobby.PORTAL_TAG):Connect(function(portal)
		if portal:IsA("BasePart") then
			removeSign(portal)
		end
	end))
	for _, portal in CollectionService:GetTagged(Lobby.PORTAL_TAG) do
		onPortalAdded(portal)
	end

	table.insert(connections, HudGate.stateChanged:Connect(refreshPanel))
	table.insert(connections, player:GetAttributeChangedSignal(Lobby.WAITING_AT_ATTRIBUTE):Connect(refreshPanel))

	proximityPoll = task.spawn(function()
		while true do
			updateProximity()
			task.wait(PROXIMITY_POLL_SEC)
		end
	end)
end

-- Reversible: the panel hides and every sign comes down; `enable` puts them up again.
local function disable()
	for _, connection in connections do
		connection:Disconnect()
	end
	table.clear(connections)
	if proximityPoll then
		task.cancel(proximityPoll)
		proximityPoll = nil
	end
	for portal in table.clone(signs) do
		removeSign(portal)
	end
	nearestPortal = nil
	dismissedPortal = nil
	startedPortal = nil
	refusal = nil
	panel:setShown(false)
end

local function destroy()
	disable()
	panel:destroy()
end

enable()
script.Destroying:Connect(destroy)

log:info(string.format("ready — %d portal(s) in range of this client", (function()
	local n = 0
	for _ in signs do n += 1 end
	return n
end)()))
