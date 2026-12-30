--!strict

----------------------------------------------------------------------
-- tap_rules — a camera swipe is not a tap
----------------------------------------------------------------------
-- `TapRules`: a click taps at once, a finger only when lifted near where it
-- went down. Rules only; TapInput needs a real pointer.
----------------------------------------------------------------------

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local BlockTapConfig = require(ReplicatedStorage.Shared.BlockShoot.BlockTapConfig)
local TapRules = require(ReplicatedStorage.Shared.BlockShoot.TapRules)

local START = Vector2.new(400, 300)
local LIMIT = BlockTapConfig.TAP_MAX_MOVE_PX
local LIFTED, TAKEN = Enum.UserInputState.End, Enum.UserInputState.Cancel

-- Is a finger that went down at START and through `path` a tap?
local function taps(path: { Vector2 }, state: Enum.UserInputState): boolean
	local press = TapRules.begin(START)
	for _, offset in path do
		TapRules.move(press, START + offset)
	end
	return TapRules.isTap(press, state)
end

return {
	name = "tap_rules",

	verify = function(): (boolean, string?)
		local problems: { string } = {}
		local function check(condition: any, message: string)
			if not condition then
				table.insert(problems, message)
			end
		end

		local MOUSE, TOUCH = Enum.UserInputType.MouseButton1, Enum.UserInputType.Touch
		check(TapRules.tapsOnPress(MOUSE) and not TapRules.tapsOnRelease(MOUSE), "a click does not tap at once")
		check(TapRules.tapsOnRelease(TOUCH) and not TapRules.tapsOnPress(TOUCH), "a finger taps before it is lifted")
		check(not TapRules.tapsOnPress(Enum.UserInputType.MouseButton2), "the right button taps")

		check(taps({}, LIFTED), "a still finger does not tap")
		check(taps({ Vector2.new(LIMIT, 0) }, LIFTED), "a finger that rolled to the limit does not tap")
		check(not taps({ Vector2.new(LIMIT + 1, 0) }, LIFTED), "a swipe taps")
		check(not taps({ Vector2.new(0, LIMIT * 2), Vector2.zero }, LIFTED), "a swipe out and back taps")
		check(not taps({}, TAKEN), "a touch the system took away taps")

		if #problems > 0 then
			return false, table.concat(problems, "; ")
		end
		return true, string.format("a finger taps within %d px, a click at once", LIMIT)
	end,
}
