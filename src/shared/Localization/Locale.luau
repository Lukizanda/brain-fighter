--!strict

----------------------------------------------------------------------
-- Locale
----------------------------------------------------------------------
-- The one reader of translations (wiki/design/localization.md).
--
-- A player-facing line is declared where its English lives:
--     WAITING = L("round.waiting", "Waiting for players...")
-- and read where it is shown:
--     label.Text = Locale.text(Config.WAITING)
--     label.Text = Locale.format(Config.WARD, { lettersLeft })   -- "{1:int}" in the line
--
-- The English in code is the source; `tools/localization/extract.py` copies
-- it into Strings.csv, which Rojo syncs as the LocalizationTable beside this
-- module. Translations are read with the table's own Translator for the
-- client's locale, so nothing depends on the cloud table.
--
-- On the server every call returns the English: the server writes no text a
-- player reads. A missing key, a blank cell or a translator error also fall
-- back to the English, formatted here.
----------------------------------------------------------------------

local LocalizationService = game:GetService("LocalizationService")
local RunService = game:GetService("RunService")

local Logger = require(script.Parent.Parent.Core.Logger)

local log = Logger.new("Locale")

export type Line = { key: string, source: string }
export type Args = { [string | number]: string | number }

local TABLE_NAME = "Strings"
local TABLE_WAIT_SEC = 10
-- Studio only: `workspace:SetAttribute("LocaleOverride", "es-es")` before a
-- playtest, for clients and tests that want a language the Player Emulator
-- does not give them.
local OVERRIDE_ATTRIBUTE = "LocaleOverride"
local SOURCE_LOCALE = "en-us"

local Locale = {}

local translator: Translator? = nil
local localeId = SOURCE_LOCALE

local function resolveLocaleId(): string
	if RunService:IsStudio() then
		local override = workspace:GetAttribute(OVERRIDE_ATTRIBUTE)
		if type(override) == "string" and override ~= "" then
			return string.lower(override)
		end
	end
	return string.lower(LocalizationService.RobloxLocaleId)
end

-- Substitutes `{1}`, `{1:int}`, `{name:fixed}`… in an English source when
-- the table cannot. Numbers are written plainly.
local function formatSource(source: string, args: Args): string
	return (string.gsub(source, "{([%w_]+):?[%w_]*}", function(name)
		local value = args[name]
		if value == nil then
			value = args[tonumber(name) :: any]
		end
		return if value == nil then "{" .. name .. "}" else tostring(value)
	end))
end

local function translate(line: Line, args: Args?): string?
	local active = translator
	if not active then
		return nil
	end
	local ok, result = pcall(function()
		return active:FormatByKey(line.key, args or {})
	end)
	if not ok or type(result) ~= "string" or result == "" then
		return nil
	end
	return result
end

-- Declares a line. `key` is its identity in Strings.csv; `source` is the
-- approved English.
function Locale.line(key: string, source: string): Line
	return { key = key, source = source }
end

function Locale.text(line: Line): string
	return translate(line) or line.source
end

function Locale.format(line: Line, args: Args): string
	return translate(line, args) or formatSource(line.source, args)
end

-- The locale translations are read for: "en-us" when none applies.
function Locale.localeId(): string
	return localeId
end

if RunService:IsClient() then
	localeId = resolveLocaleId()
	if localeId ~= SOURCE_LOCALE then
		local table = script.Parent:WaitForChild(TABLE_NAME, TABLE_WAIT_SEC)
		if table and table:IsA("LocalizationTable") then
			local ok, result = pcall(function()
				return table:GetTranslator(localeId)
			end)
			if ok and result then
				translator = result
				log:info(string.format("reading %s for %s", TABLE_NAME, localeId))
			else
				log:warn(string.format("no translator for %s — English shown (%s)", localeId, tostring(result)))
			end
		else
			log:warn(string.format("%s table missing — English shown", TABLE_NAME))
		end
	end
end

return Locale
