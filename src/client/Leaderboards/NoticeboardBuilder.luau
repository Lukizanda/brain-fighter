--!strict

----------------------------------------------------------------------
-- NoticeboardBuilder — draws on a noticeboard's felt and papers
----------------------------------------------------------------------
-- Pure view code. Every row is built once and then only rewritten.
----------------------------------------------------------------------

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local HudKit = require(ReplicatedStorage.Shared.Hud.HudKit)
local LeaderboardConstants = require(ReplicatedStorage.Shared.Leaderboards.LeaderboardConstants)
local LeaderboardTypes = require(ReplicatedStorage.Shared.Leaderboards.LeaderboardTypes)
local Locale = require(ReplicatedStorage.Shared.Localization.Locale)

local BoardText = require(script.Parent.BoardText)
local Config = require(script.Parent.NoticeboardConfig)

local HALF = 0.5
local Z_BACK, Z_RIBBON, Z_FACE, Z_TEXT = 1, 2, 3, 4
local LEFT, RIGHT = Enum.TextXAlignment.Left, Enum.TextXAlignment.Right

export type Header = { gui: SurfaceGui }
export type Paper = {
	gui: SurfaceGui,
	-- Nil rows: the board is loading.
	setRows: (self: Paper, rows: { BoardText.Row }?) -> (),
	setOwnLine: (self: Paper, text: BoardText.OwnText) -> (),
}

type RowView = {
	frame: Frame,
	highlight: Frame,
	rank: TextLabel,
	medal: Frame,
	medalFace: Frame,
	medalRim: UIStroke,
	medalText: TextLabel,
	ribbons: { Frame },
	avatar: ImageLabel,
	name: TextLabel,
	with: TextLabel,
	value: TextLabel,
	open: TextLabel,
}

local NoticeboardBuilder = {}

local function newGui(name: string): SurfaceGui
	local gui = Instance.new("SurfaceGui")
	gui.Name = name
	gui.Face = Enum.NormalId.Front
	gui.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
	gui.PixelsPerStud = Config.PIXELS_PER_STUD
	gui.MaxDistance = Config.MAX_DISTANCE
	gui.LightInfluence = Config.LIGHT_INFLUENCE
	gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
	gui.ResetOnSpawn = false
	-- Only to be read: it never takes a tap meant for a letter.
	gui.Active = false
	return gui
end

local function newLabel(
	parent: Instance,
	name: string,
	size: number,
	color: Color3,
	align: Enum.TextXAlignment,
	autoLocalize: boolean
): TextLabel
	local label = HudKit.label({
		name = name,
		size = size,
		font = Config.FONT,
		color = color,
		stroke = 0,
		xAlign = align,
		autoLocalize = autoLocalize,
	})
	label.ZIndex = Z_TEXT
	label.Parent = parent
	return label
end

local function newFrame(parent: Instance, name: string, color: Color3, zIndex: number, radius: UDim?): Frame
	local frame = Instance.new("Frame")
	frame.Name = name
	frame.BackgroundColor3 = color
	frame.BorderSizePixel = 0
	frame.ZIndex = zIndex
	if radius then
		local corner = Instance.new("UICorner")
		corner.CornerRadius = radius
		corner.Parent = frame
	end
	frame.Parent = parent
	return frame
end

local ROUND = UDim.new(HALF, 0)

----------------------------------------------------------------------
-- The felt
----------------------------------------------------------------------

