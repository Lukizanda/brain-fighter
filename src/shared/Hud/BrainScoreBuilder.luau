--!strict

----------------------------------------------------------------------
-- BrainScoreBuilder
----------------------------------------------------------------------
-- The breakdown on the victory card: three parts count up one after another,
-- then the total, then "New best!". View only: GameStateBuilder places it and
-- says when to play, GameStateGui makes the sounds.
----------------------------------------------------------------------

local RunService = game:GetService("RunService")

local BrainScoreTypes = require(script.Parent.Parent.PlayerStats.BrainScoreTypes)
local Config = require(script.Parent.BrainScoreConfig)
local HudKit = require(script.Parent.HudKit)
local Locale = require(script.Parent.Parent.Localization.Locale)

export type Score = BrainScoreTypes.Score

-- What is showing at one moment of the count.
export type Moment = {
	points: { number },
	total: number,
	isBestShown: boolean,
	-- How many of the parts, the total and "New best!" have landed.
	landed: number,
	isOver: boolean,
}

-- A part landed (1 to 3), then the total, then "New best!".
export type Beat = "part" | "total" | "best"
export type OnBeat = (beat: Beat, index: number) -> ()

export type BrainScoreView = {
	gui: Frame,
	setScore: (self: BrainScoreView, score: Score) -> (),
	play: (self: BrainScoreView, onBeat: OnBeat?) -> (),
	stop: (self: BrainScoreView) -> (),
}

type Row = { points: TextLabel, detail: TextLabel, name: TextLabel, gui: Frame }

local BrainScoreBuilder = {}

local ROW_CENTRE_Y = 0.5

local function partsOf(score: Score): { number }
	return { score.speedPoints, score.alivePoints, score.wordPoints }
end

local function progress(elapsed: number, fromSec: number, lengthSec: number): number
	return math.clamp((elapsed - fromSec) / lengthSec, 0, 1)
end

-- When the last thing lands, in seconds after the start.
function BrainScoreBuilder.lengthSec(): number
	return Config.FIRST_COUNT_AT_SEC + Config.PARTS * Config.COUNT_EVERY_SEC + Config.TOTAL_COUNT_SEC + Config.BEST_AFTER_SEC
end

function BrainScoreBuilder.at(score: Score, elapsed: number): Moment
	local points: { number } = {}
	local landed = 0
	for index, full in partsOf(score) do
		local done = progress(elapsed, Config.FIRST_COUNT_AT_SEC + (index - 1) * Config.COUNT_EVERY_SEC, Config.COUNT_SEC)
		points[index] = math.floor(full * done)
		landed += if done >= 1 then 1 else 0
	end
	local totalFrom = Config.FIRST_COUNT_AT_SEC + Config.PARTS * Config.COUNT_EVERY_SEC
	local done = progress(elapsed, totalFrom, Config.TOTAL_COUNT_SEC)
	landed += if done >= 1 then 1 else 0
	local isOver = elapsed >= BrainScoreBuilder.lengthSec()
	local isBestShown = isOver and score.isNewBest
	landed += if isBestShown then 1 else 0
	return {
		points = points,
		total = math.floor(score.total * done),
		isBestShown = isBestShown,
		landed = landed,
		isOver = isOver,
	}
end

