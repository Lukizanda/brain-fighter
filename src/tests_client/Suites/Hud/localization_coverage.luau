--!strict

----------------------------------------------------------------------
-- localization_coverage — nothing on screen is untranslatable
----------------------------------------------------------------------
-- Walks every TextLabel and TextButton under this player's PlayerGui, shown
-- or hidden. Each text with two or more letters must be either marked
-- never-translate (AutoLocalize = false: letters, names, digits, symbols)
-- or a value from the Strings table for this client's locale: the locale's
-- cell when it has one, the English source otherwise. Placeholders match
-- anything. Run in English it proves English players see only approved
-- lines; run under LocaleOverride = "es-es" it proves the Spanish reaches
-- the screen.
--
-- NOT covered: world text (signs, the label over the boss) and screens not
-- built by the time the suite runs. wiki/design/localization.md § Guards.
----------------------------------------------------------------------

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Locale = require(ReplicatedStorage.Shared.Localization.Locale)

local TABLE_NAME = "Strings"
local TABLE_WAIT_SEC = 10
local MIN_LETTERS_PATTERN = "%a.*%a"
-- A translation is expected to reach every widget by then.
local SETTLE_SEC = 1

local function escapePattern(text: string): string
	return (string.gsub(text, "([%^%$%(%)%%%.%[%]%*%+%-%?])", "%%%1"))
end

-- "SHIELDED! Pop the {1:int} letters" → "^SHIELDED! Pop the .- letters$"
local function patternFor(value: string): string
	local escaped = escapePattern(value)
	escaped = string.gsub(escaped, "{[%w_]+:?[%w_]*}", ".-")
	return "^" .. escaped .. "$"
end

local function stripRichText(text: string): string
	return (string.gsub(text, "<[^>]->", ""))
end

return {
	name = "localization_coverage",

	run = function(_ctx: any)
		local player = Players.LocalPlayer
		local playerGui = player:WaitForChild("PlayerGui")
		local folder = ReplicatedStorage.Shared:WaitForChild("Localization")
		local strings = folder:WaitForChild(TABLE_NAME, TABLE_WAIT_SEC)
		assert(strings and strings:IsA("LocalizationTable"), "no Strings table")
		task.wait(SETTLE_SEC)

		local localeId = Locale.localeId()
		local allowed: { string } = {}
		for _, entry in strings:GetEntries() do
			local value = entry.Values[localeId]
			if type(value) ~= "string" or value == "" then
				value = entry.Source
			end
			table.insert(allowed, patternFor(value))
		end

		local problems: { string } = {}
		local checked = 0
		for _, object in playerGui:GetDescendants() do
			if not (object:IsA("TextLabel") or object:IsA("TextButton")) then
				continue
			end
			local text = stripRichText(object.Text)
			if not string.find(text, MIN_LETTERS_PATTERN) then
				continue
			end
			if not object.AutoLocalize then
				continue
			end
			checked += 1
			local found = false
			for _, pattern in allowed do
				if string.find(text, pattern) then
					found = true
					break
				end
			end
			if not found then
				table.insert(problems, string.format("%s = %q", object:GetFullName(), object.Text))
			end
		end

		assert(checked > 0, "no translatable text found under PlayerGui")
		assert(#problems == 0, string.format(
			"%d text(s) are neither a Strings line for %s nor marked AutoLocalize = false:\n%s",
			#problems, localeId, table.concat(problems, "\n")))
	end,
}
