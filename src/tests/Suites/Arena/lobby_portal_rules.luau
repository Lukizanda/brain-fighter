--!strict

----------------------------------------------------------------------
-- lobby_portal_rules — the decisions LobbyService takes through QueueRules
----------------------------------------------------------------------
-- Which portals are instanced; the prune reading the portal's own target; a
-- Start press keeping the player's queue places unless an arena opened; what is
-- published, team doors included; and dead portals' queues being forgotten. Not covered: the
-- remote, and the service handing these the right callbacks.
----------------------------------------------------------------------

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")

local Arena = require(ReplicatedStorage.Shared.GameMode.Arena)
local Lobby = require(ReplicatedStorage.Shared.Lobby)
local QueueRules = require(ServerScriptService.Server.Lobby.QueueRules)

local ATTR = Lobby.Attributes

local function mode(template: string?): any
	return {
		getConfig = function()
			return { arenaTemplate = template }
		end,
	}
end

local MODES: { [string]: any } = { Instanced = mode("SomeTemplate"), Queued = mode(nil) }

local function findMode(key: string): any
	return MODES[key]
end

local function portal(targetArenaId: string?, targetMode: string?): Part
	local part = Instance.new("Part")
	part:SetAttribute(ATTR.TargetArenaId, targetArenaId)
	part:SetAttribute(ATTR.TargetMode, targetMode)
	return part
end

-- Runs one Start press and records the order of what it did.
local function press(held: string?, opens: string?): (string?, string)
	local calls: { string } = {}
	local refusal = QueueRules.requestArena({
		heldState = function()
			return held
		end,
		open = function()
			table.insert(calls, "open")
			return opens
		end,
		leaveQueues = function()
			table.insert(calls, "leave")
		end,
		enter = function(arenaId: string)
			table.insert(calls, "enter " .. arenaId)
		end,
	})
	return refusal, table.concat(calls, ",")
end

local function checkInstanced(): string?
	if QueueRules.instancedMode(portal(nil, "Instanced"), findMode) ~= MODES.Instanced then
		return "an instanced mode's portal was not seen as instanced"
	end
	if QueueRules.instancedMode(portal(nil, "Queued"), findMode)
		or QueueRules.instancedMode(portal(nil, "Missing"), findMode)
		or QueueRules.instancedMode(portal("Default", "Instanced"), findMode)
	then
		return "a queued, unknown or single-arena portal was seen as instanced"
	end
	return nil
end

local function checkSolo(): string?
	local function withSolo(key: string?): any
		return {
			getConfig = function()
				return { soloMode = key }
			end,
		}
	end
	if QueueRules.soloMode(withSolo("Instanced"), findMode) ~= MODES.Instanced then
		return "a mode's solo version was not found"
	end
	if QueueRules.soloMode(withSolo(nil), findMode)
		or QueueRules.soloMode(withSolo("Queued"), findMode)
		or QueueRules.soloMode(withSolo("Missing"), findMode)
		or QueueRules.soloMode(nil, findMode)
	then
		return "a solo button was offered with no private arena behind it"
	end
	return nil
end

local function checkPrune(): string?
	-- true: in a round; false: waiting in the lobby; nil: gone.
	local where: { [string]: boolean } = { fighting = true, waiting = false }
	local function inRound(name: string): boolean?
		return where[name]
	end
	for _, case in { { "", "waiting" }, { Arena.LOBBY_ID, "fighting,waiting" } } do
		local queue = { "fighting", "gone", "waiting" }
		QueueRules.prune(queue, portal(case[1], nil), inRound)
		local left = table.concat(queue, ",")
		if left ~= case[2] then
			return string.format("prune for target %q left %s", case[1], left)
		end
	end
	return nil
end

local function checkRequest(): string?
	local refusal, calls = press(nil, "Arena-1")
	if refusal ~= nil or calls ~= "open,leave,enter Arena-1" then
		return string.format("a successful press gave %s after %s", tostring(refusal), calls)
	end
	refusal, calls = press(nil, nil)
	if refusal ~= Lobby.Refusal.Unavailable or calls ~= "open" then
		return string.format("a failed open gave %s after %s", tostring(refusal), calls)
	end
	for state, expected in { Opening = Lobby.Refusal.Preparing, Open = Lobby.Refusal.StillClosing } do
		refusal, calls = press(state, "Arena-2")
		if refusal ~= expected or calls ~= "" then
			return string.format("holding a %s arena gave %s after %s", state, tostring(refusal), calls)
		end
		if not Lobby.RefusalText[expected] then
			return "no text for " .. expected
		end
	end
	return nil
end

local function checkPublish(): string?
	local part = portal(nil, nil)
	QueueRules.publish(part, true, 3, 6, 0)
	if part:GetAttribute(ATTR.Instanced) ~= true or part:GetAttribute(ATTR.Capacity) ~= 0 then
		return "an instanced portal was not published uncapped"
	end
	QueueRules.publish(part, false, 1, 4, 2)
	if part:GetAttribute(ATTR.Instanced) ~= nil
		or part:GetAttribute(ATTR.Occupancy) ~= 1
		or part:GetAttribute(ATTR.Capacity) ~= 4
		or part:GetAttribute(ATTR.Waiting) ~= 2
	then
		return "a queued portal's counts were published wrong"
	end
	return nil
end

local function checkTeam(): string?
	local start = { minReady = 2, countdownSec = 10 }
	local function team(template: string?): any
		return {
			getConfig = function()
				return { arenaTemplate = template, teamStart = start }
			end,
		}
	end
	if QueueRules.teamStart(team("SomeTemplate")) ~= start then
		return "a team mode's rules were not found"
	end
	if QueueRules.teamStart(team(nil)) or QueueRules.teamStart(MODES.Instanced) or QueueRules.teamStart(nil) then
		return "a door gathers a team with no arena or no rules behind it"
	end
	local part = portal(nil, nil)
	QueueRules.publishTeam(part, 2, 100, "Ann")
	if part:GetAttribute(ATTR.TeamMin) ~= 2 or part:GetAttribute(ATTR.StartsAt) ~= 100 or part:GetAttribute(ATTR.Caller) ~= "Ann" then
		return "a team door was published wrong"
	end
	QueueRules.publishTeam(part, nil, nil, nil)
	if part:GetAttribute(ATTR.TeamMin) ~= nil or part:GetAttribute(ATTR.StartsAt) ~= nil or part:GetAttribute(ATTR.Caller) ~= nil then
		return "a door kept its team attributes"
	end
	return nil
end

local function checkDeadPortals(live: Part, dead: Part): string?
	local queues: { [BasePart]: { string } } = { [live] = { "a" }, [dead] = { "b", "c" } }
	local dropped: { string } = {}
	QueueRules.dropDeadPortals(queues, function(name: string)
		table.insert(dropped, name)
	end)
	if queues[dead] ~= nil or queues[live] == nil then
		return "the wrong portal's queue was dropped"
	end
	if table.concat(dropped, ",") ~= "b,c" then
		return "the dropped players were not reported"
	end
	return nil
end

return {
	name = "lobby_portal_rules",

	setup = function(ctx: any)
		ctx.live = portal(nil, nil)
		ctx.live.Anchored = true
		ctx.live.Parent = workspace
	end,

	verify = function(ctx: any): (boolean, string?)
		local problem = checkInstanced()
			or checkSolo()
			or checkPrune()
			or checkRequest()
			or checkPublish()
			or checkTeam()
			or checkDeadPortals(ctx.live, portal(nil, nil))
		return problem == nil, problem
	end,

	teardown = function(ctx: any)
		if ctx.live then
			ctx.live:Destroy()
		end
	end,
}
