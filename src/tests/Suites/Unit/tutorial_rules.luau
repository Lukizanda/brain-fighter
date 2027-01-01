--!strict

----------------------------------------------------------------------
-- tutorial_rules — which tutorial prompt is due
----------------------------------------------------------------------
-- The cases from wiki/design/tutorial.md § The lesson: derived from the
-- buffer, the mana and the cast, whatever order the player did things in.
----------------------------------------------------------------------

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local SpellRegistry = require(ReplicatedStorage.Shared.SpellRegistry)
local TutorialConstants = require(ReplicatedStorage.Shared.Tutorial.TutorialConstants)
local TutorialRules = require(ReplicatedStorage.Shared.Tutorial.TutorialRules)

-- letters, valid word, mana, has cast, step, next letter
type Case = { any }

return {
	name = "tutorial_rules",

	verify = function(): (boolean, string?)
		local cost = SpellRegistry.getSpell(TutorialConstants.COLOR :: any, 1).cost
		local cases: { Case } = {
			{ "", false, 0, false, "Spell", "F" },
			{ "F", false, 0, false, "Spell", "I" },
			{ "FI", false, 0, false, "Spell", "R" },
			-- A word half-way, and still spellable by reordering later.
			{ "IF", true, 0, false, "Spell", "R" },
			{ "ERI", false, 0, false, "Spell", "F" },
			{ "IFR", false, 0, false, "Spell", "E" },
			{ "IFRE", false, 0, false, "Reorder", nil },
			{ "FIRE", true, 0, false, "Absorb", nil },
			{ "RIFE", true, 0, false, "Absorb", nil },
			{ "FF", false, 0, false, "Retry", nil },
			{ "FIREF", false, 0, false, "Retry", nil },
			-- A word nothing useful can be added to is worth absorbing.
			{ "REEF", true, 0, false, "Absorb", nil },
			{ "", false, cost - 1, false, "Spell", "F" },
			{ "", false, cost, false, "Cast", nil },
			{ "FF", false, cost, false, "Cast", nil },
			-- Casting early, and Done staying done whatever follows.
			{ "F", false, 0, true, "Done", nil },
			{ "", false, cost, true, "Done", nil },
			{ "FF", false, 0, true, "Done", nil },
		}

		local problems: { string } = {}
		for _, case in cases do
			local step, letter = TutorialRules.derive({
				letters = case[1],
				isValidWord = case[2],
				mana = case[3],
				hasCast = case[4],
			})
			if step ~= case[5] or letter ~= case[6] then
				table.insert(problems, string.format(
					"%q mana %d cast %s: %s %s, not %s %s",
					case[1], case[3], tostring(case[4]), step, tostring(letter), case[5], tostring(case[6])
				))
			end
		end

		if #problems > 0 then
			return false, table.concat(problems, "; ")
		end
		return true, string.format("%d states give the right prompt", #cases)
	end,
}
