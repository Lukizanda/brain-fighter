--!strict

----------------------------------------------------------------------
-- LocalizedSigns
----------------------------------------------------------------------
-- Translates the signs authored in the Studio place. A TextLabel tagged
-- `LocalizedText` names its line in the `LocKey` attribute; each client writes
-- its own language over the English the place carries. A label whose key is
-- missing or unknown keeps that English.
----------------------------------------------------------------------

local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Logger = require(ReplicatedStorage.Shared.Core.Logger)
local WorldText = require(ReplicatedStorage.Shared.Localization.WorldText)

local log = Logger.new("LocalizedSigns")

local TEXT_TAG = "LocalizedText"
local KEY_ATTRIBUTE = "LocKey"

-- One warning per bad key, however many labels carry it.
local warnedKeys: { [string]: boolean } = {}

local function localize(label: Instance)
	if not label:IsA("TextLabel") then
		return
	end
	local key = label:GetAttribute(KEY_ATTRIBUTE)
	if type(key) == "string" and WorldText.LINES[key] then
		label.Text = WorldText.textFor(key)
		return
	end
	local shown = tostring(key)
	if not warnedKeys[shown] then
		warnedKeys[shown] = true
		log:warn(string.format("unknown %s %q on %s — its text is left as authored", KEY_ATTRIBUTE, shown, label:GetFullName()))
	end
end

-- Listen first, then scan: tags replicate asynchronously, and writing the same
-- text twice is harmless.
local addedConnection = CollectionService:GetInstanceAddedSignal(TEXT_TAG):Connect(localize)
for _, label in CollectionService:GetTagged(TEXT_TAG) do
	localize(label)
end

script.Destroying:Connect(function()
	addedConnection:Disconnect()
end)
