--!strict

----------------------------------------------------------------------
-- AttributeBarBuilder
----------------------------------------------------------------------
-- Reusable resource-bar component (Health, Shield, Stamina, Mana, etc.).
-- Purely visual: no data binding, no listeners. An Adapter owns the
-- binding and pushes updates via `:setValue(current, max)`.
--
-- Returned handle:
--   .gui              Frame to register with HudLayoutManager
--   :setValue(cur, m) update fill + numeric readout (tweens to new)
--   :setShield(n)     show a shield of n over the fill; 0 hides it
--   :setColor(c3)     override fill color
--   :destroy()        clean up frame + tweens
--
-- Config merge rule: `build(config)` takes per-bar overrides; anything
-- not specified falls back to AttributeBarConfig defaults.
----------------------------------------------------------------------

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")

local HudKit = require(ReplicatedStorage.Shared.Hud.HudKit)
local Locale = require(ReplicatedStorage.Shared.Localization.Locale)
local Defaults = require(ReplicatedStorage.Shared.Hud.AttributeBarConfig)

export type Config = {
	name: string,           -- label text ("Health", "Stamina", ...)
	color: Color3,          -- fill color when at full/comfortable value
	warningColor: Color3?,  -- optional: color below MID_THRESHOLD
	criticalColor: Color3?, -- optional: color below LOW_THRESHOLD
	width: number?,
	height: number?,
	showLabel: boolean?,    -- default true
	showNumeric: boolean?,  -- default true
}

export type Handle = {
	gui: Frame,
	setValue: (self: Handle, current: number, max: number) -> (),
	setShield: (self: Handle, amount: number) -> (),
	setColor: (self: Handle, c: Color3) -> (),
	playGainSweep: (self: Handle) -> (),
	playDrainRipple: (self: Handle) -> (),
	setCapGlow: (self: Handle, active: boolean) -> (),
	destroy: (self: Handle) -> (),
}

local AttributeBarBuilder = {}

local function resolveFillColor(config: Config, fraction: number): Color3
	if fraction <= Defaults.LOW_THRESHOLD and config.criticalColor then
		return config.criticalColor
	elseif fraction <= Defaults.MID_THRESHOLD and config.warningColor then
		return config.warningColor
	end
	return config.color
end

