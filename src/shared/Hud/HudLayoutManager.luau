--!strict

----------------------------------------------------------------------
-- HudLayoutManager
----------------------------------------------------------------------
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local HudConstants = require(script.Parent.HudConstants)
local HudGate = require(script.Parent.HudGate)
local InputCategorizer = require(ReplicatedStorage.Shared.Core.InputCategorizer)
local Logger = require(ReplicatedStorage.Shared.Core.Logger)

local log = Logger.new("HudLayout")

local player = Players.LocalPlayer

-- The shape `HudConstants.REGIONS` entries share; only stacked regions set
-- the `stack*` fields.
type RegionConfig = {
	Position: UDim2,
	AnchorPoint: Vector2,
	Size: UDim2,
	AutomaticSize: Enum.AutomaticSize,
	ZIndex: number,
	stackVertical: boolean?,
	stackHorizontalAlign: Enum.HorizontalAlignment?,
	stackPadding: number?,
	-- Where the region sits while the player is on touch; `Position` if nil.
	touchPosition: UDim2?,
}

-- Declared up front so every method and caller sees the same `self`, with the
-- instance fields still optional.
type HudLayoutManagerImpl = {
	_initialized: boolean,
	_screenGui: ScreenGui?,
	_regions: { [string]: Frame },
	_uiScale: UIScale?,
	_init: (self: HudLayoutManagerImpl) -> (),
	_scaleFor: (self: HudLayoutManagerImpl, absoluteHeight: number) -> number,
	_updateScale: (self: HudLayoutManagerImpl) -> (),
	_getRegionNames: (self: HudLayoutManagerImpl) -> { string },
	attachScale: (self: HudLayoutManagerImpl, screenGui: ScreenGui) -> UIScale,
	getRegion: (self: HudLayoutManagerImpl, regionName: string) -> Frame,
	register: (self: HudLayoutManagerImpl, regionName: string, element: GuiObject, policy: HudGate.Policy) -> (),
	getScreenGui: (self: HudLayoutManagerImpl) -> ScreenGui,
	isTouch: (self: HudLayoutManagerImpl) -> boolean,
	_applyTouch: (self: HudLayoutManagerImpl) -> (),
	growOnTouch: (self: HudLayoutManagerImpl, icon: GuiObject) -> (),
}

local HudLayoutManager = {} :: HudLayoutManagerImpl
HudLayoutManager._initialized = false
HudLayoutManager._screenGui = nil
HudLayoutManager._regions = {}
HudLayoutManager._uiScale = nil

