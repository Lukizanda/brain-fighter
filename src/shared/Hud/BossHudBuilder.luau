--!strict

----------------------------------------------------------------------
-- BossHudBuilder
----------------------------------------------------------------------
-- View-only builder for the boss health bar + phase indicator. Contains
-- no remote wiring — BossHudGui listens to BossHealthChanged /
-- BossPhaseChanged and drives the handle.
----------------------------------------------------------------------

local TweenService = game:GetService("TweenService")

local BossHudConfig = require(script.Parent.BossHudConfig)
local HudKit = require(script.Parent.HudKit)
local Locale = require(script.Parent.Parent.Localization.Locale)

export type BossHud = {
	screenGui: ScreenGui,
	phaseLabel: TextLabel,
	setHealthFraction: (self: BossHud, fraction: number) -> (),
	setPhase: (self: BossHud, phaseIndex: number) -> (),
	setShown: (self: BossHud, shown: boolean) -> (),
	-- The fight's scale; hidden at 1.
	setFighters: (self: BossHud, fighters: number) -> (),
	-- The fight just grew: the bar flashes gold and the health added shows.
	pulseGrowth: (self: BossHud, addedHealth: number) -> (),
	-- Ward letters still to pop; 0 when the boss has no ward up.
	setWardLetters: (self: BossHud, lettersLeft: number) -> (),
	destroy: (self: BossHud) -> (),
}

-- Above the panel's face and its highlight strip.
local CONTENT_Z = 3

local BossHudBuilder = {}

-- Display text that shrinks to fit its box.
local function styleTopText(label: TextLabel, color: Color3)
	HudKit.styleText(label, { size = BossHudConfig.TEXT_SIZE, color = color })
	HudKit.fitText(label, BossHudConfig.TEXT_SIZE)
end

