--!strict

----------------------------------------------------------------------
-- MindFullIndicatorBuilder
----------------------------------------------------------------------
-- Warning banner shown when the WordBuffer is full (player can't shoot).
-- Purely visual — the client script drives :setActive(bool).
--
-- Returned handle:
--   .gui            Frame to register with HudLayoutManager
--   :setActive(b)   show (true) / hide (false) with a tween
--   :destroy()      clean up
----------------------------------------------------------------------

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService      = game:GetService("TweenService")

local HudKit = require(ReplicatedStorage.Shared.Hud.HudKit)
local Locale = require(ReplicatedStorage.Shared.Localization.Locale)
local Defaults = require(ReplicatedStorage.Shared.Hud.MindFullIndicatorConfig)
local MemorizeButtonConfig = require(ReplicatedStorage.Shared.Hud.MemorizeButtonConfig)

export type Handle = {
	gui: Frame,
	setActive: (self: Handle, active: boolean) -> (),
	destroy: (self: Handle) -> (),
}

local MindFullIndicatorBuilder = {}

function MindFullIndicatorBuilder.build(): Handle
	-- The container holds the place at the top centre of its region; the
	-- card inside it tilts and pops.
	local container = Instance.new("Frame")
	container.Name = "MindFullIndicator"
	container.AnchorPoint = Vector2.new(0.5, 0)
	container.Position = UDim2.fromScale(0.5, 0)
	container.Size = UDim2.new(0, Defaults.WIDTH, 0, Defaults.HEIGHT)
	container.BackgroundTransparency = 1
	container.BorderSizePixel = 0

	local panel = HudKit.panel({
		name = "Card",
		size = UDim2.fromScale(1, 1),
		variant = "panel",
		radius = Defaults.CORNER_RADIUS,
		edge = 0,
		highlight = false,
	})
	panel.gui.Parent = container
	panel.gui.AnchorPoint = Vector2.new(0.5, 0.5)
	panel.gui.Position = UDim2.fromScale(0.5, 0.5)
	panel.gui.Rotation = Defaults.TILT_DEGREES

	local label = HudKit.label({
		name = "Label",
		text = Locale.format(Defaults.TEXT, { Locale.text(MemorizeButtonConfig.LABEL_DEFAULT) }),
		font = Defaults.FONT,
		size = Defaults.TEXT_SIZE,
		color = Defaults.TEXT_COLOR,
	})
	label.Position = UDim2.fromOffset(Defaults.TEXT_INSET_X, 0)
	label.Size = UDim2.new(1, -Defaults.TEXT_INSET_X * 2, 1, 0)
	HudKit.fitText(label, Defaults.TEXT_SIZE)
	label.Parent = panel.face
	local labelStroke = label:FindFirstChildOfClass("UIStroke") :: UIStroke

	-- Everything that fades, with its transparency when shown.
	local fades: { { target: Instance, property: string, shown: number } } = {
		{ target = panel.face, property = "BackgroundTransparency", shown = Defaults.BACKGROUND_TRANSPARENCY },
		{ target = panel.stroke, property = "Transparency", shown = 0 },
		{ target = label, property = "TextTransparency", shown = 0 },
		{ target = labelStroke, property = "Transparency", shown = 0 },
	}

	local activeTweens: { Tween } = {}
	local isActive = false

	local handle = { gui = container } :: Handle

	function handle:setActive(active: boolean)
		if active == isActive then return end
		isActive = active

		for _, t in activeTweens do
			t:Cancel()
		end
		table.clear(activeTweens)

		local info = if active then Defaults.TWEEN_IN else Defaults.TWEEN_OUT
		for _, fade in fades do
			local goal = { [fade.property] = if active then fade.shown else 1 }
			local tween = TweenService:Create(fade.target, info, goal)
			table.insert(activeTweens, tween)
			tween:Play()
		end
		if active then
			HudKit.popIn(panel.gui)
		end
	end

	function handle:destroy()
		for _, t in activeTweens do
			t:Cancel()
		end
		container:Destroy()
	end

	-- Start hidden
	for _, fade in fades do
		(fade.target :: any)[fade.property] = 1
	end

	return handle
end

return MindFullIndicatorBuilder
