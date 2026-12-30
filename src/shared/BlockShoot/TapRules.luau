--!strict

----------------------------------------------------------------------
-- TapRules
----------------------------------------------------------------------
-- Was a press on the world a tap? A mouse click counts at once. A finger
-- also turns the camera, so it counts only when it is lifted without having
-- moved: a swipe that starts on a letter must not pop it.
--
-- Pure, and takes plain fields rather than InputObjects, so tests run it
-- without a pointer. `client/TapInput` feeds it.
----------------------------------------------------------------------

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local BlockTapConfig = require(ReplicatedStorage.Shared.BlockShoot.BlockTapConfig)

-- One finger that is down.
export type Press = {
	origin: Vector2,
	-- The farthest it has been from `origin`, in pixels.
	travel: number,
}

local TapRules = {}

function TapRules.tapsOnPress(kind: Enum.UserInputType): boolean
	return kind == Enum.UserInputType.MouseButton1
end

function TapRules.tapsOnRelease(kind: Enum.UserInputType): boolean
	return kind == Enum.UserInputType.Touch
end

function TapRules.begin(at: Vector2): Press
	return { origin = at, travel = 0 }
end

-- The farthest point counts, not the last one: a swipe out and back is still
-- a swipe.
function TapRules.move(press: Press, to: Vector2)
	press.travel = math.max(press.travel, (to - press.origin).Magnitude)
end

-- Is letting go of `press` a tap? `state` is how the input ended: one the
-- system took away (a call, a system gesture) is not.
function TapRules.isTap(press: Press, state: Enum.UserInputState): boolean
	return state ~= Enum.UserInputState.Cancel and press.travel <= BlockTapConfig.TAP_MAX_MOVE_PX
end

return TapRules
