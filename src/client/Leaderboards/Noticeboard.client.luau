--!strict

----------------------------------------------------------------------
-- Noticeboard
----------------------------------------------------------------------
-- Writes the rankings on the two noticeboards in the lobby: this week's, and the
-- all-time ones. Works only when the server sends a change, and not at all while
-- the player is in an arena: the boards are brought up to date when they come back.
----------------------------------------------------------------------

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local HudGate = require(ReplicatedStorage.Shared.Hud.HudGate)
local LeaderboardConstants = require(ReplicatedStorage.Shared.Leaderboards.LeaderboardConstants)
local LeaderboardTypes = require(ReplicatedStorage.Shared.Leaderboards.LeaderboardTypes)
local Logger = require(ReplicatedStorage.Shared.Core.Logger)

local BoardText = require(script.Parent.BoardText)
local Config = require(script.Parent.NoticeboardConfig)
local LeaderboardFeed = require(script.Parent.LeaderboardFeed)
local NoticeboardBuilder = require(script.Parent.NoticeboardBuilder)

local log = Logger.new("Noticeboard")

local player = Players.LocalPlayer
local playerGui = player:WaitForChild("PlayerGui")

local connections: { RBXScriptConnection } = {}
type DrawnPaper = {
	paper: NoticeboardBuilder.Paper,
	ranking: LeaderboardTypes.RankingId,
	scope: Config.Scope,
}
local papers: { DrawnPaper } = {}
-- By the art each one is drawn on: the board's model, then the part.
local guis: { [string]: { [string]: SurfaceGui } } = {}
local isStale = true

local function render()
	if HudGate.isInArena() then
		isStale = true
		return
	end
	isStale = false
	local state = LeaderboardFeed.get()
	for _, drawn in papers do
		local ranking: LeaderboardTypes.RankingId, scope: Config.Scope = drawn.ranking, drawn.scope
		local board = if state.boards then state.boards[ranking] else nil
		drawn.paper:setRows(BoardText.rows(ranking, scope, board, player.UserId))
		drawn.paper:setOwnLine(BoardText.ownLine(ranking, scope, board, state.ownLines))
	end
end

local function onPlaceChanged()
	local isHere = not HudGate.isInArena()
	for _, ofBoard in guis do
		for _, gui in ofBoard do
			gui.Enabled = isHere
		end
	end
	if isHere and isStale then
		render()
	end
end

-- The art streams out when the player is far away and can come back as new parts.
local function attach(part: Instance)
	local ofBoard = if part.Parent then guis[part.Parent.Name] else nil
	local gui = if ofBoard then ofBoard[part.Name] else nil
	if gui and part:IsA("BasePart") then
		gui.Adornee = part
	end
end

for _, spec in Config.BOARDS do
	local ofBoard: { [string]: SurfaceGui } = { [Config.FELT_PART] = NoticeboardBuilder.buildHeader(spec).gui }
	for index, ranking: LeaderboardTypes.RankingId in LeaderboardConstants.RANKINGS do
		local paper = NoticeboardBuilder.buildPaper(spec, ranking)
		table.insert(papers, { paper = paper, ranking = ranking, scope = spec.scope })
		ofBoard[Config.PAPER_PART_PREFIX .. index] = paper.gui
	end
	for _, gui in ofBoard do
		gui.Parent = playerGui
	end
	guis[spec.model] = ofBoard
end

table.insert(connections, HudGate.stateChanged:Connect(onPlaceChanged))
onPlaceChanged()
local unsubscribe = LeaderboardFeed.subscribe(render)

script.Destroying:Connect(function()
	unsubscribe()
	for _, connection in connections do
		connection:Disconnect()
	end
	for _, ofBoard in guis do
		for _, gui in ofBoard do
			gui:Destroy()
		end
	end
end)

local root = Workspace:WaitForChild(Config.ART_ROOT, Config.ART_WAIT_SEC)
local art = if root then root:WaitForChild(Config.ART_PASS, Config.ART_WAIT_SEC) else nil
if not art then
	log:warn(`{Config.ART_ROOT}.{Config.ART_PASS} is not in the place, so the rankings have no board`)
	return
end
table.insert(connections, art.DescendantAdded:Connect(attach))
for _, part in art:GetDescendants() do
	attach(part)
end
log:info("ready")
