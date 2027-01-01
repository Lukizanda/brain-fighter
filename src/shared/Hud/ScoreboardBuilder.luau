--!strict

----------------------------------------------------------------------
-- ScoreboardBuilder
----------------------------------------------------------------------
-- View-only builder for the Tab-to-open scoreboard. Contains no input or
-- remote wiring — ScoreboardGui owns the toggle key and the ScoreUpdate
-- remote, and calls `setVisible` / `setScores`.
----------------------------------------------------------------------

local HudKit = require(script.Parent.HudKit)
local HudTheme = require(script.Parent.HudTheme)
local ScoreboardConfig = require(script.Parent.ScoreboardConfig)
local Locale = require(script.Parent.Parent.Localization.Locale)

export type ScoreEntry = {
	kills: number,
	deaths: number,
	assists: number,
	playerName: string,
}

export type Scoreboard = {
	screenGui: ScreenGui,
	setVisible: (self: Scoreboard, visible: boolean) -> (),
	setScores: (self: Scoreboard, scores: { [number]: ScoreEntry }, localUserId: number) -> (),
	destroy: (self: Scoreboard) -> (),
}

type RankedScore = { userId: number, data: ScoreEntry }

local ScoreboardBuilder = {}

local CENTRE = Vector2.new(0.5, 0.5)
local Z_CONTENT = 3

-- Ink text on the cream card or a white row: no outline.
local function inkLabel(text: string, size: number, color: Color3): TextLabel
	local label = HudKit.label({ text = text, size = size, color = color, stroke = 0 })
	label.TextTruncate = Enum.TextTruncate.AtEnd
	return label
end

local function newRankBadge(rank: number, parent: Instance)
	local badge = Instance.new("Frame")
	badge.Name = "Badge"
	badge.AnchorPoint = Vector2.new(0, 0.5)
	badge.Position = UDim2.new(0, ScoreboardConfig.ROW_PADDING, 0.5, 0)
	badge.Size = UDim2.fromOffset(ScoreboardConfig.BADGE_SIZE, ScoreboardConfig.BADGE_SIZE)
	badge.BackgroundColor3 = ScoreboardConfig.BADGE_COLORS[rank] or ScoreboardConfig.BADGE_OTHER_COLOR
	badge.BorderSizePixel = 0
	badge.ZIndex = Z_CONTENT
	Instance.new("UICorner", badge).CornerRadius = HudTheme.RADIUS_PILL
	local rim = Instance.new("UIStroke")
	rim.Color = ScoreboardConfig.INK
	rim.Thickness = ScoreboardConfig.BADGE_RIM
	rim.Parent = badge

	local number = HudKit.label({ text = tostring(rank), size = ScoreboardConfig.BADGE_TEXT_SIZE, autoLocalize = false })
	number.Parent = badge
	badge.Parent = parent
end

