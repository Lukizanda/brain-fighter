--!strict

----------------------------------------------------------------------
-- GameStateBuilder
----------------------------------------------------------------------
-- View-only builder for the end-of-round results overlay (winner + top
-- players + next-round countdown). After a beaten boss the player's Brain score
-- takes the place of the top players, or a line says why there is none. Contains no remote wiring —
-- GameStateGui listens to GameStateChanged / ScoreUpdate and drives the
-- handle.
----------------------------------------------------------------------

local TweenService = game:GetService("TweenService")

local BrainScoreBuilder = require(script.Parent.BrainScoreBuilder)
local BrainScoreTypes = require(script.Parent.Parent.PlayerStats.BrainScoreTypes)
local GameStateConfig = require(script.Parent.GameStateConfig)
local HudKit = require(script.Parent.HudKit)
local HudTheme = require(script.Parent.HudTheme)
local RoundOutcomeCopy = require(script.Parent.RoundOutcomeCopy)
local Locale = require(script.Parent.Parent.Localization.Locale)

export type ScoreEntry = {
	kills: number,
	deaths: number,
	assists: number,
	playerName: string,
}

export type GameState = {
	screenGui: ScreenGui,
	isShown: (self: GameState) -> boolean,
	show: (self: GameState) -> (),
	hide: (self: GameState) -> (),
	-- Title + winner line from the payload's outcome id and winner name
	-- (see Hud/RoundOutcomeCopy): "BOSS DEFEATED" / "You out-spelled the professor!",
	-- "DUEL OVER" / "X wins!", and so on.
	setOutcome: (self: GameState, outcome: string?, winnerName: string?) -> (),
	setNextRoundText: (self: GameState, text: string) -> (),
	setScores: (self: GameState, scores: { [number]: ScoreEntry }, localUserId: number) -> (),
	-- The Brain score of a beaten boss, or nil for every other round. It counts up
	-- once, when the card is first on screen.
	setScore: (self: GameState, message: BrainScoreTypes.Message?) -> (),
	-- The cards after a beaten boss are larger on touch.
	setTouch: (self: GameState, isTouch: boolean) -> (),
	destroy: (self: GameState) -> (),
}

type RankedScore = { userId: number, data: ScoreEntry }

local GameStateBuilder = {}

local CENTRE = Vector2.new(0.5, 0.5)
-- Draw order inside the card's footprint: the banner over the card.
local Z_CARD = 1
local Z_BANNER = 2
local Z_CONTENT = 3

-- Ink text on the cream card or a white row: no outline.
local function inkLabel(name: string, font: Enum.Font, size: number, color: Color3): TextLabel
	local label = HudKit.label({ name = name, font = font, size = size, color = color, stroke = 0 })
	label.TextTruncate = Enum.TextTruncate.AtEnd
	return label
end

local function newRankBadge(rank: number, parent: Instance)
	local badge = Instance.new("Frame")
	badge.Name = "Badge"
	badge.AnchorPoint = Vector2.new(0, 0.5)
	badge.Position = UDim2.new(0, GameStateConfig.ROW_PADDING, 0.5, 0)
	badge.Size = UDim2.fromOffset(GameStateConfig.BADGE_SIZE, GameStateConfig.BADGE_SIZE)
	badge.BackgroundColor3 = GameStateConfig.BADGE_COLORS[rank] or GameStateConfig.BADGE_OTHER_COLOR
	badge.BorderSizePixel = 0
	badge.ZIndex = Z_CONTENT
	Instance.new("UICorner", badge).CornerRadius = HudTheme.RADIUS_PILL
	local rim = Instance.new("UIStroke")
	rim.Color = GameStateConfig.INK
	rim.Thickness = GameStateConfig.BADGE_RIM
	rim.Parent = badge

	local number = HudKit.label({ text = tostring(rank), size = GameStateConfig.BADGE_TEXT_SIZE, autoLocalize = false })
	number.Parent = badge
	badge.Parent = parent
end

