--!strict

----------------------------------------------------------------------
-- TrophyPlates
----------------------------------------------------------------------
-- Names the all-time champion of each ranking on the plates under the trophy
-- cabinet's three large cups. Works only when the server sends a change.
----------------------------------------------------------------------

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local LeaderboardConstants = require(ReplicatedStorage.Shared.Leaderboards.LeaderboardConstants)
local LeaderboardTypes = require(ReplicatedStorage.Shared.Leaderboards.LeaderboardTypes)
local Logger = require(ReplicatedStorage.Shared.Core.Logger)

local ChampionBuilder = require(script.Parent.ChampionBuilder)
local ChampionText = require(script.Parent.ChampionText)
local Config = require(script.Parent.ChampionConfig)
local LeaderboardFeed = require(script.Parent.LeaderboardFeed)

local log = Logger.new("TrophyPlates")

local playerGui = Players.LocalPlayer:WaitForChild("PlayerGui")

local plates: { [LeaderboardTypes.RankingId]: ChampionBuilder.Plate } = {}
-- By the name of the card each one is drawn on.
local guis: { [string]: SurfaceGui } = {}
local artConnection: RBXScriptConnection? = nil

local function render(state: LeaderboardFeed.State)
	for ranking: LeaderboardTypes.RankingId, plate in plates do
		plate:setLine(ChampionText.line(ranking, if state.boards then state.boards[ranking] else nil))
	end
end

-- The art streams out when the player is far away and can come back as new parts.
local function attach(part: Instance)
	local gui = guis[part.Name]
	if gui and part:IsA("BasePart") then
		gui.Adornee = part
	end
end

for index, ranking: LeaderboardTypes.RankingId in LeaderboardConstants.RANKINGS do
	local plate = ChampionBuilder.build(ranking)
	plates[ranking] = plate
	guis[Config.CARD_PART_PREFIX .. index] = plate.gui
	plate.gui.Parent = playerGui
end

render(LeaderboardFeed.get())
local unsubscribe = LeaderboardFeed.subscribe(render)

script.Destroying:Connect(function()
	unsubscribe()
	if artConnection then
		artConnection:Disconnect()
	end
	for _, gui in guis do
		gui:Destroy()
	end
end)

local root = Workspace:WaitForChild(Config.ART_ROOT, Config.ART_WAIT_SEC)
local art = if root then root:WaitForChild(Config.ART_PASS, Config.ART_WAIT_SEC) else nil
if not art then
	log:warn(`{Config.ART_ROOT}.{Config.ART_PASS} is not in the place, so the cups name nobody`)
	return
end
artConnection = art.DescendantAdded:Connect(attach)
for _, part in art:GetDescendants() do
	attach(part)
end
log:info("ready")