function BrainScoreBuilder.timeText(seconds: number): string
	return string.format("%d:%02d", seconds // Config.SEC_PER_MIN, seconds % Config.SEC_PER_MIN)
end

local function deathsText(deaths: number): string
	return if deaths == 0 then Locale.text(Config.NO_DEATHS)
		elseif deaths == 1 then Locale.text(Config.ONE_DEATH)
		else Locale.format(Config.DEATHS, { deaths })
end

local function wordsText(words: number): string
	return if words == 1 then Locale.text(Config.ONE_WORD) else Locale.format(Config.WORD_COUNT, { words })
end

-- The one line for somebody without a score.
function BrainScoreBuilder.refusalText(refusal: BrainScoreTypes.Refusal): string
	return if refusal.reason == "late"
		then Locale.format(Config.TOO_LATE, { refusal.minBossPercent })
		else Locale.format(Config.TOO_LITTLE, { refusal.minWords })
end

local function newCell(parent: Instance, name: string, from: number, share: number, align: Enum.TextXAlignment, font: Enum.Font, size: number): TextLabel
	local label = HudKit.label({ name = name, font = font, size = size, color = Config.INK, stroke = 0, xAlign = align })
	label.Position = UDim2.fromScale(from, 0)
	label.Size = UDim2.fromScale(share, 1)
	label.Parent = parent
	HudKit.fitText(label, size)
	return label
end

local function newRow(parent: Instance, name: string, order: number, height: number, color: Color3, pointsSize: number): Row
	local panel = HudKit.panel({
		name = name,
		size = UDim2.new(1, 0, 0, height),
		radius = Config.ROW_RADIUS,
		edge = 0,
		highlight = false,
	})
	panel:setColors({ top = color, body = color, edge = color, text = Config.INK })
	panel.stroke.Thickness = Config.ROW_RIM
	panel.gui.LayoutOrder = order
	panel.gui.Parent = parent
	local inside = Instance.new("Frame")
	inside.Name = "Inside"
	inside.BackgroundTransparency = 1
	inside.AnchorPoint = Vector2.new(ROW_CENTRE_Y, ROW_CENTRE_Y)
	inside.Position = UDim2.fromScale(ROW_CENTRE_Y, ROW_CENTRE_Y)
	inside.Size = UDim2.new(1, -2 * Config.ROW_PAD, 1, 0)
	inside.ZIndex = panel.face.ZIndex
	inside.Parent = panel.face

	local nameLabel = newCell(inside, "PartName", 0, Config.NAME_SHARE, Enum.TextXAlignment.Left, Config.NAME_FONT, Config.NAME_TEXT_SIZE)
	local detail = newCell(inside, "Detail", Config.NAME_SHARE, Config.DETAIL_SHARE, Enum.TextXAlignment.Center, Config.DETAIL_FONT, Config.DETAIL_TEXT_SIZE)
	local points = newCell(inside, "Points", Config.NAME_SHARE + Config.DETAIL_SHARE, Config.POINTS_SHARE, Enum.TextXAlignment.Right, Config.NAME_FONT, pointsSize)
	points.AutoLocalize = false
	return { gui = panel.gui, name = nameLabel, detail = detail, points = points }
end

-- Height of the whole breakdown.
function BrainScoreBuilder.height(): number
	return Config.PARTS * (Config.ROW_HEIGHT + Config.ROW_GAP) + Config.TOTAL_HEIGHT
end

function BrainScoreBuilder.build(): BrainScoreView
	local gui = Instance.new("Frame")
	gui.Name = "BrainScore"
	gui.BackgroundTransparency = 1
	gui.Size = UDim2.new(1, 0, 0, BrainScoreBuilder.height())
	local layout = Instance.new("UIListLayout")
	layout.SortOrder = Enum.SortOrder.LayoutOrder
	layout.Padding = UDim.new(0, Config.ROW_GAP)
	layout.Parent = gui

	local rows: { Row } = {}
	for index, line in { Config.SPEED, Config.ALIVE, Config.WORDS } do
		local row = newRow(gui, "Part_" .. index, index, Config.ROW_HEIGHT, Config.ROW_COLOR, Config.POINTS_TEXT_SIZE)
		row.name.Text = Locale.text(line)
		rows[index] = row
	end
	rows[1].detail.AutoLocalize = false
	local total = newRow(gui, "Total", Config.PARTS + 1, Config.TOTAL_HEIGHT, Config.TOTAL_COLOR, Config.TOTAL_TEXT_SIZE)
	local best = total.detail
	best.Name = "NewBest"
	HudKit.styleText(best, { size = Config.BEST_TEXT_SIZE, color = Config.BEST_COLOR })
	best.Rotation = Config.BEST_TILT_DEG
	best.Text = Locale.text(Config.NEW_BEST)
	best.Visible = false

	local score: Score? = nil
	local connection: RBXScriptConnection? = nil

	local function draw(moment: Moment)
		for index, row in rows do
			row.points.Text = `+{moment.points[index]}`
		end
		total.points.Text = tostring(moment.total)
		best.Visible = moment.isBestShown
	end

	local view = { gui = gui } :: BrainScoreView

	function view:stop()
		if connection then
			connection:Disconnect()
			connection = nil
		end
	end

	-- Shows what earned the points, with the points still at 0.
	function view:setScore(newScore: Score)
		self:stop()
		score = newScore
		rows[1].detail.Text = BrainScoreBuilder.timeText(newScore.seconds)
		rows[2].detail.Text = deathsText(newScore.deaths)
		rows[3].detail.Text = wordsText(newScore.words)
		total.name.Text = Locale.text(if newScore.kind == "solo" then Config.SOLO_TOTAL else Config.TEAM_TOTAL)
		draw(BrainScoreBuilder.at(newScore, 0))
	end

	function view:play(onBeat: OnBeat?)
		self:stop()
		local playing = score
		if not playing then
			return
		end
		local elapsed = 0
		local landed = 0
		connection = RunService.Heartbeat:Connect(function(dt: number)
			elapsed += dt
			local moment = BrainScoreBuilder.at(playing, elapsed)
			draw(moment)
			while landed < moment.landed do
				landed += 1
				if landed > Config.PARTS + 1 then
					HudKit.popIn(best)
				end
				if onBeat then
					onBeat(if landed <= Config.PARTS then "part" elseif landed == Config.PARTS + 1 then "total" else "best", landed)
				end
			end
			if moment.isOver then
				self:stop()
			end
		end)
	end

	gui.Destroying:Connect(function()
		view:stop()
	end)
	return view
end

return BrainScoreBuilder
