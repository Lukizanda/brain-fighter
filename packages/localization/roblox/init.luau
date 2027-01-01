--!strict

----------------------------------------------------------------------
-- Localization (package)
----------------------------------------------------------------------
-- Engine side of the line-in-code localization framework
-- (packages/localization/FRAMEWORK.md). Game-agnostic: no game module,
-- logger or folder layout is assumed. A game makes one instance in a small
-- adapter module and hands it the LocalizationTable, the locale and a logger:
--
--     local Localization = require(ReplicatedStorage.Packages.Localization)
--     return Localization.new({
--         table = script.Parent:WaitForChild("Strings"),
--         localeId = LocalizationService.RobloxLocaleId,
--         log = function(message) ... end,
--     })
--
-- Game code then declares lines where their source text lives and reads
-- them where they are shown:
--
--     WAITING = L("round.waiting", "Waiting for players...")
--     label.Text = Locale.text(Config.WAITING)
--     label.Text = Locale.format(Config.WARD, { lettersLeft })   -- "{1:int}" in the line
--
-- Translations come from the table's own Translator for the locale, so
-- nothing depends on the cloud table. A missing key, a blank cell, a
-- translator error, a nil table or the source locale all give the source
-- text, formatted here with the same {placeholders}.
----------------------------------------------------------------------

local LocalizationService = game:GetService("LocalizationService")

export type Line = { key: string, source: string }
export type Args = { [string | number]: string | number }

export type Options = {
	-- The table to read. nil: every call returns the source text.
	table: LocalizationTable?,
	-- The locale to read for. nil: LocalizationService.RobloxLocaleId.
	localeId: string?,
	-- The locale the source text is in. nil: the table's SourceLocaleId, else "en-us".
	sourceLocaleId: string?,
	-- Where to say what happened. nil: silence.
	log: ((message: string) -> ())?,
	warn: ((message: string) -> ())?,
}

export type Instance = {
	line: (key: string, source: string) -> Line,
	text: (line: Line) -> string,
	format: (line: Line, args: Args) -> string,
	-- The locale translations are read for; the source locale when none applies.
	localeId: () -> string,
	-- Whether a translator is active (false on the source locale or with no table).
	isTranslating: () -> boolean,
}

local DEFAULT_SOURCE_LOCALE = "en-us"

local Localization = {}

-- Declares a line. `key` is its identity in the table; `source` is the
-- approved text in the source language.
function Localization.line(key: string, source: string): Line
	return { key = key, source = source }
end

-- Substitutes `{1}`, `{1:int}`, `{name:fixed}`… in a source string when the
-- table cannot. Numbers are written plainly.
function Localization.formatSource(source: string, args: Args): string
	return (string.gsub(source, "{([%w_]+):?[%w_]*}", function(name)
		local value = args[name]
		if value == nil then
			value = args[tonumber(name) :: any]
		end
		return if value == nil then "{" .. name .. "}" else tostring(value)
	end))
end

local function silent(_message: string) end

function Localization.new(options: Options): Instance
	local log = options.log or silent
	local warn = options.warn or silent
	local table = options.table
	local sourceLocale = string.lower(options.sourceLocaleId or (table and table.SourceLocaleId ~= "" and table.SourceLocaleId) or DEFAULT_SOURCE_LOCALE)
	local localeId = string.lower(options.localeId or LocalizationService.RobloxLocaleId)
	local translator: Translator? = nil

	if table and localeId ~= sourceLocale then
		local ok, result = pcall(function()
			return table:GetTranslator(localeId)
		end)
		if ok and result then
			translator = result
			log(string.format("reading %s for %s", table.Name, localeId))
		else
			warn(string.format("no translator for %s — %s shown (%s)", localeId, sourceLocale, tostring(result)))
		end
	elseif not table then
		warn(string.format("no table — %s shown", sourceLocale))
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

	return {
		line = Localization.line,
		text = function(line: Line): string
			return translate(line) or line.source
		end,
		format = function(line: Line, args: Args): string
			return translate(line, args) or Localization.formatSource(line.source, args)
		end,
		localeId = function(): string
			return if translator then localeId else sourceLocale
		end,
		isTranslating = function(): boolean
			return translator ~= nil
		end,
	}
end

return Localization