function BossHudBuilder.build(): BossHud
	local screenGui = Instance.new("ScreenGui")
	-- The kit's edge/face/content ZIndexes compare within a parent.
	screenGui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
	screenGui.Name = "BossHudGui"
	screenGui.ResetOnSpawn = false
	screenGui.IgnoreGuiInset = true

	local panel = HudKit.panel({
		name = "BossHud",
		size = BossHudConfig.CONTAINER_SIZE,
		variant = "panel",
		radius = BossHudConfig.CORNER_RADIUS,
	})
	local container = panel.gui
	container.Position = BossHudConfig.CONTAINER_POSITION
	container.AnchorPoint = Vector2.new(0.5, 0)
	container.Visible = false -- hidden until boss spawns
	container.Parent = screenGui

	local topRow = Instance.new("Frame")
	topRow.Name = "TopRow"
	topRow.Size = BossHudConfig.TOP_ROW_SIZE
	topRow.Position = BossHudConfig.TOP_ROW_POSITION
	topRow.BackgroundTransparency = 1
	topRow.ZIndex = CONTENT_Z
	topRow.Parent = panel.face

	local nameLabel = Instance.new("TextLabel")
	nameLabel.Name = "NameLabel"
	nameLabel.Size = BossHudConfig.NAME_SIZE
	nameLabel.BackgroundTransparency = 1
	nameLabel.TextXAlignment = Enum.TextXAlignment.Left
	styleTopText(nameLabel, BossHudConfig.NAME_COLOR)
	nameLabel.Text = Locale.text(BossHudConfig.NAME_TEXT)
	nameLabel.Parent = topRow

	local phaseLabel = Instance.new("TextLabel")
	phaseLabel.Name = "PhaseLabel"
	phaseLabel.Size = BossHudConfig.PHASE_SIZE
	phaseLabel.Position = BossHudConfig.PHASE_POSITION
	phaseLabel.BackgroundTransparency = 1
	phaseLabel.TextXAlignment = Enum.TextXAlignment.Right
	styleTopText(phaseLabel, BossHudConfig.PHASE_COLOR)
	phaseLabel.Text = Locale.format(BossHudConfig.PHASE_FORMAT, { BossHudConfig.PHASE_LABELS[1] })
	phaseLabel.Visible = false -- hidden by default; toggled by the coordinator's debug hotkey
	phaseLabel.Parent = topRow

	local function scaleText(name: string, position: UDim2, size: UDim2): TextLabel
		local label = Instance.new("TextLabel")
		label.Name = name
		label.Text = ""
		label.Position = position
		label.Size = size
		label.BackgroundTransparency = 1
		label.TextXAlignment = Enum.TextXAlignment.Left
		styleTopText(label, BossHudConfig.SCALE_COLOR)
		label.Visible = false
		label.Parent = topRow
		return label
	end
	local scaleLabel = scaleText("ScaleLabel", BossHudConfig.SCALE_POSITION, BossHudConfig.SCALE_SIZE)
	scaleLabel.AutoLocalize = false -- a sign and digits
	local gainLabel = scaleText("GainLabel", BossHudConfig.GAIN_POSITION, BossHudConfig.GAIN_SIZE)
	local gainToken = 0

	local wardLabel = scaleText("WardLabel", BossHudConfig.WARD_POSITION, BossHudConfig.WARD_SIZE)
	wardLabel.TextColor3 = BossHudConfig.WARD_COLOR
	wardLabel.TextXAlignment = Enum.TextXAlignment.Right
	local wardLetters = 0
	local function showWard()
		wardLabel.Visible = wardLetters > 0 and not gainLabel.Visible
	end

	local barBg = Instance.new("Frame")
	barBg.Name = "BarBg"
	barBg.Size = BossHudConfig.BAR_BG_SIZE
	barBg.Position = BossHudConfig.BAR_BG_POSITION
	barBg.BackgroundColor3 = BossHudConfig.BAR_BG_COLOR
	barBg.BorderSizePixel = 0
	barBg.ClipsDescendants = true
	barBg.ZIndex = CONTENT_Z
	barBg.Parent = panel.face

	local function round(frame: GuiObject)
		local corner = Instance.new("UICorner")
		corner.CornerRadius = BossHudConfig.BAR_CORNER_RADIUS
		corner.Parent = frame
	end
	round(barBg)
	local rim = Instance.new("UIStroke")
	rim.Color = BossHudConfig.BAR_RIM_COLOR
	rim.Thickness = BossHudConfig.BAR_RIM
	rim.Parent = barBg

	-- The gradient carries both reds, so the fill under it is plain white.
	local barFill = Instance.new("Frame")
	barFill.Name = "Fill"
	barFill.Size = UDim2.new(1, 0, 1, 0)
	barFill.BackgroundColor3 = Color3.new(1, 1, 1)
	barFill.BorderSizePixel = 0
	barFill.Parent = barBg
	round(barFill)
	local gradient = Instance.new("UIGradient")
	gradient.Rotation = 90
	gradient.Color = ColorSequence.new(BossHudConfig.BAR_FILL_TOP_COLOR, BossHudConfig.BAR_FILL_COLOR)
	gradient.Parent = barFill

	-- Laid over the fill so a flash is true gold, not gold through the red.
	local flash = Instance.new("Frame")
	flash.Name = "Flash"
	flash.Size = UDim2.fromScale(1, 1)
	flash.BackgroundColor3 = BossHudConfig.SCALE_COLOR
	flash.BackgroundTransparency = 1
	flash.BorderSizePixel = 0
	flash.Parent = barFill
	round(flash)

	local handle: BossHud = {
		screenGui = screenGui,
		phaseLabel = phaseLabel,
		setHealthFraction = function(_self, fraction: number)
			local clamped = math.clamp(fraction, 0, 1)
			TweenService:Create(barFill, BossHudConfig.BAR_TWEEN, {
				Size = UDim2.new(clamped, 0, 1, 0),
			}):Play()
		end,
		setPhase = function(_self, phaseIndex: number)
			local label = BossHudConfig.PHASE_LABELS[phaseIndex] or tostring(phaseIndex)
			phaseLabel.Text = Locale.format(BossHudConfig.PHASE_FORMAT, { label })
		end,
		setShown = function(_self, shown: boolean)
			container.Visible = shown
		end,
		setFighters = function(_self, fighters: number)
			scaleLabel.Text = string.format(BossHudConfig.SCALE_FORMAT, fighters)
			scaleLabel.Visible = fighters > 1
		end,
		pulseGrowth = function(_self, addedHealth: number)
			gainToken += 1
			local token = gainToken
			gainLabel.Text = Locale.format(BossHudConfig.GAIN_FORMAT, { math.floor(addedHealth) })
			gainLabel.Visible = true
			showWard()
			TweenService:Create(flash, BossHudConfig.PULSE_TWEEN, {
				BackgroundTransparency = 0,
			}):Play()
			task.delay(BossHudConfig.GAIN_SHOW_SEC, function()
				if token == gainToken then
					gainLabel.Visible = false
					showWard()
				end
			end)
		end,
		setWardLetters = function(_self, lettersLeft: number)
			wardLetters = lettersLeft
			wardLabel.Text = if lettersLeft == 1
				then Locale.text(BossHudConfig.WARD_FORMAT_LAST)
				else Locale.format(BossHudConfig.WARD_FORMAT, { lettersLeft })
			showWard()
		end,
		destroy = function(self)
			self.screenGui:Destroy()
		end,
	}

	return handle
end

return BossHudBuilder