function NoticeboardBuilder.buildHeader(spec: Config.BoardSpec): Header
	local gui = newGui(`{spec.model}_Header`)

	local title = newLabel(gui, "Title", Config.TITLE_SIZE, Config.WHITE, LEFT, true)
	title.Position = UDim2.fromOffset(Config.HEADER_X, Config.HEADER_Y)
	title.Size = UDim2.new(Config.HEADER_TITLE_SHARE, -Config.HEADER_X, 0, Config.HEADER_HEIGHT)
	title.Text = Locale.text(spec.title)
	HudKit.fitText(title, Config.TITLE_SIZE)

	if spec.note then
		local note = newLabel(gui, "Note", Config.NOTE_SIZE, Config.WHITE, RIGHT, true)
		note.Position = UDim2.new(Config.HEADER_TITLE_SHARE, 0, 0, Config.HEADER_Y)
		note.Size = UDim2.new(1 - Config.HEADER_TITLE_SHARE, -Config.HEADER_X, 0, Config.HEADER_HEIGHT)
		note.Text = Locale.text(spec.note)
		HudKit.fitText(note, Config.NOTE_SIZE)
	end

	return { gui = gui }
end

----------------------------------------------------------------------
-- A paper
----------------------------------------------------------------------

local function buildRow(parent: Instance, index: number): RowView
	local frame = Instance.new("Frame")
	frame.Name = "Row_" .. index
	frame.BackgroundTransparency = 1
	frame.Position = UDim2.fromOffset(Config.PAD_X, Config.ROWS_Y + (index - 1) * Config.ROW_HEIGHT)
	frame.Size = UDim2.new(1, -2 * Config.PAD_X, 0, Config.ROW_HEIGHT)
	frame.Visible = false
	frame.Parent = parent

	local highlight = newFrame(frame, "Viewer", Config.VIEWER_ROW_COLOR, Z_BACK, UDim.new(0, Config.ROW_RADIUS))
	highlight.Position = UDim2.fromOffset(-Config.VIEWER_ROW_OVERHANG, 0)
	highlight.Size = UDim2.new(1, 2 * Config.VIEWER_ROW_OVERHANG, 1, 0)

	local rank = newLabel(frame, "Rank", Config.ROW_TEXT_SIZE, Config.INK, Enum.TextXAlignment.Center, false)
	rank.Size = UDim2.new(0, Config.RANK_WIDTH, 1, 0)

	local medal = Instance.new("Frame")
	medal.Name = "Medal"
	medal.BackgroundTransparency = 1
	medal.Size = UDim2.new(0, Config.RANK_WIDTH, 1, 0)
	medal.ZIndex = Z_RIBBON
	medal.Parent = frame

	local ribbons: { Frame } = {}
	for _, side in { -1, 1 } do
		local ribbon = newFrame(medal, "Ribbon", Config.INK, Z_RIBBON)
		ribbon.AnchorPoint = Vector2.new(HALF, HALF)
		ribbon.Position = UDim2.new(HALF, side * Config.RIBBON_X, 0, Config.RIBBON_Y)
		ribbon.Size = UDim2.fromOffset(Config.RIBBON_SIZE.X, Config.RIBBON_SIZE.Y)
		ribbon.Rotation = -side * Config.RIBBON_TILT
		table.insert(ribbons, ribbon)
	end

	local face = newFrame(medal, "Face", Config.WHITE, Z_FACE, ROUND)
	face.AnchorPoint = Vector2.new(HALF, 0)
	face.Position = UDim2.new(HALF, 0, 0, Config.MEDAL_Y)
	face.Size = UDim2.fromOffset(Config.MEDAL_SIZE, Config.MEDAL_SIZE)
	local rim = Instance.new("UIStroke")
	rim.Thickness = Config.MEDAL_RIM
	rim.Parent = face
	local medalText = newLabel(face, "Number", Config.MEDAL_TEXT_SIZE, Config.WHITE, Enum.TextXAlignment.Center, false)

	local avatar = Instance.new("ImageLabel")
	avatar.Name = "Avatar"
	avatar.AnchorPoint = Vector2.new(0, HALF)
	avatar.Position = UDim2.new(0, Config.AVATAR_X, HALF, 0)
	avatar.Size = UDim2.fromOffset(Config.AVATAR_SIZE, Config.AVATAR_SIZE)
	avatar.BackgroundColor3 = Config.AVATAR_BACK
	avatar.BorderSizePixel = 0
	avatar.ZIndex = Z_FACE
	local avatarCorner = Instance.new("UICorner")
	avatarCorner.CornerRadius = ROUND
	avatarCorner.Parent = avatar
	avatar.Parent = frame

	local name = newLabel(frame, "PlayerName", Config.ROW_TEXT_SIZE, Config.INK, LEFT, false)
	name.Position = UDim2.fromOffset(Config.NAME_X, 0)
	name.Size = UDim2.new(1, -Config.NAME_X - Config.VALUE_WIDTH - Config.NAME_GAP, 1, 0)
	name.TextTruncate = Enum.TextTruncate.AtEnd

	local with = newLabel(frame, "With", Config.WITH_TEXT_SIZE, Config.INK, LEFT, false)
	with.Position = UDim2.fromOffset(Config.NAME_X, Config.WITH_Y)
	with.Size = UDim2.new(1, -Config.NAME_X - Config.VALUE_WIDTH - Config.NAME_GAP, 0, Config.WITH_HEIGHT)
	with.TextTransparency = Config.WITH_TRANSPARENCY
	with.TextTruncate = Enum.TextTruncate.AtEnd

	local value = newLabel(frame, "Value", Config.ROW_TEXT_SIZE, Config.INK, RIGHT, false)
	value.AnchorPoint = Vector2.new(1, 0)
	value.Position = UDim2.fromScale(1, 0)
	value.Size = UDim2.new(0, Config.VALUE_WIDTH, 1, 0)

	local open = newLabel(frame, "Open", Config.OPEN_TEXT_SIZE, Config.INK, LEFT, true)
	open.Position = UDim2.fromOffset(Config.OPEN_X, 0)
	open.Size = UDim2.new(1, -Config.OPEN_X, 1, 0)
	open.TextTransparency = Config.OPEN_TRANSPARENCY
	open.Text = Locale.text(Config.OPEN_SPOT)

	return {
		frame = frame,
		highlight = highlight,
		rank = rank,
		medal = medal,
		medalFace = face,
		medalRim = rim,
		medalText = medalText,
		ribbons = ribbons,
		avatar = avatar,
		name = name,
		with = with,
		value = value,
		open = open,
	}
