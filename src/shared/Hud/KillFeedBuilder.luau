--!strict

----------------------------------------------------------------------
-- KillFeedBuilder
----------------------------------------------------------------------
-- View-only builder for the top-right kill feed strip:
--    Player1 [Rifle] Player2
-- Names are tinted by the killer/victim's current Team.TeamColor (FFA
-- leaves both neutral). Entries fade out after a fixed lifetime; the
-- strip caps at a small number of visible entries and trims the oldest
-- off the top. Contains no remote wiring — KillFeedGui listens to the
-- GameMode KillFeed RemoteEvent and calls `addEntry`.
----------------------------------------------------------------------

local Players = game:GetService("Players")
local TweenService = game:GetService("TweenService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local HudKit = require(script.Parent.HudKit)
local KillFeedConfig = require(script.Parent.KillFeedConfig)
local Locale = require(script.Parent.Parent.Localization.Locale)
local SpellRegistry = require(ReplicatedStorage.Shared.SpellRegistry)

export type KillFeedEntryData = {
	killerId: number?,
	victimId: number?,
	killerName: string?,
	victimName: string?,
	weaponName: string?,
	killerTeamColor: Color3?,
	victimTeamColor: Color3?,
}

export type KillFeed = {
	container: Frame,
	addEntry: (self: KillFeed, entryData: KillFeedEntryData, localUserId: number) -> (),
	destroy: (self: KillFeed) -> (),
}

-- Above the entry panel's face.
local CONTENT_Z = 3

local KillFeedBuilder = {}

local function nameColorForUserId(userId: number, override: Color3?): Color3
	-- Server can pass an explicit override (used for non-Player entries
	-- like dev bots or NPCs that have a logical team but no real Player).
	if override then
		return override
	end
	-- userId == 0 means environment kill (server fills 0 for nil killer).
	if userId == 0 then
		return KillFeedConfig.NEUTRAL_NAME_COLOR
	end

	local p = Players:GetPlayerByUserId(userId)
	if p and p.Team and not p.Neutral then
		return p.Team.TeamColor.Color
	end
	return KillFeedConfig.NEUTRAL_NAME_COLOR
end

local function buildLabel(text: string, color: Color3, font: Enum.Font, textSize: number, isLocalPlayer: boolean): TextLabel
	local label = HudKit.label({
		text = text,
		font = font,
		size = textSize,
		color = color,
		strokeColor = if isLocalPlayer then KillFeedConfig.LOCAL_PLAYER_OUTLINE else KillFeedConfig.NAME_OUTLINE,
	})
	label.AutomaticSize = Enum.AutomaticSize.X
	label.Size = UDim2.new(0, 0, 1, 0)
	return label
end

-- A spell arrives as its registry name; any other cause is shown as sent.
local function causeNameFor(cause: string): string
	local spellName = SpellRegistry.displayNameFor(cause)
	return if spellName then Locale.text(spellName) else cause
end

-- Player names are never translated.
local function buildNameLabel(name: string, color: Color3, isLocalPlayer: boolean): TextLabel
	local label = buildLabel(name, color, KillFeedConfig.NAME_FONT, KillFeedConfig.NAME_TEXT_SIZE, isLocalPlayer)
	label.AutoLocalize = false
	return label
end

function KillFeedBuilder.build(): KillFeed
	local container = Instance.new("Frame")
	container.Name = "KillFeed"
	container.BackgroundTransparency = 1
	container.Size = UDim2.new(1, 0, 0, 0)
	container.AutomaticSize = Enum.AutomaticSize.Y

	local layout = Instance.new("UIListLayout")
	layout.FillDirection = Enum.FillDirection.Vertical
	layout.HorizontalAlignment = Enum.HorizontalAlignment.Right
	layout.SortOrder = Enum.SortOrder.LayoutOrder
	layout.Padding = UDim.new(0, KillFeedConfig.ENTRY_PADDING)
	layout.Parent = container

	local nextLayoutOrder = 0
	local activeEntries: { Frame } = {}

	local function trimToCap()
		while #activeEntries > KillFeedConfig.MAX_VISIBLE_ENTRIES do
			local oldest = table.remove(activeEntries, 1)
			if oldest then
				oldest:Destroy()
			end
		end
	end

	local function fadeAndDestroy(entry: Frame)
		local tweenInfo = TweenInfo.new(KillFeedConfig.FADE_DURATION, Enum.EasingStyle.Linear, Enum.EasingDirection.Out)
		for _, descendant in entry:GetDescendants() do
			if descendant:IsA("TextLabel") then
				TweenService:Create(descendant, tweenInfo, { TextTransparency = 1 }):Play()
			elseif descendant:IsA("UIStroke") then
				TweenService:Create(descendant, tweenInfo, { Transparency = 1 }):Play()
			elseif descendant:IsA("Frame") then
				TweenService:Create(descendant, tweenInfo, { BackgroundTransparency = 1 }):Play()
			end
		end

		task.delay(KillFeedConfig.FADE_DURATION, function()
			-- The entry might already have been trimmed by the cap.
			if entry.Parent then
				for i, e in activeEntries do
					if e == entry then
						table.remove(activeEntries, i)
						break
					end
				end
				entry:Destroy()
			end
		end)
	end

	local handle: KillFeed = {
		container = container,
		addEntry = function(_self: KillFeed, entryData: KillFeedEntryData, localUserId: number)
			local killerId = entryData.killerId or 0
			local victimId = entryData.victimId or 0
			local killerName = entryData.killerName or Locale.text(KillFeedConfig.ENVIRONMENT_LABEL)
			local victimName = entryData.victimName or Locale.text(KillFeedConfig.UNKNOWN_LABEL)
			local weaponName = if entryData.weaponName
				then causeNameFor(entryData.weaponName)
				else Locale.text(KillFeedConfig.UNKNOWN_LABEL)

			-- Suicide / self-elim: server emits killerId == victimId. Render as
			-- environment-style so the line doesn't read "Player [Sword] Player".
			local isSelfElim = killerId ~= 0 and killerId == victimId
			local isEnvKill = killerId == 0 or isSelfElim

			local panel = HudKit.panel({
				name = "KillFeedEntry",
				size = UDim2.fromOffset(0, KillFeedConfig.ENTRY_HEIGHT),
				variant = "panel",
				radius = KillFeedConfig.ENTRY_CORNER_RADIUS,
				edge = KillFeedConfig.ENTRY_EDGE,
				highlight = false,
			})
			local entry = panel.gui
			entry.LayoutOrder = nextLayoutOrder
			nextLayoutOrder += 1

			local row = Instance.new("Frame")
			row.Name = "Row"
			row.BackgroundTransparency = 1
			row.AutomaticSize = Enum.AutomaticSize.X
			row.Size = UDim2.new(0, 0, 1, 0)
			row.ZIndex = CONTENT_Z
			row.Parent = panel.face

			local rowLayout = Instance.new("UIListLayout")
			rowLayout.FillDirection = Enum.FillDirection.Horizontal
			rowLayout.VerticalAlignment = Enum.VerticalAlignment.Center
			rowLayout.SortOrder = Enum.SortOrder.LayoutOrder
			rowLayout.Padding = UDim.new(0, KillFeedConfig.ROW_GAP)
			rowLayout.Parent = row

			local rowPadding = Instance.new("UIPadding")
			rowPadding.PaddingLeft = UDim.new(0, KillFeedConfig.ROW_SIDE_PADDING)
			rowPadding.PaddingRight = UDim.new(0, KillFeedConfig.ROW_SIDE_PADDING)
			rowPadding.Parent = row

			-- The panel's layers are sized from the card, so the card takes its
			-- width from the row. AbsoluteSize carries the HUD's UIScale; the
			-- card's fixed height gives it back.
			local function fitWidth()
				local scale = entry.AbsoluteSize.Y / KillFeedConfig.ENTRY_HEIGHT
				if scale > 0 then
					entry.Size = UDim2.fromOffset(math.ceil(row.AbsoluteSize.X / scale), KillFeedConfig.ENTRY_HEIGHT)
				end
			end
			row:GetPropertyChangedSignal("AbsoluteSize"):Connect(fitWidth)
			entry:GetPropertyChangedSignal("AbsoluteSize"):Connect(fitWidth)

			local order = 0
			local function add(label: TextLabel)
				order += 1
				label.LayoutOrder = order
				label.Parent = row
			end

			if not isEnvKill then
				local killerColor = nameColorForUserId(killerId, entryData.killerTeamColor)
				add(buildNameLabel(killerName, killerColor, killerId == localUserId))
			end

			-- Weapon / cause text: e.g. "[Rifle]" or "[Fall]" for env kills.
			local causeText = if isSelfElim
				then Locale.text(KillFeedConfig.SELF_ELIM_TEXT)
				else Locale.format(KillFeedConfig.CAUSE_FORMAT, { weaponName })
			add(buildLabel(causeText, KillFeedConfig.WEAPON_TEXT_COLOR, KillFeedConfig.WEAPON_FONT, KillFeedConfig.WEAPON_TEXT_SIZE, false))

			local victimColor = nameColorForUserId(victimId, entryData.victimTeamColor)
			add(buildNameLabel(victimName, victimColor, victimId == localUserId))

			entry.Parent = container
			fitWidth()
			table.insert(activeEntries, entry)
			trimToCap()

			task.delay(KillFeedConfig.ENTRY_LIFETIME, function()
				if entry.Parent then
					fadeAndDestroy(entry)
				end
			end)
		end,
		destroy = function(self: KillFeed)
			self.container:Destroy()
		end,
	}

	return handle
end

return KillFeedBuilder
