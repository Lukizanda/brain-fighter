--!strict

----------------------------------------------------------------------
-- RoundTimerBuilder
----------------------------------------------------------------------
-- View-only builder for the round state / timer scoreboard. Contains no remote
-- wiring — RoundTimerGui listens to GameStateChanged and calls one of the
-- `show*` methods per payload.
----------------------------------------------------------------------

local HudKit = require(script.Parent.HudKit)
local RoundOutcomeCopy = require(script.Parent.RoundOutcomeCopy)
local RoundTimerConfig = require(script.Parent.RoundTimerConfig)
local Locale = require(script.Parent.Parent.Localization.Locale)

export type RoundTimer = {
	screenGui: ScreenGui,
	-- Whether the board is on screen at all. A session whose mode runs no
	-- clock never puts a "0:00" up.
	setVisible: (self: RoundTimer, visible: boolean) -> (),
	showWaiting: (self: RoundTimer) -> (),
	showCountdown: (self: RoundTimer, secondsLeft: number) -> (),
	showActive: (self: RoundTimer, secondsLeft: number) -> (),
	showTimeAdded: (self: RoundTimer, seconds: number) -> (),
	-- `standing` of `teamSize` are still in it; said only of a team.
	showSuddenDeath: (self: RoundTimer, standing: number, teamSize: number) -> (),
	showPostRound: (
		self: RoundTimer,
		outcome: string?,
		winnerName: string?,
		secondsToNext: number,
		returnsToHub: boolean?
	) -> (),
	destroy: (self: RoundTimer) -> (),
}

local SECONDS_PER_MINUTE = 60

local RoundTimerBuilder = {}

local function formatClock(seconds: number): string
	local mins = math.floor(seconds / SECONDS_PER_MINUTE)
	local secs = math.floor(seconds % SECONDS_PER_MINUTE)
	return string.format("%d:%02d", mins, secs)
end

function RoundTimerBuilder.build(): RoundTimer
	local screenGui = Instance.new("ScreenGui")
	-- The kit's edge/face/content ZIndexes compare within a parent.
	screenGui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
	screenGui.Name = "RoundTimerGui"
	screenGui.ResetOnSpawn = false
	screenGui.IgnoreGuiInset = true

	local container = Instance.new("Frame")
	container.Name = "TimerContainer"
	container.Size = RoundTimerConfig.CONTAINER_SIZE
	container.Position = RoundTimerConfig.CONTAINER_POSITION
	container.AnchorPoint = RoundTimerConfig.CONTAINER_ANCHOR
	container.BackgroundTransparency = 1
	container.Visible = false -- until a payload with a time limit arrives
	container.Parent = screenGui

	local board = HudKit.scoreboard({
		name = "Board",
		size = UDim2.fromScale(1, 1),
		caption = " ", -- made now, filled by the states that have a sub line
		autoLocalize = false, -- set through Locale
		parent = container :: Instance,
	})
	board.gui.AnchorPoint = Vector2.new(0.5, 0)
	board.gui.Position = UDim2.fromScale(0.5, 0)
	local value = board.value
	local caption = board.caption :: TextLabel
	local captionBottom = caption.Position.Y.Offset + caption.Size.Y.Offset
	HudKit.fitText(value, RoundTimerConfig.VALUE_TEXT_SIZE)

	local function paint(text: string, color: Color3, sub: string, isClock: boolean)
		board.gui.Size = if isClock
			then UDim2.new(0, RoundTimerConfig.CLOCK_WIDTH, 1, 0)
			else UDim2.fromScale(1, 1)
		local top = if sub ~= "" then captionBottom else 0
		caption.Text = sub
		caption.Visible = sub ~= ""
		value.Position = UDim2.fromOffset(0, top)
		value.Size = UDim2.new(1, 0, 1, -top)
		board:setText(text)
		board:setColor(color)
	end
	paint(Locale.text(RoundTimerConfig.WAITING_TEXT), RoundTimerConfig.WAITING_COLOR, "", false)

	local addedLabel = HudKit.label({
		name = "AddedLabel",
		size = RoundTimerConfig.ADDED_TEXT_SIZE,
		color = RoundTimerConfig.ADDED_COLOR,
		xAlign = Enum.TextXAlignment.Left,
	})
	addedLabel.Size = RoundTimerConfig.ADDED_SIZE
	addedLabel.Position = UDim2.new(0.5, RoundTimerConfig.CLOCK_WIDTH / 2 + RoundTimerConfig.ADDED_GAP, 0, 0)
	addedLabel.Visible = false
	addedLabel.Parent = container
	local addedToken = 0

	local handle: RoundTimer = {
		screenGui = screenGui,

		setVisible = function(_self, visible: boolean)
			container.Visible = visible
		end,

		showWaiting = function(_self)
			paint(Locale.text(RoundTimerConfig.WAITING_TEXT), RoundTimerConfig.WAITING_COLOR, "", false)
		end,

		showCountdown = function(_self, secondsLeft: number)
			paint(
				Locale.format(RoundTimerConfig.COUNTDOWN_FORMAT, { math.ceil(secondsLeft) }),
				RoundTimerConfig.COUNTDOWN_COLOR,
				Locale.text(RoundTimerConfig.COUNTDOWN_SUB_TEXT),
				false
			)
		end,

		showActive = function(_self, secondsLeft: number)
			local color = RoundTimerConfig.ACTIVE_COLOR
			if secondsLeft <= RoundTimerConfig.DANGER_AT_SEC then
				color = RoundTimerConfig.DANGER_COLOR
			elseif secondsLeft <= RoundTimerConfig.WARN_AT_SEC then
				color = RoundTimerConfig.WARN_COLOR
			end
			paint(formatClock(secondsLeft), color, "", true)
		end,

		showTimeAdded = function(_self, seconds: number)
			addedToken += 1
			local token = addedToken
			addedLabel.Text = Locale.format(RoundTimerConfig.ADDED_FORMAT, { math.floor(seconds) })
			addedLabel.Visible = true
			task.delay(RoundTimerConfig.ADDED_SHOW_SEC, function()
				if token == addedToken then
					addedLabel.Visible = false
				end
			end)
		end,

		showSuddenDeath = function(_self, standing: number, teamSize: number)
			paint(
				Locale.text(RoundTimerConfig.SUDDEN_DEATH_TEXT),
				RoundTimerConfig.SUDDEN_DEATH_COLOR,
				if teamSize > 1 then Locale.format(RoundTimerConfig.STANDING_FORMAT, { standing, teamSize }) else "",
				false
			)
		end,

		showPostRound = function(
			_self,
			outcome: string?,
			winnerName: string?,
			secondsToNext: number,
			returnsToHub: boolean?
		)
			-- The card carries the outcome title; the board names the
			-- winner when there is one and otherwise repeats the title.
			local line = if winnerName
				then RoundOutcomeCopy.winnerLineFor(outcome, winnerName)
				else RoundOutcomeCopy.titleFor(outcome)
			paint(
				line,
				RoundTimerConfig.POST_ROUND_COLOR,
				RoundOutcomeCopy.countdownLineFor(returnsToHub, secondsToNext),
				false
			)
		end,

		destroy = function(self)
			self.screenGui:Destroy()
		end,
	}

	return handle
end

return RoundTimerBuilder
