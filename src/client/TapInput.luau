--!strict

----------------------------------------------------------------------
-- TapInput
----------------------------------------------------------------------
-- Taps on the world, for the two scripts that act on them (letter blocks and
-- the scramble puzzle). `TapRules` decides what counts as a tap.
--
-- The game-processed flag of the press is load-bearing: the mouse is unlocked
-- and the HUD is clicked during play, so without it every spell cast would
-- also pop the block behind the button.
----------------------------------------------------------------------

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")

local TapRules = require(ReplicatedStorage.Shared.BlockShoot.TapRules)

local TapInput = {}

-- Whoever has every tap to itself for now.
local taker: ((position: Vector2) -> ())? = nil

-- `input.Position` rather than GetMouseLocation: a touch has no cursor. It is
-- measured from below the topbar, unlike GetMouseLocation.
local function positionOf(input: InputObject): Vector2
	return Vector2.new(input.Position.X, input.Position.Y)
end

-- Calls `onTap` with the screen position of each tap. Returns a function that
-- stops it.
function TapInput.connect(listener: (position: Vector2) -> ()): () -> ()
	local function onTap(position: Vector2)
		if taker == nil or taker == listener then
			listener(position)
		end
	end
	-- Every finger keeps one InputObject for as long as it is down.
	local fingers: { [InputObject]: TapRules.Press } = {}

	local began = UserInputService.InputBegan:Connect(function(input: InputObject, gameProcessedEvent: boolean)
		if gameProcessedEvent then
			return
		end
		if TapRules.tapsOnPress(input.UserInputType) then
			onTap(positionOf(input))
		elseif TapRules.tapsOnRelease(input.UserInputType) then
			fingers[input] = TapRules.begin(positionOf(input))
		end
	end)

	local changed = UserInputService.InputChanged:Connect(function(input: InputObject)
		local press = fingers[input]
		if press then
			TapRules.move(press, positionOf(input))
		end
	end)

	local ended = UserInputService.InputEnded:Connect(function(input: InputObject)
		local press = fingers[input]
		if not press then
			return
		end
		fingers[input] = nil
		local position = positionOf(input)
		TapRules.move(press, position)
		if TapRules.isTap(press, input.UserInputState) then
			onTap(position)
		end
	end)

	return function()
		began:Disconnect()
		changed:Disconnect()
		ended:Disconnect()
		table.clear(fingers)
	end
end

function TapInput.isTaken(): boolean
	return taker ~= nil
end

-- As `connect`, and until the returned function is called no other listener
-- hears a tap. The tap that ends it is not passed on either.
function TapInput.take(onTap: (position: Vector2) -> ()): () -> ()
	taker = onTap
	local stop = TapInput.connect(onTap)
	return function()
		stop()
		task.defer(function()
			if taker == onTap then
				taker = nil
			end
		end)
	end
end

return TapInput