function HudLayoutManager._init(self: HudLayoutManagerImpl)
	if self._initialized then
		return
	end
	self._initialized = true

	local screenGui = Instance.new("ScreenGui")
	-- The kit's edge/face/content ZIndexes compare within a parent.
	screenGui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
	screenGui.Name = "HudGui"
	screenGui.ResetOnSpawn = false
	screenGui.DisplayOrder = HudConstants.LAYERS.Hud
	screenGui.IgnoreGuiInset = false
	screenGui.Parent = player:WaitForChild("PlayerGui")
	self._screenGui = screenGui

	local uiScale = Instance.new("UIScale")
	uiScale.Parent = screenGui
	self._uiScale = uiScale

	-- Through `any`: the constants table is a record of differing records,
	-- which does not cast to a map directly.
	local regions = (HudConstants.REGIONS :: any) :: { [string]: RegionConfig }
	for regionName, config in regions do
		local region = Instance.new("Frame")
		region.Name = regionName
		region.Position = config.Position
		region.AnchorPoint = config.AnchorPoint
		region.Size = config.Size
		region.AutomaticSize = config.AutomaticSize
		region.BackgroundTransparency = 1
		region.BorderSizePixel = 0
		region.ZIndex = config.ZIndex
		region.Parent = screenGui

		if config.stackVertical then
			local layout = Instance.new("UIListLayout")
			layout.FillDirection = Enum.FillDirection.Vertical
			layout.VerticalAlignment = Enum.VerticalAlignment.Bottom
			layout.HorizontalAlignment = config.stackHorizontalAlign or Enum.HorizontalAlignment.Right
			layout.SortOrder = Enum.SortOrder.LayoutOrder
			layout.Padding = UDim.new(0, config.stackPadding or 8)
			layout.Parent = region
		end

		self._regions[regionName] = region
	end

	screenGui:GetPropertyChangedSignal("AbsoluteSize"):Connect(function()
		self:_updateScale()
	end)

	self:_updateScale()
	self:_applyTouch()
	InputCategorizer.lastInputCategoryChanged:Connect(function()
		self:_applyTouch()
	end)
	log:info("Initialized with " .. tostring(#self:_getRegionNames()) .. " regions")
end

-- The one formula for viewport-driven scale, shared by the HudGui's own
-- UIScale and every UIScale handed out via `attachScale`.
function HudLayoutManager._scaleFor(self: HudLayoutManagerImpl, absoluteHeight: number): number
	return math.max(absoluteHeight / HudConstants.REFERENCE_HEIGHT, HudConstants.MIN_SCALE)
end

function HudLayoutManager._updateScale(self: HudLayoutManagerImpl)
	local gui = self._screenGui
	if not gui then
		return
	end

	if self._uiScale then
		self._uiScale.Scale = self:_scaleFor(gui.AbsoluteSize.Y)
	end
end

-- For the own-ScreenGui HUD elements (BossHudGui, DeathScreenGui, etc.):
-- creates a UIScale on `screenGui` and keeps it stepping with the same
-- viewport formula the shared HudGui uses, so there is still one owner of
-- the scale math even though these elements bypass the region system.
function HudLayoutManager.attachScale(self: HudLayoutManagerImpl, screenGui: ScreenGui): UIScale
	local uiScale = Instance.new("UIScale")
	uiScale.Parent = screenGui

	local function refresh()
		uiScale.Scale = self:_scaleFor(screenGui.AbsoluteSize.Y)
	end
	refresh()

	local connection = screenGui:GetPropertyChangedSignal("AbsoluteSize"):Connect(refresh)
	screenGui.Destroying:Connect(function()
		connection:Disconnect()
	end)

	return uiScale
end

function HudLayoutManager.getRegion(self: HudLayoutManagerImpl, regionName: string): Frame
	self:_init()

	local region = self._regions[regionName]
	if not region then
		log:warn("Unknown region: " .. regionName)
	end
	return region
end

-- `policy` is **required**. Every HUD element has to declare what it does
-- in the lobby, because the failure mode is silent: an element that
-- wrongly hides is reported in the first playtest, an element that wrongly
-- shows in the lobby is a wart nobody files. Making the argument
-- mandatory breaks all nine existing call sites on purpose — each one
-- became a deliberate decision. See [[concepts/HudGate]].
function HudLayoutManager.register(self: HudLayoutManagerImpl, regionName: string, element: GuiObject, policy: HudGate.Policy)
	assert(policy ~= nil,
		"HudLayoutManager:register requires a HudGate policy (Always / ArenaOnly / LobbyOnly) for " .. element.Name)

	local region = self:getRegion(regionName)
	if region then
		element.Parent = region
		HudGate.bindElement(element, policy)
	end
end

function HudLayoutManager.getScreenGui(self: HudLayoutManagerImpl): ScreenGui
	self:_init()
	return self._screenGui :: ScreenGui
end

function HudLayoutManager.isTouch(self: HudLayoutManagerImpl): boolean
	return InputCategorizer.getLastInputCategory() == InputCategorizer.InputCategory.Touch
end

-- Regions that sit elsewhere on touch move when the input category does.
function HudLayoutManager._applyTouch(self: HudLayoutManagerImpl)
	local touch = self:isTouch()
	for regionName, config in (HudConstants.REGIONS :: any) :: { [string]: RegionConfig } do
		if config.touchPosition then
			self._regions[regionName].Position = if touch then config.touchPosition else config.Position
		end
	end
end

-- Keep a corner icon button big enough for a thumb. Call once per icon; the
-- icon must not carry a UIScale of its own.
function HudLayoutManager.growOnTouch(self: HudLayoutManagerImpl, icon: GuiObject)
	local scale = Instance.new("UIScale")
	scale.Name = "TouchScale"
	scale.Parent = icon
	local function refresh()
		scale.Scale = if self:isTouch() then HudConstants.TOUCH_ICON_SCALE else 1
	end
	refresh()
	local connection = InputCategorizer.lastInputCategoryChanged:Connect(refresh)
	icon.Destroying:Connect(function()
		connection:Disconnect()
	end)
end

function HudLayoutManager._getRegionNames(self: HudLayoutManagerImpl): { string }
	local names: { string } = {}
	for name in self._regions do
		table.insert(names, name)
	end
	return names
end

return HudLayoutManager