end

local function writeRow(view: RowView, row: BoardText.Row)
	local rankText = tostring(row.rank)
	local medal = if row.medal then Config.MEDALS[row.medal] else nil
	view.rank.Visible = medal == nil
	view.medal.Visible = medal ~= nil
	view.rank.Text = rankText
	if medal then
		view.medalText.Text = rankText
		view.medalFace.BackgroundColor3 = medal.face
		view.medalRim.Color = medal.edge
		for _, ribbon in view.ribbons do
			ribbon.BackgroundColor3 = medal.edge
		end
	end

	local isPlayer = row.kind == "player"
	view.avatar.Visible = isPlayer
	view.name.Visible = isPlayer
	view.value.Visible = isPlayer
	view.with.Visible = row.kind == "player" and row.with ~= nil
	view.open.Visible = not isPlayer
	if row.kind == "player" then
		view.highlight.Visible = row.isViewer
		view.name.Text = row.name
		view.with.Text = row.with or ""
		local isAbove = row.with ~= nil
		view.name.TextSize = if isAbove then Config.NAME_ABOVE_TEXT_SIZE else Config.ROW_TEXT_SIZE
		view.name.Size = UDim2.new(view.name.Size.X, if isAbove then UDim.new(0, Config.NAME_ABOVE_HEIGHT) else UDim.new(1, 0))
		view.value.Text = row.value
		-- Studio's test players have ids below 1 and no picture.
		view.avatar.Image = if row.userId > 0 then string.format(Config.AVATAR_IMAGE, row.userId) else ""
	else
		view.highlight.Visible = false
	end
	view.frame.Visible = true
