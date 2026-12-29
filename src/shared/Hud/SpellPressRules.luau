--!strict

----------------------------------------------------------------------
-- SpellPressRules
----------------------------------------------------------------------
-- The decisions behind a held spell button that need no button to make:
-- whether the pointer is still close enough to cast, and which input events
-- belong to the press. SpellMenuBuilder acts on the answers.
--
-- Pure, and takes plain fields rather than Instances, so tests run it on any
-- VM without a pointer.
----------------------------------------------------------------------

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local SpellMenuConfig = require(ReplicatedStorage.Shared.Hud.SpellMenuConfig)

-- The part of an InputObject the rules read.
export type Input = {
	UserInputType: Enum.UserInputType,
	UserInputState: Enum.UserInputState,
}

local SpellPressRules = {}

-- Would letting go at `pointer` cast? Two circles around the button: a charge
-- that would cast keeps doing so out to the wider one, and a charge that would
-- cancel has to come back inside the narrower one. Between them the answer
-- stays what it was, so a thumb resting on the edge does not flicker.
function SpellPressRules.isArmed(pointer: Vector2, centre: Vector2, buttonDiameter: number, wasArmed: boolean): boolean
	local scale = if wasArmed then SpellMenuConfig.CANCEL_RADIUS_SCALE else SpellMenuConfig.REARM_RADIUS_SCALE
	return (pointer - centre).Magnitude <= buttonDiameter / 2 * scale
end

-- May this input start a press?
function SpellPressRules.canPress(input: Input): boolean
	return input.UserInputType == Enum.UserInputType.MouseButton1
		or input.UserInputType == Enum.UserInputType.Touch
end

-- Is `ended` the end of the input that started the press? Every finger has its
-- own InputObject for as long as it is down, so a touch is matched by identity:
-- the thumb that was steering must not release a spell. The mouse has one left
-- button, so its type is enough.
function SpellPressRules.endsPress(started: Input, ended: Input): boolean
	if started.UserInputType == Enum.UserInputType.Touch then
		return ended == started
	end
	return ended.UserInputType == started.UserInputType
end

-- Is `changed` the pressing pointer moving?
function SpellPressRules.movesPress(started: Input, changed: Input): boolean
	if started.UserInputType == Enum.UserInputType.Touch then
		return changed == started
	end
	return changed.UserInputType == Enum.UserInputType.MouseMovement
end

-- Did the system take the input away (a call, a system gesture) rather than
-- the player let go? Never a cast.
function SpellPressRules.wasInterrupted(ended: Input): boolean
	return ended.UserInputState == Enum.UserInputState.Cancel
end

-- `held` is still recorded as pressing when `new` arrives. True when its
-- release was missed, so the new press may replace it: the finger is known to
-- be up, or the one left button has gone down again.
function SpellPressRules.releaseWasMissed(held: Input, new: Input): boolean
	if held.UserInputType == Enum.UserInputType.Touch then
		return held.UserInputState == Enum.UserInputState.End
			or held.UserInputState == Enum.UserInputState.Cancel
	end
	return new.UserInputType == held.UserInputType
end

return SpellPressRules
