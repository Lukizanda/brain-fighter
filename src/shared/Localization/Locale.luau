--!strict

----------------------------------------------------------------------
-- Locale
----------------------------------------------------------------------
-- Brain Fighter's instance of the Localization package
-- (ReplicatedStorage.Packages.Localization, from packages/localization).
-- This is the only file that knows where the table is, which locale to read
-- and how to log; everything else declares lines with `L(key, English)` and
-- reads them with `Locale.text` / `Locale.format`
-- (wiki/design/localization.md § How to add a line).
--
-- Strings.csv beside this module is synced by Rojo as the LocalizationTable
-- and filled by `python packages/localization/tools/extract.py --config
-- localization.json`.
--
-- On the server every call returns the English: the server writes no text a
-- player reads. If the package has not synced (a Rojo session started before
-- it was added), the English is shown and a warning says so.
----------------------------------------------------------------------

local LocalizationService = game:GetService("LocalizationService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Logger = require(ReplicatedStorage.Shared.Core.Logger)

local log = Logger.new("Locale")

local PACKAGES_NAME = "Packages"
local PACKAGE_NAME = "Localization"
local PACKAGE_WAIT_SEC = 10
local TABLE_NAME = "Strings"
local TABLE_WAIT_SEC = 10
-- Studio only: `workspace:SetAttribute("LocaleOverride", "es-es")` before a
-- playtest, for clients and tests that want a language the Player Emulator
-- does not give them.
local OVERRIDE_ATTRIBUTE = "LocaleOverride"
local SOURCE_LOCALE = "en-us"

export type Line = { key: string, source: string }
export type Args = { [string | number]: string | number }

local isClient = RunService:IsClient()

local function resolveLocaleId(): string
	if RunService:IsStudio() then
		local override = workspace:GetAttribute(OVERRIDE_ATTRIBUTE)
		if type(override) == "string" and override ~= "" then
			return override
		end
	end
	return LocalizationService.RobloxLocaleId
end

local function findTable(): LocalizationTable?
	local found = script.Parent:WaitForChild(TABLE_NAME, TABLE_WAIT_SEC)
	return if found and found:IsA("LocalizationTable") then found else nil
end

local function findPackage(): ModuleScript?
	local packages = ReplicatedStorage:WaitForChild(PACKAGES_NAME, PACKAGE_WAIT_SEC)
	local found = if packages then packages:FindFirstChild(PACKAGE_NAME) else nil
	return if found and found:IsA("ModuleScript") then found else nil
end

-- The package's interface with no translation: what the server and a client
-- without the package get.
local function sourceOnly()
	local function line(key: string, source: string): Line
		return { key = key, source = source }
	end
	local function format(entry: Line, args: Args): string
		return (string.gsub(entry.source, "{([%w_]+):?[%w_]*}", function(name)
			local value = args[name]
			if value == nil then
				value = args[tonumber(name) :: any]
			end
			return if value == nil then "{" .. name .. "}" else tostring(value)
		end))
	end
	return {
		line = line,
		text = function(entry: Line): string
			return entry.source
		end,
		format = format,
		localeId = function(): string
			return SOURCE_LOCALE
		end,
		isTranslating = function(): boolean
			return false
		end,
	}
end

if not isClient then
	return sourceOnly()
end

local packageModule = findPackage()
if not packageModule then
	log:warn("Packages.Localization is missing (restart rojo serve?) — English shown")
	return sourceOnly()
end

local Localization = require(packageModule) :: any

return Localization.new({
	table = findTable(),
	localeId = resolveLocaleId(),
	log = function(message: string)
		log:info(message)
	end,
	warn = function(message: string)
		log:warn(message)
	end,
})