-- `onBeat` is told as each part of a Brain score lands.
function GameStateBuilder.build(onBeat: BrainScoreBuilder.OnBeat?): GameState
	local screenGui = Instance.new("ScreenGui")
	screenGui.Name = "GameStateGui"
	screenGui.ResetOnSpawn = false
	screenGui.IgnoreGuiInset = true
	screenGui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling

	local overlay = HudKit.dimmer(screenGui)
	overlay.Name = "Overlay"
	overlay.BackgroundTransparency = 1
	overlay.Visible = false

	-- Scales the card about the middle of the screen. Its own UIScale is popIn's.
	local stage = Instance.new("Frame")
	stage.Name = "Stage"
	stage.AnchorPoint = CENTRE
	stage.Position = UDim2.fromScale(0.5, 0.5)
	stage.Size = UDim2.fromScale(1, 1)
	stage.BackgroundTransparency = 1
	stage.Parent = overlay
	local stageScale = Instance.new("UIScale")
	stageScale.Parent = stage

	local centerFrame = Instance.new("Frame")
	centerFrame.Name = "CenterFrame"
	centerFrame.Size = GameStateConfig.CENTER_SIZE
	centerFrame.Position = UDim2.fromScale(0.5, 0.5)
	centerFrame.AnchorPoint = CENTRE
	centerFrame.BackgroundTransparency = 1
	centerFrame.Parent = stage

	local card = HudKit.panel({
		name = "Card",
		variant = "card",
		radius = GameStateConfig.CARD_RADIUS,
		size = UDim2.new(1, 0, 1, -GameStateConfig.CARD_TOP_OFFSET),
		highlight = false,
	})
	card.gui.Position = UDim2.fromOffset(0, GameStateConfig.CARD_TOP_OFFSET)
	card.gui.ZIndex = Z_CARD
	card.gui.Parent = centerFrame

	local banner = HudKit.panel({
		name = "Banner",
		variant = "panel",
		radius = GameStateConfig.BANNER_RADIUS,
		size = GameStateConfig.BANNER_SIZE,
	})
	banner.gui.AnchorPoint = CENTRE
	banner.gui.Position = UDim2.new(0.5, 0, 0, GameStateConfig.BANNER_CENTRE_Y)
	banner.gui.Rotation = GameStateConfig.BANNER_TILT_DEG
	banner.gui.ZIndex = Z_BANNER
	banner.gui.Parent = centerFrame

	local roundOverLabel = HudKit.label({
		name = "Title",
		text = RoundOutcomeCopy.titleFor(nil),
		size = GameStateConfig.TITLE_TEXT_SIZE,
		color = GameStateConfig.TITLE_COLOR,
	})
	roundOverLabel.AnchorPoint = CENTRE
	roundOverLabel.Position = UDim2.fromScale(0.5, 0.5)
	roundOverLabel.Size = UDim2.new(1, -GameStateConfig.BANNER_TEXT_INSET, 1, 0)
	-- A longer translation shrinks to the banner rather than spilling off it.
	HudKit.fitText(roundOverLabel, GameStateConfig.TITLE_TEXT_SIZE)
	roundOverLabel.Parent = banner.face

	local content = Instance.new("Frame")
	content.Name = "Content"
	content.Size = UDim2.fromScale(1, 1)
	content.BackgroundTransparency = 1
	content.ZIndex = Z_CONTENT
	content.Parent = card.face

	local centerLayout = Instance.new("UIListLayout")
	centerLayout.SortOrder = Enum.SortOrder.LayoutOrder
	centerLayout.Padding = GameStateConfig.CONTENT_LIST_PADDING
	centerLayout.HorizontalAlignment = Enum.HorizontalAlignment.Center
	centerLayout.Parent = content

	local centerPadding = Instance.new("UIPadding")
	centerPadding.PaddingTop = GameStateConfig.CONTENT_PADDING_TOP
	centerPadding.PaddingBottom = GameStateConfig.CONTENT_PADDING_BOTTOM
	centerPadding.PaddingLeft = GameStateConfig.CONTENT_PADDING_SIDE
	centerPadding.PaddingRight = GameStateConfig.CONTENT_PADDING_SIDE
	centerPadding.Parent = content

	local winnerLabel = inkLabel("Winner", GameStateConfig.WINNER_FONT, GameStateConfig.WINNER_TEXT_SIZE, GameStateConfig.WINNER_COLOR)
	winnerLabel.Size = UDim2.new(1, 0, 0, GameStateConfig.WINNER_HEIGHT)
	winnerLabel.LayoutOrder = 1
	winnerLabel.Parent = content

	local noteLabel = inkLabel("ScoreNote", GameStateConfig.WINNER_FONT, GameStateConfig.NOTE_TEXT_SIZE, GameStateConfig.WINNER_COLOR)
	noteLabel.Size = UDim2.new(1, 0, 0, GameStateConfig.NOTE_HEIGHT)
	noteLabel.TextWrapped = true
	noteLabel.LayoutOrder = 2
	noteLabel.Visible = false
	HudKit.fitText(noteLabel, GameStateConfig.NOTE_TEXT_SIZE)
	noteLabel.Parent = content

	local scoreView = BrainScoreBuilder.build()
	scoreView.gui.LayoutOrder = 3
	scoreView.gui.Visible = false
	scoreView.gui.Parent = content

	local topPlayersFrame = Instance.new("Frame")
	topPlayersFrame.Name = "TopPlayers"
	topPlayersFrame.Size = UDim2.new(1, 0, 0, GameStateConfig.TOP_PLAYERS_HEIGHT)
	topPlayersFrame.BackgroundTransparency = 1
	topPlayersFrame.LayoutOrder = 4
	topPlayersFrame.Parent = content

	local topPlayersLayout = Instance.new("UIListLayout")
	topPlayersLayout.SortOrder = Enum.SortOrder.LayoutOrder
	topPlayersLayout.Padding = GameStateConfig.TOP_PLAYERS_LIST_PADDING
	topPlayersLayout.Parent = topPlayersFrame

	local nextRoundLabel = inkLabel("NextRound", GameStateConfig.NEXT_ROUND_FONT, GameStateConfig.NEXT_ROUND_TEXT_SIZE, GameStateConfig.NEXT_ROUND_TEXT_COLOR)
	nextRoundLabel.Size = UDim2.new(1, 0, 0, GameStateConfig.NEXT_ROUND_HEIGHT)
	nextRoundLabel.LayoutOrder = 5
	nextRoundLabel.Parent = content

	local currentScores: { [number]: ScoreEntry } = {}
	local currentLocalUserId = 0

	local function refreshTopPlayers()
		for _, child in topPlayersFrame:GetChildren() do
			if child:IsA("Frame") then child:Destroy() end
		end

		local sorted: { RankedScore } = {}
		for userId, data in currentScores do
			table.insert(sorted, { userId = userId, data = data })
		end
		table.sort(sorted, function(a: RankedScore, b: RankedScore): boolean
			return a.data.kills > b.data.kills
		end)

		local maxShow = math.min(#sorted, GameStateConfig.TOP_PLAYERS_MAX_SHOWN)
		for rank = 1, maxShow do
			local entry = sorted[rank]
			local data = entry.data
			local isLocal = entry.userId == currentLocalUserId
			local color = if isLocal then GameStateConfig.ROW_LOCAL_COLOR else GameStateConfig.ROW_COLOR

			local row = HudKit.panel({
				name = "Row",
				size = UDim2.new(1, 0, 0, GameStateConfig.TOP_PLAYERS_ROW_HEIGHT),
				radius = GameStateConfig.ROW_RADIUS,
				edge = 0,
				highlight = false,
			})
			row:setColors({ top = color, body = color, edge = color, text = GameStateConfig.ROW_TEXT_COLOR })
			row.stroke.Thickness = GameStateConfig.ROW_RIM
			row.gui.LayoutOrder = rank
			row.gui.Parent = topPlayersFrame

			newRankBadge(rank, row.face)

			local nameLeft = GameStateConfig.ROW_PADDING * 2 + GameStateConfig.BADGE_SIZE
			local nameLabel = inkLabel("PlayerName", GameStateConfig.ROW_FONT, GameStateConfig.NAME_TEXT_SIZE, GameStateConfig.ROW_TEXT_COLOR)
			nameLabel.Position = UDim2.fromOffset(nameLeft, 0)
			nameLabel.Size = UDim2.new(1, -(nameLeft + GameStateConfig.STATS_WIDTH + GameStateConfig.ROW_PADDING * 2), 1, 0)
			nameLabel.TextXAlignment = Enum.TextXAlignment.Left
			nameLabel.AutoLocalize = false
			nameLabel.Text = data.playerName
			nameLabel.Parent = row.face

			local statsLabel = inkLabel("Stats", GameStateConfig.ROW_FONT, GameStateConfig.STATS_TEXT_SIZE, GameStateConfig.ROW_TEXT_COLOR)
			statsLabel.AnchorPoint = Vector2.new(1, 0)
			statsLabel.Position = UDim2.new(1, -GameStateConfig.ROW_PADDING, 0, 0)
			statsLabel.Size = UDim2.new(0, GameStateConfig.STATS_WIDTH, 1, 0)
			statsLabel.TextXAlignment = Enum.TextXAlignment.Right
			statsLabel.Text = Locale.format(GameStateConfig.STATS_FORMAT, { data.kills, data.deaths, data.assists })
			statsLabel.Parent = row.face
		end
	end

	local currentMessage: BrainScoreTypes.Message? = nil
	local isOnTouch = false
	local hasPlayed = false

	local function refreshScale()
		stageScale.Scale = if currentMessage and isOnTouch then GameStateConfig.TOUCH_SCALE else 1
	end

	-- A card the HUD gate holds back is not on screen yet.
	local function playScore()
		if currentMessage and currentMessage.score and not hasPlayed and overlay.Visible and screenGui.Enabled then
			hasPlayed = true
			scoreView:play(onBeat)
		end
	end

	local handle: GameState = {
		screenGui = screenGui,
		isShown = function(_self: GameState): boolean
			return overlay.Visible
		end,
		show = function(_self: GameState)
			overlay.Visible = true
			overlay.BackgroundTransparency = 1
			TweenService:Create(overlay, TweenInfo.new(GameStateConfig.SHOW_HIDE_TWEEN_SEC), {
				BackgroundTransparency = HudTheme.TRANSPARENCY.DIM,
			}):Play()
			refreshTopPlayers()
			HudKit.popIn(centerFrame)
			playScore()
		end,
		hide = function(_self: GameState)
			local tween = TweenService:Create(overlay, TweenInfo.new(GameStateConfig.SHOW_HIDE_TWEEN_SEC), { BackgroundTransparency = 1 })
			tween:Play()
			tween.Completed:Wait()
			overlay.Visible = false
		end,
		setOutcome = function(_self: GameState, outcome: string?, winnerName: string?)
			roundOverLabel.Text = RoundOutcomeCopy.titleFor(outcome)
			winnerLabel.Text = RoundOutcomeCopy.winnerLineFor(outcome, winnerName)
			-- A line naming a player is never auto-translated.
			winnerLabel.AutoLocalize = winnerName == nil
		end,
		setNextRoundText = function(_self: GameState, text: string)
			nextRoundLabel.Text = text
		end,
		setScores = function(_self: GameState, scores: { [number]: ScoreEntry }, localUserId: number)
			currentScores = scores
			currentLocalUserId = localUserId
			if overlay.Visible then
				refreshTopPlayers()
			end
		end,
		setScore = function(_self: GameState, message: BrainScoreTypes.Message?)
			if message == currentMessage then
				return
			end
			currentMessage = message
			hasPlayed = false
			scoreView:stop()
			local score = message and message.score
			local refusal = message and message.refusal
			if score then
				scoreView:setScore(score)
			end
			noteLabel.Text = if refusal then BrainScoreBuilder.refusalText(refusal) else ""
			noteLabel.Visible = refusal ~= nil
			scoreView.gui.Visible = score ~= nil
			topPlayersFrame.Visible = score == nil
			centerFrame.Size = if score then GameStateConfig.SCORE_CENTER_SIZE
				elseif refusal then GameStateConfig.NOTE_CENTER_SIZE
				else GameStateConfig.CENTER_SIZE
			refreshScale()
			playScore()
		end,
		setTouch = function(_self: GameState, isTouch: boolean)
			isOnTouch = isTouch
			refreshScale()
		end,
		destroy = function(self: GameState)
			self.screenGui:Destroy()
		end,
	}

	return handle
end

return GameStateBuilder
