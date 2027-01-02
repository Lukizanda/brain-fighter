--!strict

----------------------------------------------------------------------
-- ChampionBuilder — draws on one of the trophy cabinet's plates
----------------------------------------------------------------------
-- Pure view code: the ranking on top, then the champion and their score, or a
-- line across the plate when there is nobody to name.
----------------------------------------------------------------------

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local HudKit = require(ReplicatedStorage.Shared.Hud.HudKit)
local LeaderboardTypes = require(ReplicatedStorage.Shared.Leaderboards.LeaderboardTypes)
local Locale = require(ReplicatedStorage.Shared.Localization.Locale)

local ChampionText = require(script.Parent.ChampionText)
local Config = require(script.Parent.ChampionConfig)

local LEFT, RIGHT = Enum.TextXAlignment.Left, Enum.TextXAlignment.Right
local CENTER = Enum.TextXAlignment.Center

export type Plate = {
	gui: SurfaceGui,
	setLine: (self: Plate, line: ChampionText.Line) -> (),
}

local ChampionBuilder = {}

local function newLabel(
	parent: Instance,
	name: string,
	size: number,
	align: Enum.TextXAlignment,
	autoLocalize: boolean
): TextLabel
	local label = HudKit.label({
		name = name,
		size = size,
		font = Config.FONT,
		color = Config.INK,
		stroke = 0,
		xAlign = align,
		autoLocalize = autoLocalize,
	})
	label.Parent = parent
	HudKit.fitText(label, size)
	return label
end

function ChampionBuilder.build(ranking: LeaderboardTypes.RankingId): Plate
	local gui = Instance.new("SurfaceGui")
	gui.Name = "TrophyPlate_" .. ranking
	gui.Face = Enum.NormalId.Front
	gui.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
	gui.PixelsPerStud = Config.PIXELS_PER_STUD
	gui.MaxDistance = Config.MAX_DISTANCE
	gui.LightInfluence = Config.LIGHT_INFLUENCE
	gui.ResetOnSpawn = false
	-- Only to be read: it never takes a tap meant for a letter.
	gui.Active = false

	local width = UDim2.new(1, -2 * Config.PAD_X, 0, 0)

	local title = newLabel(gui, "Title", Config.TITLE_SIZE, CENTER, true)
	title.Position = UDim2.fromOffset(Config.PAD_X, Config.TITLE_Y)
	title.Size = width + UDim2.fromOffset(0, Config.TITLE_HEIGHT)
	title.TextTransparency = Config.TITLE_TRANSPARENCY
	title.Text = Locale.text(Config.TITLES[ranking])

	-- A player's name is never translated. A long one shrinks to its space.
	local name = newLabel(gui, "PlayerName", Config.NAME_SIZE, LEFT, false)
	name.Position = UDim2.fromOffset(Config.PAD_X, Config.LINE_Y)
	name.Size = width + UDim2.fromOffset(-Config.VALUE_WIDTH - Config.NAME_GAP, Config.LINE_HEIGHT)

	local value = newLabel(gui, "Value", Config.VALUE_SIZE, RIGHT, true)
	value.AnchorPoint = Vector2.new(1, 0.5)
	value.Position = UDim2.new(1, -Config.PAD_X, 0, Config.LINE_Y + Config.LINE_HEIGHT / 2)
	value.Size = UDim2.fromOffset(Config.VALUE_WIDTH, Config.VALUE_HEIGHT)

	local note = newLabel(gui, "Note", Config.NOTE_SIZE, CENTER, true)
	note.Position = UDim2.fromOffset(Config.PAD_X, Config.LINE_Y)
	note.Size = width + UDim2.fromOffset(0, Config.LINE_HEIGHT)
	note.TextTransparency = Config.QUIET_TRANSPARENCY

	local plate = { gui = gui } :: Plate

	function plate:setLine(line: ChampionText.Line)
		local isChampion = line.kind == "champion"
		name.Visible = isChampion
		value.Visible = isChampion
		note.Visible = not isChampion
		if line.kind == "champion" then
			name.Text = line.name
			value.Text = line.value
		else
			note.Text = line.text
		end
	end

	return plate
end

return ChampionBuilder
