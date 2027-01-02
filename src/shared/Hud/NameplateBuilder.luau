--!strict

----------------------------------------------------------------------
-- NameplateBuilder
----------------------------------------------------------------------
-- View-only builder for the plate over a combatant's head: a name line,
-- a health bar showing a fraction, and the damage numbers that pop off it
-- when the health moves. No numbers on the bar itself — see
-- `NameplateConfig`.
--
-- One plate serves every combatant a player can look at — another
-- player, or the hub's training dummy. That is the point rather than a
-- convenience: the dummy is the only safe place to learn what a spell
-- does, so it has to teach the *same* display a real opponent will show.
-- If the two ever diverge, the tutorial is lying.
--
-- World-space, so like `PortalPanelBuilder.buildSign` it is not a HUD
-- element and carries no HudGate policy. It lives here rather than under
-- `Vfx/` because it is a readout: it must survive the reduced-effects
-- setting, and the numbers on it are the point.
--
-- Contains no discovery and no Humanoid wiring — `NameplateGui` finds
-- the combatants and pushes values in.
--
-- ## Distance
-- Nothing here tracks the camera. The plate is sized in studs, so the
-- engine shrinks it with its rig and it stays proportionate at any range
-- for free — see `NameplateConfig` for why pixel sizing was wrong and
-- what it costs at duel range.
----------------------------------------------------------------------

local TextService = game:GetService("TextService")
local TweenService = game:GetService("TweenService")

local HudKit = require(script.Parent.HudKit)
local HudTheme = require(script.Parent.HudTheme)
local NameplateConfig = require(script.Parent.NameplateConfig)

export type Nameplate = {
	gui: BillboardGui,
	-- Empty. Whoever has something to say about this combatant draws in it.
	badge: Frame,
	setName: (self: Nameplate, name: string) -> (),
	setHealth: (self: Nameplate, current: number, max: number) -> (),
	popDelta: (self: Nameplate, delta: number) -> (),
	setVisible: (self: Nameplate, visible: boolean) -> (),
	destroy: (self: Nameplate) -> (),
}

local NameplateBuilder = {}

-- The plate is exactly as tall as the three stacked pieces, so each of
-- them is a real measurement rather than a share of a fixed total. The
-- fractions below convert them into the Scale units the layout needs.
local PLATE_HEIGHT_STUDS = NameplateConfig.NAME_HEIGHT_STUDS
	+ NameplateConfig.ROW_GAP_STUDS
	+ NameplateConfig.BAR_HEIGHT_STUDS

-- Room for a badge beside a name as wide as the plate, on both sides so the
-- plate stays over the head. A billboard does not draw what is wholly outside it.
local SIDE_STUDS = NameplateConfig.BADGE_WIDTH_STUDS + NameplateConfig.BADGE_GAP_STUDS
local CANVAS_WIDTH_STUDS = NameplateConfig.PLATE_WIDTH_STUDS + 2 * SIDE_STUDS
local CANVAS_SIZE = UDim2.new(CANVAS_WIDTH_STUDS, 0, PLATE_HEIGHT_STUDS, 0)
local PLATE_FRACTION = NameplateConfig.PLATE_WIDTH_STUDS / CANVAS_WIDTH_STUDS
local NAME_FRACTION = NameplateConfig.NAME_HEIGHT_STUDS / PLATE_HEIGHT_STUDS
local BAR_FRACTION = NameplateConfig.BAR_HEIGHT_STUDS / PLATE_HEIGHT_STUDS
-- Where the bar starts: past the name and the gap.
local BAR_OFFSET_FRACTION =
	(NameplateConfig.NAME_HEIGHT_STUDS + NameplateConfig.ROW_GAP_STUDS) / PLATE_HEIGHT_STUDS

-- How far left of the plate's middle a name starts, as a share of its width.
local function nameReach(name: string): number
	local size = NameplateConfig.NAME_MEASURE_SIZE
	local width = TextService:GetTextSize(name, size, NameplateConfig.NAME_FONT, Vector2.new(math.huge, math.huge)).X
	local studs = width / size * NameplateConfig.NAME_HEIGHT_STUDS
	return math.min(studs / NameplateConfig.PLATE_WIDTH_STUDS, 1) / 2