end

function NoticeboardBuilder.buildPaper(spec: Config.BoardSpec, ranking: LeaderboardTypes.RankingId): Paper
	local gui = newGui(`{spec.model}_{ranking}`)
	local heading = Config.HEADINGS[ranking]
	local width = UDim2.new(1, -2 * Config.PAD_X, 0, 0)

	local title = newLabel(gui, "Heading", Config.HEADING_SIZE, Config.INK, LEFT, true)
	title.Position = UDim2.fromOffset(Config.PAD_X, Config.HEADING_Y)
	title.Size = width + UDim2.fromOffset(0, Config.HEADING_HEIGHT)
	title.Text = Locale.text(heading.title)
	HudKit.fitText(title, Config.HEADING_SIZE)

	local rule = newLabel(gui, "Rule", Config.RULE_SIZE, Config.INK, LEFT, true)
	rule.Position = UDim2.fromOffset(Config.PAD_X, Config.RULE_Y)
	rule.Size = width + UDim2.fromOffset(0, Config.RULE_HEIGHT)
	rule.TextTransparency = Config.RULE_TRANSPARENCY
	rule.Text = Locale.text(heading.rule)
	HudKit.fitText(rule, Config.RULE_SIZE)

	local rowViews: { RowView } = {}
	for index = 1, LeaderboardConstants.ROW_COUNT do
		rowViews[index] = buildRow(gui, index)
	end

	local loading = newLabel(gui, "Loading", Config.LOADING_SIZE, Config.INK, Enum.TextXAlignment.Center, true)
	loading.Position = UDim2.fromOffset(Config.PAD_X, Config.ROWS_Y)
	loading.Size = width + UDim2.fromOffset(0, LeaderboardConstants.ROW_COUNT * Config.ROW_HEIGHT)
	loading.TextTransparency = Config.OPEN_TRANSPARENCY
	loading.Text = Locale.text(Config.LOADING)

	local own = newFrame(gui, "OwnLine", Config.OWN_COLOR, Z_BACK, UDim.new(0, Config.OWN_RADIUS))
	own.Position = UDim2.fromOffset(Config.PAD_X, Config.OWN_Y)
	own.Size = width + UDim2.fromOffset(0, Config.OWN_HEIGHT)
	local padding = Instance.new("UIPadding")
	padding.PaddingLeft = UDim.new(0, Config.OWN_PAD_X)
	padding.PaddingRight = UDim.new(0, Config.OWN_PAD_X)
	padding.Parent = own
	local left = newLabel(own, "Best", Config.OWN_TEXT_SIZE, Config.WHITE, LEFT, true)
	local right = newLabel(own, "Gap", Config.OWN_TEXT_SIZE, Config.WHITE, RIGHT, true)
	right.AnchorPoint = Vector2.new(1, 0)
	right.Position = UDim2.fromScale(1, 0)
	local halfWidth = UDim2.new(HALF, -Config.OWN_GAP * HALF, 1, 0)
	left.Size = halfWidth
	right.Size = halfWidth
	HudKit.fitText(left, Config.OWN_TEXT_SIZE)
	HudKit.fitText(right, Config.OWN_TEXT_SIZE)

	local paper = { gui = gui } :: Paper

	function paper:setRows(rows: { BoardText.Row }?)
		loading.Visible = rows == nil
		for index, view in rowViews do
			if rows then
				writeRow(view, rows[index])
			else
				view.frame.Visible = false
			end
		end
	end

	function paper:setOwnLine(text: BoardText.OwnText)
		own.Visible = text.left ~= ""
		left.Text = text.left
		right.Text = text.right
		-- A line with no second half takes the whole width.
		left.Size = if text.right == "" then UDim2.fromScale(1, 1) else halfWidth
	end

	paper:setRows(nil)
	paper:setOwnLine({ left = "", right = "" })
	return paper
end

return NoticeboardBuilder
