--!strict

----------------------------------------------------------------------
-- TutorialRules
----------------------------------------------------------------------
-- Which tutorial prompt is due (wiki/design/tutorial.md § The lesson).
-- Derived from the player's state every time, never counted, so doing
-- things out of order cannot strand anyone. Pure: no Instances, no signals.
-- `TutorialGui` owns the state it is asked about.
----------------------------------------------------------------------

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local SpellRegistry = require(ReplicatedStorage.Shared.SpellRegistry)
local TutorialConstants = require(script.Parent.TutorialConstants)

export type Step = "Spell" | "Reorder" | "Retry" | "Absorb" | "Cast" | "Done"

export type State = {
	-- The word buffer's letters, in order.
	letters: string,
	isValidWord: boolean,
	-- Mana in the lesson's colour.
	mana: number,
	-- A spell of that colour has gone out in this room. The caller forgets it
	-- when the player leaves, which is what makes Done final until then.
	hasCast: boolean,
}

local TutorialRules = {}

TutorialRules.WORD = TutorialConstants.WORD
TutorialRules.CAST_COST = SpellRegistry.getSpell(TutorialConstants.COLOR :: SpellRegistry.Color, 1).cost

-- The first letter of `word`, in word order, that `letters` still lacks, or
-- nil when `letters` holds something `word` cannot use (so no reordering or
-- adding can make the word).
local function missingLetter(word: string, letters: string): (boolean, string?)
	local spare: { [string]: number } = {}
	for i = 1, #letters do
		local letter = string.sub(letters, i, i)
		spare[letter] = (spare[letter] or 0) + 1
	end

	local missing: string? = nil
	for i = 1, #word do
		local letter = string.sub(word, i, i)
		local count = spare[letter] or 0
		if count > 0 then
			spare[letter] = count - 1
		elseif not missing then
			missing = letter
		end
	end

	for _, count in spare do
		if count > 0 then
			return false, nil
		end
	end
	return true, missing
end

-- The step, and for "Spell" the letter to pick up next.
function TutorialRules.derive(state: State): (Step, string?)
	if state.hasCast then
		return "Done", nil
	end
	if state.mana >= TutorialRules.CAST_COST then
		return "Cast", nil
	end

	local letters = string.upper(state.letters)
	if letters == TutorialRules.WORD then
		return "Absorb", nil
	end

	local usable, missing = missingLetter(TutorialRules.WORD, letters)
	-- A word half-way (IF) does not derail the lesson while the target can
	-- still be built on it.
	if usable and missing then
		return "Spell", missing
	end
	if state.isValidWord then
		return "Absorb", nil
	end
	return if usable then "Reorder" else "Retry", nil
end

return TutorialRules