end

local function fillColorFor(fraction: number): Color3
	if fraction <= NameplateConfig.LOW_THRESHOLD then
		return NameplateConfig.FILL_CRITICAL_COLOR
	elseif fraction <= NameplateConfig.MID_THRESHOLD then
		return NameplateConfig.FILL_WARNING_COLOR
	end
	return NameplateConfig.FILL_COLOR
end

-- Display text scaled to its row, with an outline that scales with it.
local function styleWorldText(label: TextLabel, font: Enum.Font, color: Color3): UIStroke?
	label.TextScaled = true
	local stroke = HudKit.styleText(label, { font = font, color = color })
	if stroke then
		stroke.StrokeSizingMode = Enum.StrokeSizingMode.ScaledSize
		stroke.Thickness = NameplateConfig.OUTLINE_RATIO
	end
	return stroke
end

function NameplateBuilder.build(anchor: BasePart): Nameplate
	local billboard = Instance.new("BillboardGui")
	billboard.Name = "Nameplate"
	billboard.Adornee = anchor
	billboard.Size = CANVAS_SIZE
	billboard.StudsOffsetWorldSpace = Vector3.new(0, NameplateConfig.HEIGHT_STUDS, 0)
	billboard.AlwaysOnTop = NameplateConfig.ALWAYS_ON_TOP
	billboard.MaxDistance = NameplateConfig.MAX_DISTANCE
	billboard.LightInfluence = 0
	-- A badge is taller than the plate.
	billboard.ClipsDescendants = false

	local body = Instance.new("Frame")
	body.Name = "Body"
	body.AnchorPoint = Vector2.new(0.5, 0)
	body.Position = UDim2.fromScale(0.5, 0)
	body.Size = UDim2.fromScale(PLATE_FRACTION, 1)
	body.BackgroundTransparency = 1
	body.Parent = billboard

	-- Rows are sized as fractions of the plate, so the studs in the config
	-- are the only place the layout is stated.
	local nameLabel = Instance.new("TextLabel")
	nameLabel.Name = "PlayerName"
	nameLabel.Size = UDim2.fromScale(1, NAME_FRACTION)
	nameLabel.Position = UDim2.fromScale(0, 0)
	nameLabel.BackgroundTransparency = 1
	styleWorldText(nameLabel, NameplateConfig.NAME_FONT, NameplateConfig.NAME_COLOR)
	nameLabel.Text = ""
	-- A player's name is never translated.
	nameLabel.AutoLocalize = false
	nameLabel.Parent = body

	local badge = Instance.new("Frame")
	badge.Name = "Badge"
	badge.AnchorPoint = Vector2.new(1, 1)
	badge.Size = UDim2.fromScale(
		NameplateConfig.BADGE_WIDTH_STUDS / NameplateConfig.PLATE_WIDTH_STUDS,
		NameplateConfig.BADGE_HEIGHT_STUDS / PLATE_HEIGHT_STUDS
	)
	badge.BackgroundTransparency = 1
	badge.Parent = body

	local track = Instance.new("Frame")
	track.Name = "Track"
	track.Size = UDim2.fromScale(1, BAR_FRACTION)
	track.Position = UDim2.fromScale(0, BAR_OFFSET_FRACTION)
	track.BackgroundColor3 = NameplateConfig.TRACK_COLOR
	track.BorderSizePixel = 0
	track.Parent = body

	local trackCorner = Instance.new("UICorner")
	trackCorner.CornerRadius = NameplateConfig.CORNER_RADIUS
	trackCorner.Parent = track

	local stroke = Instance.new("UIStroke")
	stroke.Color = HudTheme.COLOR.INK
	stroke.StrokeSizingMode = Enum.StrokeSizingMode.ScaledSize
	stroke.Thickness = NameplateConfig.OUTLINE_RATIO
	stroke.Parent = track

	local fill = Instance.new("Frame")
	fill.Name = "Fill"
	fill.Size = UDim2.fromScale(1, 1)
	fill.BackgroundColor3 = NameplateConfig.FILL_COLOR
	fill.BorderSizePixel = 0
	fill.Parent = track

	local fillCorner = Instance.new("UICorner")
	fillCorner.CornerRadius = NameplateConfig.CORNER_RADIUS
	fillCorner.Parent = fill

	local activeFillTween: Tween? = nil
	local popups: { [BillboardGui]: true } = {}

	local handle = {} :: Nameplate
	handle.gui = billboard
	handle.badge = badge

	function handle:setName(name: string)
		nameLabel.Text = name
		local gap = NameplateConfig.BADGE_GAP_STUDS / NameplateConfig.PLATE_WIDTH_STUDS
		badge.Position = UDim2.fromScale(0.5 - nameReach(name) - gap, NAME_FRACTION)
	end

	function handle:setHealth(current: number, max: number)
		local safeMax = math.max(max, 1)
		local fraction = math.clamp(current / safeMax, 0, 1)

		if activeFillTween then
			activeFillTween:Cancel()
		end
		activeFillTween = TweenService:Create(fill, NameplateConfig.FILL_TWEEN, {
			Size = UDim2.fromScale(fraction, 1),
			BackgroundColor3 = fillColorFor(fraction),
		})
		;(activeFillTween :: Tween):Play()
	end

	-- A positive delta is damage, a negative one a heal. Both are drawn,
	-- because a bar that moves without a number is the thing this plate
	-- exists to avoid.
	function handle:popDelta(delta: number)
		local magnitude = math.round(math.abs(delta))
		if magnitude <= 0 then
			return
		end

		local isDamage = delta > 0
		local popup = Instance.new("BillboardGui")
		popup.Name = "DamageNumber"
		popup.Adornee = anchor
		popup.Size = NameplateConfig.DAMAGE_SIZE
		popup.AlwaysOnTop = NameplateConfig.ALWAYS_ON_TOP
		popup.MaxDistance = NameplateConfig.MAX_DISTANCE
		popup.LightInfluence = 0

		local jitter = (math.random() * 2 - 1) * NameplateConfig.DAMAGE_JITTER_STUDS
		local startHeight = NameplateConfig.HEIGHT_STUDS + NameplateConfig.DAMAGE_START_OFFSET
		popup.StudsOffsetWorldSpace = Vector3.new(jitter, startHeight, 0)

		local label = Instance.new("TextLabel")
		label.Size = UDim2.fromScale(1, 1)
		label.BackgroundTransparency = 1
		local outline = styleWorldText(label, NameplateConfig.DAMAGE_FONT,
			if isDamage then NameplateConfig.DAMAGE_COLOR else NameplateConfig.HEAL_COLOR)
		label.AutoLocalize = false
		label.Text = string.format(
			if isDamage then NameplateConfig.DAMAGE_FORMAT else NameplateConfig.HEAL_FORMAT,
			magnitude
		)
		label.Parent = popup

		popup.Parent = anchor
		popups[popup] = true

		local rise = TweenService:Create(popup, NameplateConfig.DAMAGE_TWEEN, {
			StudsOffsetWorldSpace = Vector3.new(
				jitter,
				startHeight + NameplateConfig.DAMAGE_RISE_STUDS,
				0
			),
		})
		rise:Play()

		local fade = TweenService:Create(label, NameplateConfig.DAMAGE_FADE_TWEEN, {
			TextTransparency = 1,
		})
		local outlineFade = outline
			and TweenService:Create(outline, NameplateConfig.DAMAGE_FADE_TWEEN, { Transparency = 1 })

		task.delay(NameplateConfig.DAMAGE_FADE_DELAY, function()
			if popups[popup] then
				fade:Play()
				if outlineFade then
					outlineFade:Play()
				end
			end
		end)

		rise.Completed:Connect(function()
			popups[popup] = nil
			popup:Destroy()
		end)
	end

	-- Hidden rather than destroyed while the combatant is down: the rig is
	-- about to be replaced (a respawning dummy, a respawning player) and
	-- the plate for that one is built from scratch.
	function handle:setVisible(visible: boolean)
		billboard.Enabled = visible
	end

	function handle:destroy()
		if activeFillTween then
			activeFillTween:Cancel()
			activeFillTween = nil
		end
		for popup in popups do
			popup:Destroy()
		end
		table.clear(popups)
		billboard:Destroy()
	end

	return handle
end

return NameplateBuilder
