--!strict

----------------------------------------------------------------------
-- buffer_drag_rules — which finger owns a dragged letter tile
----------------------------------------------------------------------
-- A second finger must not pick up, move, drop or tap the held tile. Rules
-- only; BufferDisplayBuilder needs a real pointer.
----------------------------------------------------------------------

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local BufferDragRules = require(ReplicatedStorage.Shared.Hud.BufferDragRules)

local TOUCH, LEFT = Enum.UserInputType.Touch, Enum.UserInputType.MouseButton1
local RIGHT, MOVE = Enum.UserInputType.MouseButton2, Enum.UserInputType.MouseMovement

local function input(kind: Enum.UserInputType, state: Enum.UserInputState?)
	return { UserInputType = kind, UserInputState = state or Enum.UserInputState.Begin }
end

return {
	name = "buffer_drag_rules",

	verify = function(): (boolean, string?)
		local problems: { string } = {}
		local function check(condition: any, message: string)
			if not condition then
				table.insert(problems, message)
			end
		end
		local rules = BufferDragRules
		local finger, thumb = input(TOUCH), input(TOUCH)
		local click = input(LEFT)

		check(rules.canStart(nil, finger) and rules.canStart(nil, click), "a touch or a click cannot pick a tile up")
		check(not rules.canStart(nil, input(RIGHT)), "the right button picks a tile up")
		check(not rules.canStart(finger, thumb), "a second finger takes over the drag")
		check(rules.canStart(input(TOUCH, Enum.UserInputState.End), thumb), "a missed release blocks the tiles")

		check(rules.moves(finger, finger), "a finger does not move its own tile")
		check(not rules.moves(finger, thumb), "a second finger moves the tile")
		check(not rules.moves(finger, input(MOVE)), "the mouse moves a finger's tile")
		check(rules.moves(click, input(MOVE)), "the mouse does not move its own tile")
		check(not rules.moves(nil, finger), "a touch moves a tile nobody holds")

		check(rules.ending(finger, thumb) == "ignore", "a second finger ends the drag")
		check(rules.ending(nil, finger) == "ignore", "a touch ends a drag nobody started")
		check(rules.ending(click, input(LEFT, Enum.UserInputState.End)) == "drop", "a mouse release does not drop")
		finger.UserInputState = Enum.UserInputState.End
		check(rules.ending(finger, finger) == "drop", "lifting the finger does not drop")
		finger.UserInputState = Enum.UserInputState.Cancel
		check(rules.ending(finger, finger) == "cancel", "a taken-away touch drops the tile")

		if #problems > 0 then
			return false, table.concat(problems, "; ")
		end
		return true, "only the pointer that picked a tile up moves or ends it"
	end,
}