function AttributeBarBuilder.build(config: Config): Handle
	local width = config.width or Defaults.BAR_WIDTH
	local height = config.height or Defaults.BAR_HEIGHT
	local showLabel = if config.showLabel == nil then true else config.showLabel
	local showNumeric = if config.showNumeric == nil then true else config.showNumeric

	local function addCorner(target: GuiObject)
		local corner = Instance.new("UICorner")
		corner.CornerRadius = Defaults.CORNER_RADIUS
		corner.Parent = target
	end

	-- A navy pill holding the label and the track.
	local panel = HudKit.panel({
		name = "AttributeBar_" .. config.name,
		size = UDim2.fromOffset(width, height),
		variant = "panel",
		radius = Defaults.CORNER_RADIUS,
		edge = 0,
	})
	local container = panel.gui

	local margin = Defaults.TRACK_MARGIN
	local trackLeft = if showLabel
		then Defaults.LABEL_INSET + Defaults.LABEL_WIDTH + Defaults.LABEL_GAP
		else margin
	local trackPosition = UDim2.fromOffset(trackLeft, margin)
	local trackSize = UDim2.new(1, -trackLeft - margin, 1, -margin * 2)

	-- The cap glow rings the track's ink rim, so it has its own Frame just
	-- outside that rim and under the track.
	local glowFrame = Instance.new("Frame")
	glowFrame.Name = "CapGlow"
	glowFrame.Position = trackPosition - UDim2.fromOffset(Defaults.TRACK_STROKE, Defaults.TRACK_STROKE)
	glowFrame.Size = trackSize + UDim2.fromOffset(Defaults.TRACK_STROKE * 2, Defaults.TRACK_STROKE * 2)
	glowFrame.BackgroundTransparency = 1
	glowFrame.BorderSizePixel = 0
	glowFrame.ZIndex = panel.face.ZIndex
	addCorner(glowFrame)
	glowFrame.Parent = panel.face

	-- Background track
	local track = Instance.new("Frame")
	track.Name = "Track"
	track.Position = trackPosition
	track.Size = trackSize
	track.BackgroundColor3 = Defaults.TRACK_COLOR
	track.BorderSizePixel = 0
	track.ZIndex = panel.face.ZIndex + 1
	addCorner(track)
	local trackStroke = Instance.new("UIStroke")
	trackStroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	trackStroke.Color = Defaults.INK_COLOR
	trackStroke.Thickness = Defaults.TRACK_STROKE
	trackStroke.Parent = track
	track.Parent = panel.face

	-- Delayed damage indicator (behind fill, fades to match new value)
	local damageFill = Instance.new("Frame")
	damageFill.Name = "DamageFill"
	damageFill.Size = UDim2.new(1, 0, 1, 0)
	damageFill.BackgroundColor3 = Defaults.DAMAGE_BAR_COLOR
	damageFill.BorderSizePixel = 0
	addCorner(damageFill)
	damageFill.Parent = track

	-- Live fill. The Frame is white and its gradient carries both colours.
	local fill = Instance.new("Frame")
	fill.Name = "Fill"
	fill.Size = UDim2.new(1, 0, 1, 0)
	fill.BackgroundColor3 = Defaults.HIGHLIGHT_COLOR
	fill.BorderSizePixel = 0
	addCorner(fill)
	fill.Parent = track

	local fillGradient = Instance.new("UIGradient")
	fillGradient.Rotation = 90
	fillGradient.Parent = fill

	local shine = Instance.new("Frame")
	shine.Name = "Shine"
	shine.Position = UDim2.fromOffset(Defaults.HIGHLIGHT_INSET_X, Defaults.HIGHLIGHT_INSET_Y)
	shine.Size = UDim2.new(1, -Defaults.HIGHLIGHT_INSET_X * 2, 0, Defaults.HIGHLIGHT_HEIGHT)
	shine.BackgroundColor3 = Defaults.HIGHLIGHT_COLOR
	shine.BackgroundTransparency = Defaults.HIGHLIGHT_TRANSPARENCY
	shine.BorderSizePixel = 0
	addCorner(shine)
	shine.Parent = fill

	local function paintFill(color: Color3)
		local top = if color == Defaults.HEALTH_COLOR
			then Defaults.HEALTH_TOP_COLOR
			else color:Lerp(Defaults.HIGHLIGHT_COLOR, Defaults.FILL_TOP_LIGHTEN)
		fillGradient.Color = ColorSequence.new(top, color)
	end
	paintFill(config.color)

	local numericText: TextLabel?

	if showLabel then
		local title = Defaults.TITLES[config.name]
		local labelText = HudKit.label({
			name = "Label",
			text = if title then Locale.text(title) else string.upper(config.name),
			font = Defaults.LABEL_FONT,
			size = Defaults.LABEL_SIZE,
			color = Defaults.LABEL_COLOR,
			xAlign = Enum.TextXAlignment.Left,
		})
		labelText.Position = UDim2.fromOffset(Defaults.LABEL_INSET, 0)
		labelText.Size = UDim2.new(0, Defaults.LABEL_WIDTH, 1, 0)
		labelText.Parent = panel.face
	end

	if showNumeric then
		local numeric = HudKit.label({
			name = "Numeric",
			text = Defaults.NUMERIC_PLACEHOLDER,
			font = Defaults.TEXT_FONT,
			size = Defaults.TEXT_SIZE,
			color = Defaults.TEXT_COLOR,
			xAlign = Enum.TextXAlignment.Right,
			autoLocalize = false,
		})
		numeric.AnchorPoint = Vector2.new(1, 0.5)
		numeric.Position = UDim2.new(1, -Defaults.NUMERIC_RIGHT_INSET, 0.5, 0)
		numeric.Size = UDim2.new(Defaults.NUMERIC_WIDTH_FRACTION, 0, 1, 0)
		numeric.ZIndex = fill.ZIndex + 1
		numeric.Parent = track
		numericText = numeric
	end

	local shieldStrip = Instance.new("Frame")
	shieldStrip.Name = "ShieldStrip"
	shieldStrip.Size = UDim2.new(0, 0, 0, Defaults.SHIELD_STRIP_HEIGHT)
	shieldStrip.BackgroundColor3 = Defaults.SHIELD_COLOR
	shieldStrip.BorderSizePixel = 0
	shieldStrip.ZIndex = fill.ZIndex + 1
	shieldStrip.Visible = false
	addCorner(shieldStrip)
	shieldStrip.Parent = track

	local shieldText = HudKit.label({
		name = "ShieldNumeric",
		font = Defaults.LABEL_FONT,
		size = Defaults.SHIELD_TEXT_SIZE,
		color = Defaults.TEXT_COLOR,
		xAlign = Enum.TextXAlignment.Left,
	})
	shieldText.AnchorPoint = Vector2.new(0, 0.5)
	shieldText.Position = UDim2.new(0, Defaults.SHIELD_TEXT_LEFT_INSET, 0.5, 0)
	shieldText.Size = UDim2.new(Defaults.NUMERIC_WIDTH_FRACTION, 0, 1, 0)
	shieldText.ZIndex = fill.ZIndex + 1
	shieldText.Visible = false
	shieldText.Parent = track

	local shieldScale = Instance.new("UIScale")
	shieldScale.Parent = shieldText

	-- Mutable handle state
	local lastMax = 1
	local lastShield = 0
	local lastTweens: { Tween } = {}
	local lastFraction = 0
	local capGlowTween: Tween? = nil
	local CAP_GLOW_STROKE_NAME = "CapGlowStroke"

	local function cancelTweens()
		for _, t in lastTweens do
			t:Cancel()
		end
		table.clear(lastTweens)
	end

	local handle = {
		gui = container,
	} :: Handle

	function handle:setValue(current: number, max: number)
		local safeMax = math.max(max, 1)
		local fraction = math.clamp(current / safeMax, 0, 1)
		lastFraction = fraction
		lastMax = safeMax

		local fillTween = TweenService:Create(fill, Defaults.FILL_TWEEN,
			{ Size = UDim2.new(fraction, 0, 1, 0) })
		fillTween:Play()
		table.insert(lastTweens, fillTween)

		paintFill(resolveFillColor(config, fraction))

		task.delay(Defaults.DAMAGE_LAG_SECONDS, function()
			-- damageFill may have been destroyed during the lag
			if not damageFill.Parent then return end
			local t = TweenService:Create(damageFill, Defaults.FILL_TWEEN,
				{ Size = UDim2.new(fraction, 0, 1, 0) })
			t:Play()
			table.insert(lastTweens, t)
		end)

		if numericText then
			numericText.Text = string.format(Defaults.NUMERIC_FORMAT, math.ceil(current))
		end
	end

	function handle:setShield(amount: number)
		local grew = amount > lastShield
		lastShield = amount
		shieldStrip.Visible = amount > 0
		shieldText.Visible = amount > 0
		shieldText.Text = Locale.format(Defaults.SHIELD_NUMERIC_FORMAT, { math.ceil(amount) })
		TweenService:Create(shieldStrip, Defaults.FILL_TWEEN, {
			Size = UDim2.new(math.clamp(amount / lastMax, 0, 1), 0, 0, Defaults.SHIELD_STRIP_HEIGHT),
		}):Play()
		if grew then
			shieldScale.Scale = Defaults.SHIELD_POP_SCALE
			TweenService:Create(shieldScale, Defaults.SHIELD_POP_TWEEN, { Scale = 1 }):Play()
		end
	end

	function handle:setColor(c: Color3)
		config.color = c
		paintFill(c)
	end

	function handle:playGainSweep()
		local overlay = Instance.new("Frame")
		overlay.Name = "GainSweepOverlay"
		overlay.Size = UDim2.new(0, Defaults.GAIN_SWEEP_START_WIDTH, 1, 0)
		overlay.Position = UDim2.new(0, 0, 0, 0)
		overlay.BackgroundColor3 = Defaults.GAIN_SWEEP_COLOR
		overlay.BackgroundTransparency = Defaults.GAIN_SWEEP_TRANSPARENCY
		overlay.BorderSizePixel = 0
		overlay.ZIndex = fill.ZIndex + 1
		overlay.Parent = track
		local sweepTween = TweenService:Create(overlay, Defaults.GAIN_SWEEP_TWEEN, {
			Size = UDim2.new(lastFraction, 0, 1, 0),
		})
		sweepTween:Play()
		-- Enum.PlaybackState, not the legacy Enum.TweenStatus — see the
		-- same fix in SpellMenuBuilder. TweenStatus has no "Cancelled"
		-- member, so this handler used to throw before doing any work.
		sweepTween.Completed:Connect(function(status: Enum.PlaybackState)
			if status == Enum.PlaybackState.Cancelled then return end
			if not overlay.Parent then return end
			local fadeTween = TweenService:Create(overlay, Defaults.GAIN_SWEEP_FADE, { BackgroundTransparency = 1 })
			fadeTween:Play()
			fadeTween.Completed:Connect(function()
				if overlay.Parent then overlay:Destroy() end
			end)
		end)
	end

	function handle:playDrainRipple()
		for i = 0, Defaults.DRAIN_RIPPLE_COUNT - 1 do
			task.delay(i * Defaults.DRAIN_RIPPLE_STAGGER, function()
				if not fill.Parent then return end
				local ring = Instance.new("Frame")
				ring.Name = "DrainRipple"
				ring.Size = UDim2.new(0, Defaults.DRAIN_RIPPLE_START_SIZE, 0, Defaults.DRAIN_RIPPLE_START_SIZE)
				ring.AnchorPoint = Vector2.new(0.5, 0.5)
				ring.Position = UDim2.new(lastFraction, 0, 0.5, 0)
				ring.BackgroundColor3 = Defaults.DRAIN_RIPPLE_COLOR
				ring.BackgroundTransparency = Defaults.DRAIN_RIPPLE_TRANSPARENCY
				ring.BorderSizePixel = 0
				local corner = Instance.new("UICorner")
				corner.CornerRadius = UDim.new(Defaults.DRAIN_RIPPLE_CORNER_SCALE, 0)
				corner.Parent = ring
				ring.Parent = track
				local rippleTween = TweenService:Create(ring, Defaults.DRAIN_RIPPLE_TWEEN, {
					Size = UDim2.new(0, Defaults.DRAIN_RIPPLE_END_SIZE, 0, Defaults.DRAIN_RIPPLE_END_SIZE),
					BackgroundTransparency = 1,
				})
				rippleTween:Play()
				rippleTween.Completed:Connect(function()
					if ring.Parent then ring:Destroy() end
				end)
			end)
		end
	end

	function handle:setCapGlow(active: boolean)
		if capGlowTween then
			capGlowTween:Cancel()
			capGlowTween = nil
		end
		local stroke = glowFrame:FindFirstChild(CAP_GLOW_STROKE_NAME)
		if active then
			if not stroke then
				local newStroke = Instance.new("UIStroke")
				newStroke.Name = CAP_GLOW_STROKE_NAME
				newStroke.Color = config.color
				newStroke.Thickness = Defaults.CAP_STROKE_MIN
				newStroke.Parent = glowFrame
				stroke = newStroke
			end
			local tween = TweenService:Create(stroke :: UIStroke, Defaults.CAP_GLOW_TWEEN, {
				Thickness = Defaults.CAP_STROKE_MAX,
			})
			capGlowTween = tween
			tween:Play()
		elseif stroke then
			stroke:Destroy()
		end
	end

	function handle:destroy()
		cancelTweens()
		if capGlowTween then
			capGlowTween:Cancel()
			capGlowTween = nil
		end
		container:Destroy()
	end

	return handle
end

return AttributeBarBuilder
