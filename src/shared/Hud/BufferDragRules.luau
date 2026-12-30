--!strict

----------------------------------------------------------------------
-- BufferDragRules
----------------------------------------------------------------------
-- Which input events belong to a held buffer tile. Only the pointer that
-- picked the tile up may move it, drop it or tap it: with a thumb on the
-- stick, every other finger's events arrive too. The pointer matching is
-- SpellPressRules'; this adds what each event does to the drag.
--
-- Pure; BufferDisplayBuilder acts on the answers.
----------------------------------------------------------------------

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local SpellPressRules = require(ReplicatedStorage.Shared.Hud.SpellPressRules)

type Input = SpellPressRules.Input

-- "ignore": another pointer's event. "drop": the player let go. "cancel": the
-- system took the pointer away, so the tile goes back.
export type Ending = "ignore" | "drop" | "cancel"

local BufferDragRules = {}

-- May `new` pick a tile up while `held` is recorded as holding one? Yes when
-- nothing is held, or when the release of `held` was missed.
function BufferDragRules.canStart(held: Input?, new: Input): boolean
	if not SpellPressRules.canPress(new) then
		return false
	end
	return held == nil or SpellPressRules.releaseWasMissed(held, new)
end

function BufferDragRules.moves(held: Input?, changed: Input): boolean
	return held ~= nil and SpellPressRules.movesPress(held, changed)
end

function BufferDragRules.ending(held: Input?, ended: Input): Ending
	if held == nil or not SpellPressRules.endsPress(held, ended) then
		return "ignore"
	end
	return if SpellPressRules.wasInterrupted(ended) then "cancel" else "drop"
end

return BufferDragRules