function ScoreboardBuilder.build(): Scoreboard
	local screenGui = Instance.new("ScreenGui")
	screenGui.Name = "ScoreboardGui"
	screenGui.ResetOnSpawn = false
	screenGui.IgnoreGuiInset = true
	screenGui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling

	local dimmer = HudKit.dimmer(screenGui)
	dimmer.Visible = false

	local card = HudKit.panel({
		name = "ScoreboardPanel",
		variant = "card",
		radius = ScoreboardConfig.PANEL_RADIUS,
		size = ScoreboardConfig.PANEL_SIZE,
		highlight = false,
	})
	local panel = card.gui
	panel.Position = UDim2.fromScale(0.5, 0.5)
	panel.AnchorPoint = CENTRE
	panel.Visible = false
	panel.Parent = screenGui

	local content = Instance.new("Frame")
	content.Name = "Content"
	content.Size = UDim2.fromScale(1, 1)
	content.BackgroundTransparency = 1
	content.ZIndex = Z_CONTENT
	content.Parent = card.face

	local panelPadding = Instance.new("UIPadding")
	panelPadding.PaddingTop = ScoreboardConfig.PADDING_Y
	panelPadding.PaddingBottom = ScoreboardConfig.PADDING_Y
	panelPadding.PaddingLeft = ScoreboardConfig.PADDING_X
	panelPadding.PaddingRight = ScoreboardConfig.PADDING_X
	panelPadding.Parent = content

	local title = HudKit.label({
		name = "Title",
		text = Locale.text(ScoreboardConfig.TITLE_TEXT),
		size = ScoreboardConfig.TITLE_TEXT_SIZE,
		color = ScoreboardConfig.TITLE_COLOR,
	})
	title.Size = UDim2.new(1, 0, 0, ScoreboardConfig.TITLE_HEIGHT)
	title.Parent = content

	local headerTop = ScoreboardConfig.TITLE_HEIGHT + ScoreboardConfig.SECTION_GAP
	-- Inset like the rows are, so each heading sits over its column.
	local headerFrame = Instance.new("Frame")
	headerFrame.Name = "Header"
	headerFrame.Size = UDim2.new(1, -ScoreboardConfig.ROW_RIM * 2, 0, ScoreboardConfig.HEADER_HEIGHT)
	headerFrame.Position = UDim2.fromOffset(ScoreboardConfig.ROW_RIM, headerTop)
	headerFrame.BackgroundTransparency = 1
	headerFrame.Parent = content

	local xOffset = 0
	for i, headerText in ScoreboardConfig.HEADERS do
		local label = inkLabel(Locale.text(headerText), ScoreboardConfig.HEADER_TEXT_SIZE, ScoreboardConfig.HEADER_TEXT_COLOR)
		label.Size = UDim2.fromScale(ScoreboardConfig.COLUMN_WIDTHS[i], 1)
		label.Position = UDim2.fromScale(xOffset, 0)
		label.Parent = headerFrame
		xOffset += ScoreboardConfig.COLUMN_WIDTHS[i]
	end

	local rowsTop = headerTop + ScoreboardConfig.HEADER_HEIGHT + ScoreboardConfig.SECTION_GAP
	local rowsScroll = Instance.new("ScrollingFrame")
	rowsScroll.Name = "Rows"
	rowsScroll.Size = UDim2.new(1, 0, 1, -rowsTop)
	rowsScroll.Position = UDim2.fromOffset(0, rowsTop)
	rowsScroll.BackgroundTransparency = 1
	rowsScroll.BorderSizePixel = 0
	rowsScroll.ScrollBarThickness = ScoreboardConfig.SCROLL_BAR_THICKNESS
	rowsScroll.ScrollBarImageColor3 = ScoreboardConfig.INK
	rowsScroll.CanvasSize = UDim2.fromScale(0, 0)
	rowsScroll.AutomaticCanvasSize = Enum.AutomaticSize.Y
	rowsScroll.Parent = content

	local rowsLayout = Instance.new("UIListLayout")
	rowsLayout.SortOrder = Enum.SortOrder.LayoutOrder
	rowsLayout.Padding = ScoreboardConfig.ROW_GAP
	rowsLayout.Parent = rowsScroll

	-- Room for the rows' outlines, which the scrolling frame would clip.
	local rowsPadding = Instance.new("UIPadding")
	rowsPadding.PaddingTop = UDim.new(0, ScoreboardConfig.ROW_RIM)
	rowsPadding.PaddingBottom = UDim.new(0, ScoreboardConfig.ROW_RIM)
	rowsPadding.PaddingLeft = UDim.new(0, ScoreboardConfig.ROW_RIM)
	rowsPadding.PaddingRight = UDim.new(0, ScoreboardConfig.ROW_RIM)
	rowsPadding.Parent = rowsScroll

	local function refreshRows(scores: { [number]: ScoreEntry }, localUserId: number)
		for _, child in rowsScroll:GetChildren() do
			if child:IsA("Frame") then
				child:Destroy()
			end
		end

		local sorted: { RankedScore } = {}
		for userId, data in scores do
			table.insert(sorted, { userId = userId, data = data })
		end
		table.sort(sorted, function(a: RankedScore, b: RankedScore): boolean
			return a.data.kills > b.data.kills
		end)

		for rank, entry in sorted do
			local data = entry.data
			local isLocal = entry.userId == localUserId
			local color = if isLocal then ScoreboardConfig.ROW_LOCAL_COLOR else ScoreboardConfig.ROW_COLOR

			local row = HudKit.panel({
				name = "Row",
				size = UDim2.new(1, 0, 0, ScoreboardConfig.ROW_HEIGHT),
				radius = ScoreboardConfig.ROW_RADIUS,
				edge = 0,
				highlight = false,
			})
			row:setColors({ top = color, body = color, edge = color, text = ScoreboardConfig.ROW_TEXT_COLOR })
			row.stroke.Thickness = ScoreboardConfig.ROW_RIM
			row.gui.LayoutOrder = rank
			row.gui.Parent = rowsScroll

			newRankBadge(rank, row.face)

			local kd = data.deaths > 0 and string.format("%.1f", data.kills / data.deaths) or tostring(data.kills)
			local values = { data.playerName, tostring(data.kills), tostring(data.deaths), tostring(data.assists), kd }

			local x = 0
			for i, value in values do
				local isName = i == 1
				local size = if isName then ScoreboardConfig.ROW_NAME_TEXT_SIZE else ScoreboardConfig.ROW_VALUE_TEXT_SIZE
				local label = inkLabel(value, size, ScoreboardConfig.ROW_TEXT_COLOR)
				label.Font = ScoreboardConfig.ROW_FONT
				label.Size = UDim2.fromScale(ScoreboardConfig.COLUMN_WIDTHS[i], 1)
				label.Position = UDim2.fromScale(x, 0)
				-- Names and digits.
				label.AutoLocalize = false
				label.TextXAlignment = if isName then Enum.TextXAlignment.Left else Enum.TextXAlignment.Center
				label.Parent = row.face

				if isName then
					local padding = Instance.new("UIPadding")
					padding.PaddingLeft = UDim.new(0, ScoreboardConfig.ROW_PADDING * 2 + ScoreboardConfig.BADGE_SIZE)
					padding.Parent = label
				end

				x += ScoreboardConfig.COLUMN_WIDTHS[i]
			end
		end
	end

	local lastScores: { [number]: ScoreEntry } = {}
	local lastLocalUserId = 0

	local handle: Scoreboard = {
		screenGui = screenGui,
		setVisible = function(_self: Scoreboard, visible: boolean)
			dimmer.Visible = visible
			panel.Visible = visible
			if visible then
				refreshRows(lastScores, lastLocalUserId)
			end
		end,
		setScores = function(_self: Scoreboard, scores: { [number]: ScoreEntry }, localUserId: number)
			lastScores = scores
			lastLocalUserId = localUserId
			if panel.Visible then
				refreshRows(scores, localUserId)
			end
		end,
		destroy = function(self: Scoreboard)
			self.screenGui:Destroy()
		end,
	}

	return handle
end

return ScoreboardBuilder
