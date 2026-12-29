--!strict

----------------------------------------------------------------------
-- spell_press_rules — when letting go of a spell button casts
----------------------------------------------------------------------
-- The keep-area against the real button sizes (margin, hysteresis, the
-- neighbouring buttons), and which input events belong to a press: the
-- steering thumb's release must not end the charge of another finger.
----------------------------------------------------------------------

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local DashButtonConfig = require(ReplicatedStorage.Shared.Hud.DashButtonConfig)
local HudConstants = require(ReplicatedStorage.Shared.Hud.HudConstants)
local SpellMenuConfig = require(ReplicatedStorage.Shared.Hud.SpellMenuConfig)
local SpellPressRules = require(ReplicatedStorage.Shared.Hud.SpellPressRules)

local CENTRE = Vector2.new(700, 200)
-- A phone held sideways, a laptop, a full HD screen.
local SCREEN_HEIGHTS = { 360, 720, 1080 }
local EDGE = 0.01
-- Least slack beyond the drawn circle on the smallest screen, in pixels.
local MIN_SLACK_PX = 15

type Ctx = { problems: { string } }

local function input(kind: Enum.UserInputType, state: Enum.UserInputState?): SpellPressRules.Input
	return { UserInputType = kind, UserInputState = state or Enum.UserInputState.Begin }
end

return {
	name = "spell_press_rules",

	run = function(ctx: Ctx)
		ctx.problems = {}
		local function check(condition: any, message: string)
			if not condition then
				table.insert(ctx.problems, message)
			end
		end

		local leave, back = SpellMenuConfig.CANCEL_RADIUS_SCALE, SpellMenuConfig.REARM_RADIUS_SCALE
		check(back > 1 and leave > back, "the two edges are not circle < re-arm < cancel")

		for _, height in SCREEN_HEIGHTS do
			local scale = math.max(height / HudConstants.REFERENCE_HEIGHT, HudConstants.MIN_SCALE)
			local diameter = SpellMenuConfig.PANEL_DIAMETER * scale
			local radius = diameter / 2
			local function armedAt(offset: Vector2, was: boolean): boolean
				return SpellPressRules.isArmed(CENTRE + offset, CENTRE, diameter, was)
			end
			local at = height .. "px: "

			for _, direction in { Vector2.xAxis, -Vector2.xAxis, Vector2.yAxis, Vector2.new(1, 1).Unit } do
				check(armedAt(direction * radius * (leave - EDGE), true), at .. "cancelled inside the margin")
				check(not armedAt(direction * radius * (leave + EDGE), true), at .. "still casts past the edge")
				check(not armedAt(direction * radius * (back + EDGE), false), at .. "re-armed too early")
				check(armedAt(direction * radius * (back - EDGE), false), at .. "did not re-arm")
			end
			-- The button takes presses in its square corners.
			check(armedAt(Vector2.new(radius, radius), true), at .. "a press in the corner starts cancelled")
			check(radius * (leave - 1) >= MIN_SLACK_PX, at .. "the slack is under " .. MIN_SLACK_PX .. "px")

			-- One jitter across the outer edge flips once, not every time.
			local armed, flips = true, 0
			for step = 1, 20 do
				local jitter = if step % 2 == 0 then EDGE else -EDGE
				local now = armedAt(Vector2.xAxis * radius * (leave + jitter), armed)
				if now ~= armed then
					flips += 1
				end
				armed = now
			end
			check(flips == 1, at .. "flickered " .. flips .. " times at the edge")

			-- Neighbours: the next spell button, and Dash under the last one.
			local nextButton = (SpellMenuConfig.PANEL_DIAMETER + SpellMenuConfig.BUTTON_GAP) * scale
			local dash = (SpellMenuConfig.PANEL_DIAMETER / 2 + HudConstants.REGIONS.BottomRight.stackPadding
				+ DashButtonConfig.SIZE.Y.Offset / 2) * scale
			check(not armedAt(Vector2.yAxis * nextButton, true), at .. "the next button's centre still casts")
			check(not armedAt(Vector2.yAxis * dash, true), at .. "Dash's centre still casts")
		end

		local TOUCH, LEFT = Enum.UserInputType.Touch, Enum.UserInputType.MouseButton1
		local MOVE, RIGHT = Enum.UserInputType.MouseMovement, Enum.UserInputType.MouseButton2
		local finger, thumb = input(TOUCH), input(TOUCH)
		local rules = SpellPressRules

		check(rules.canPress(finger) and rules.canPress(input(LEFT)), "a touch or a click cannot press")
		check(not rules.canPress(input(RIGHT)) and not rules.canPress(input(MOVE)), "something else can press")

		check(rules.endsPress(finger, finger), "a finger does not end its own press")
		check(not rules.endsPress(finger, thumb), "the steering thumb ends another finger's press")
		check(not rules.endsPress(finger, input(LEFT)), "a click ends a touch press")
		check(not rules.endsPress(input(LEFT), finger), "a touch ends a mouse press")
		check(not rules.endsPress(input(LEFT), input(RIGHT)), "the right button ends a left press")
		check(rules.endsPress(input(LEFT), input(LEFT)), "the mouse does not end its own press")

		check(rules.movesPress(finger, finger), "a finger does not move its own press")
		check(not rules.movesPress(finger, thumb), "the steering thumb moves another finger's press")
		check(not rules.movesPress(finger, input(MOVE)), "the mouse moves a touch press")
		check(not rules.movesPress(input(LEFT), finger), "a touch moves a mouse press")
		check(rules.movesPress(input(LEFT), input(MOVE)), "the mouse does not move its own press")

		check(rules.wasInterrupted(input(TOUCH, Enum.UserInputState.Cancel)), "a taken-away touch casts")
		check(not rules.wasInterrupted(input(TOUCH, Enum.UserInputState.End)), "a lifted finger does not cast")

		check(not rules.releaseWasMissed(finger, thumb), "a second finger takes over a held press")
		check(rules.releaseWasMissed(input(TOUCH, Enum.UserInputState.End), thumb), "a missed touch release blocks the menu")
		check(rules.releaseWasMissed(input(LEFT), input(LEFT)), "a missed mouse release blocks the menu")
		check(not rules.releaseWasMissed(input(LEFT), finger), "a touch takes over a held click")
	end,

	verify = function(ctx: Ctx): (boolean, string?)
		if #ctx.problems > 0 then
			return false, table.concat(ctx.problems, "; ")
		end
		return true, "area, hysteresis, neighbours and input matching hold"
	end,
}
