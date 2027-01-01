--!strict

----------------------------------------------------------------------
-- MemorizeButtonBuilder
----------------------------------------------------------------------
-- Button that triggers the Memorize action. Enabled when the buffer
-- is non-empty; flat grey when empty. Flashes green/red on outcome.
--
-- Returned handle:
--   .gui               Frame to register with HudLayoutManager
--   .activated         RBXScriptSignal — fires on button click
--   :setEnabled(b)     show active vs disabled state
--   :flashResult(ok)   green flash (true) or red flash (false)
--   :destroy()         clean up
----------------------------------------------------------------------

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService      = game:GetService("TweenService")

local HudKit = require(ReplicatedStorage.Shared.Hud.HudKit)
local Locale = require(ReplicatedStorage.Shared.Localization.Locale)
local Defaults = require(ReplicatedStorage.Shared.Hud.MemorizeButtonConfig)

export type Handle = {
	gui: Frame,
	activated: RBXScriptSignal,
	setEnabled: (self: Handle, enabled: boolean) -> (),
	flashResult: (self: Handle, ok: boolean) -> (),
	setValidWord: (self: Handle, active: boolean) -> (),
	destroy: (self: Handle) -> (),
}

local MemorizeButtonBuilder = {}

function MemorizeButtonBuilder.build(): Handle
	local kit = HudKit.button({
		name = "MemorizeButton",
		size = UDim2.fromOffset(Defaults.WIDTH, Defaults.HEIGHT),
		variant = Defaults.VARIANT,
		text = Locale.text(Defaults.LABEL_DEFAULT),
		textSize = Defaults.TEXT_SIZE,
		radius = Defaults.CORNER_RADIUS,
	})
	local container = kit.gui
	local face = kit.panel.face

	local highlight = face:FindFirstChild("Highlight") :: Frame

	-- The outcome tint sits on the face, under the label, so it does not
	-- fight `setEnabled` over the face's own colour.
	local flash = Instance.new("Frame")
	flash.Name = "Flash"
	flash.Size = UDim2.fromScale(1, 1)
	flash.BackgroundTransparency = 1
	flash.BorderSizePixel = 0
	flash.ZIndex = highlight.ZIndex
	local flashCorner = Instance.new("UICorner")
	flashCorner.CornerRadius = Defaults.CORNER_RADIUS
	flashCorner.Parent = flash
	flash.Parent = face

	local flashTween: Tween? = nil
	local validScaleTween: Tween? = nil
	local validStrokeTween: Tween? = nil

	local handle = {
		gui       = container,
		activated = kit.activated,
	} :: Handle

	function handle:setEnabled(e: boolean)
		kit:setEnabled(e)
	end

	function handle:flashResult(ok: boolean)
		if flashTween then flashTween:Cancel() end
		flash.BackgroundColor3 = if ok then Defaults.SUCCESS_COLOR else Defaults.FAILURE_COLOR
		flash.BackgroundTransparency = Defaults.FLASH_TRANSPARENCY
		local tween = TweenService:Create(
			flash,
			TweenInfo.new(Defaults.FLASH_DURATION, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
			{ BackgroundTransparency = 1 }
		)
		flashTween = tween
		tween:Play()
	end

	function handle:setValidWord(active: boolean)
		if validScaleTween then validScaleTween:Cancel() end
		if validStrokeTween then validStrokeTween:Cancel() end
		validScaleTween = nil
		validStrokeTween = nil

		local existingScale = container:FindFirstChildOfClass("UIScale")
		local existingRing = container:FindFirstChild(Defaults.VALID_STROKE_NAME)

		if active then
			local uiScale: UIScale = if existingScale then existingScale :: UIScale else Instance.new("UIScale")
			if not existingScale then
				uiScale.Scale = 1
				uiScale.Parent = container
			end
			local scaleTween = TweenService:Create(uiScale, Defaults.VALID_SCALE_TWEEN, { Scale = Defaults.VALID_SCALE_MAX })
			validScaleTween = scaleTween
			scaleTween:Play()

			-- A UIStroke on the container would draw under the panel's own
			-- rim, so the ring is a slightly larger Frame around it.
			local ring: Frame
			if existingRing then
				ring = existingRing :: Frame
			else
				local outset = Defaults.VALID_STROKE_OUTSET
				ring = Instance.new("Frame")
				ring.Name = Defaults.VALID_STROKE_NAME
				ring.Position = UDim2.fromOffset(-outset, -outset)
				ring.Size = UDim2.new(1, outset * 2, 1, outset * 2)
				ring.BackgroundTransparency = 1
				ring.BorderSizePixel = 0
				local corner = Instance.new("UICorner")
				corner.CornerRadius = Defaults.CORNER_RADIUS
				corner.Parent = ring
				local newStroke = Instance.new("UIStroke")
				newStroke.Color = Defaults.VALID_STROKE_COLOR
				newStroke.Thickness = Defaults.VALID_STROKE_THICKNESS
				newStroke.Parent = ring
				ring.Parent = container
			end
			local stroke = ring:FindFirstChildOfClass("UIStroke") :: UIStroke
			local strokeTween = TweenService:Create(stroke, Defaults.VALID_STROKE_PULSE_TWEEN, {
				Transparency = Defaults.VALID_STROKE_PULSE_TRANSPARENCY,
			})
			validStrokeTween = strokeTween
			strokeTween:Play()
		else
			if existingScale then existingScale:Destroy() end
			if existingRing then existingRing:Destroy() end
		end
	end

	function handle:destroy()
		if flashTween then flashTween:Cancel() end
		if validScaleTween then validScaleTween:Cancel() end
		if validStrokeTween then validStrokeTween:Cancel() end
		kit:destroy()
	end

	-- Start disabled
	kit:setEnabled(false)

	return handle
end

return MemorizeButtonBuilder
