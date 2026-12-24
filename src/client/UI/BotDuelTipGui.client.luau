--!strict

----------------------------------------------------------------------
-- BotDuelTipGui
----------------------------------------------------------------------
-- A lost bot duel's tip, under the round-over card and gone with it: after
-- the intermission, or as soon as the player leaves the arena. The server
-- sends the cause of the killing blow; the words are `BotDuelTips`'.
----------------------------------------------------------------------

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local BotDuelTips = require(ReplicatedStorage.Shared.BotDuel.BotDuelTips)
local GameModeConstants = require(ReplicatedStorage.Shared.GameMode.GameModeConstants)
local HudConstants = require(ReplicatedStorage.Shared.Hud.HudConstants)
local HudGate = require(ReplicatedStorage.Shared.Hud.HudGate)
local HudLayoutManager = require(ReplicatedStorage.Shared.Hud.HudLayoutManager)

-- Authored at HudConstants.REFERENCE_HEIGHT, like the rest of the HUD.
local PANEL_SIZE = UDim2.fromOffset(620, 110)
local PANEL_POSITION = UDim2.fromScale(0.5, 0.76)
local PANEL_COLOR = Color3.fromRGB(20, 24, 34)
local PANEL_TRANSPARENCY = 0.15
local CORNER_RADIUS = UDim.new(0, 10)
local PADDING = UDim.new(0, 14)
local TITLE = "TIP"
local TITLE_HEIGHT = 24
local TITLE_COLOR = Color3.fromRGB(255, 205, 90)
local TITLE_TEXT_SIZE = 20
local TEXT_COLOR = Color3.fromRGB(240, 240, 245)
local TEXT_SIZE = 24

local player = Players.LocalPlayer
local remote = ReplicatedStorage.Shared.BotDuel.Remotes.BotDuelLossTip :: RemoteEvent

local screenGui = Instance.new("ScreenGui")
screenGui.Name = "BotDuelTipGui"
screenGui.ResetOnSpawn = false
screenGui.IgnoreGuiInset = true
screenGui.DisplayOrder = HudConstants.LAYERS.Modal

local panel = Instance.new("Frame")
panel.Name = "Panel"
panel.AnchorPoint = Vector2.new(0.5, 0.5)
panel.Position = PANEL_POSITION
panel.Size = PANEL_SIZE
panel.BackgroundColor3 = PANEL_COLOR
panel.BackgroundTransparency = PANEL_TRANSPARENCY
panel.BorderSizePixel = 0
panel.Visible = false
panel.Parent = screenGui
Instance.new("UICorner", panel).CornerRadius = CORNER_RADIUS

local padding = Instance.new("UIPadding")
padding.PaddingTop = PADDING
padding.PaddingBottom = PADDING
padding.PaddingLeft = PADDING
padding.PaddingRight = PADDING
padding.Parent = panel

local title = Instance.new("TextLabel")
title.Name = "Title"
title.Size = UDim2.new(1, 0, 0, TITLE_HEIGHT)
title.BackgroundTransparency = 1
title.Font = Enum.Font.GothamBold
title.Text = TITLE
title.TextColor3 = TITLE_COLOR
title.TextSize = TITLE_TEXT_SIZE
title.Parent = panel

local text = Instance.new("TextLabel")
text.Name = "Tip"
text.Position = UDim2.fromOffset(0, TITLE_HEIGHT)
text.Size = UDim2.new(1, 0, 1, -TITLE_HEIGHT)
text.BackgroundTransparency = 1
text.Font = Enum.Font.Gotham
text.TextColor3 = TEXT_COLOR
text.TextSize = TEXT_SIZE
text.TextWrapped = true
text.Parent = panel

screenGui.Parent = player:WaitForChild("PlayerGui")
-- `Enabled` is the gate's from here on; this script toggles the panel.
HudGate.bindScreenGui(screenGui, HudGate.Policy.ArenaOnly)
HudLayoutManager:attachScale(screenGui)

-- The latest tip owns the hide timer.
local shown = 0

remote.OnClientEvent:Connect(function(cause: any)
	if type(cause) ~= "string" then
		return
	end
	shown += 1
	local mine = shown
	text.Text = BotDuelTips.forCause(cause)
	panel.Visible = true
	task.delay(GameModeConstants.INTERMISSION_DURATION, function()
		if shown == mine then
			panel.Visible = false
		end
	end)
end)
