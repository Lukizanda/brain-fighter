--!strict

----------------------------------------------------------------------
-- HealthHeartBuilder
----------------------------------------------------------------------
-- The player's health: a heart that empties from the top, and a beat when
-- health is low. A shield fills the empty part blue, above the red, and adds
-- to the number; its blue rim shows even on a full heart.
-- View only; GameplayHudGui pushes the values.
--
-- The heart is drawn from Frames, so there is nothing to upload: two discs on
-- a square stood on its corner. A level is cut by a hard step in each piece's
-- gradient.
----------------------------------------------------------------------

local TweenService = game:GetService("TweenService")

local C = require(script.Parent.HealthHeartConfig)
local HudKit = require(script.Parent.HudKit)
local LowHealth = require(script.Parent.LowHealth)

export type HealthHeart = {
	gui: Frame,
	setValue: (self: HealthHeart, current: number, max: number) -> (),
	setShield: (self: HealthHeart, amount: number) -> (),
	-- `isStill`: show that health is low without moving (reduced effects).
	setLow: (self: HealthHeart, isLow: boolean, isStill: boolean) -> (),
	destroy: (self: HealthHeart) -> (),
}

-- One heart-shaped layer.
type Layer = {
	setShown: (isShown: boolean) -> (),
	setLevel: (level: number) -> (),
	pieces: { Frame },
}

local HealthHeartBuilder = {}

local SQUARE_ANGLE = 45
local DOWN = 90
local HALF_DIAGONAL = C.LOBE * math.sqrt(2) / 2
-- The discs sit on the middles of the square's two upper sides.
local DISC_OFFSET = C.LOBE * math.sqrt(2) / 4
local TOP = -(DISC_OFFSET + C.LOBE / 2)
local HEIGHT = HALF_DIAGONAL - TOP
local WIDTH = (DISC_OFFSET + C.LOBE / 2) * 2
-- From the middle of the square to the middle of the whole heart.
local LIFT = (HALF_DIAGONAL + TOP) / 2
-- The narrowest step a gradient takes.
local STEP = 0.001

local Z = { Glow = 1, Shield = 2, Ink = 3, Empty = 4, Lost = 5, ShieldFill = 6, Fill = 7, Gloss = 8, Number = 9 }

local function newLayer(name: string, rim: number, top: Color3, bottom: Color3, zIndex: number, parent: Instance): Layer
	local pieces: { Frame } = {}
	local cuts: { (level: number) -> () } = {}
	local function add(pieceName: string, offset: Vector2, angle: number, halfHeight: number)
		local size = Vector2.one * (C.LOBE + rim * 2)
		local piece = HudKit.iconPiece(name .. pieceName, size, offset - Vector2.new(0, LIFT), Color3.new(1, 1, 1), zIndex, parent)
		piece.Rotation = angle
		local corner = Instance.new("UICorner")
		corner.CornerRadius = if angle == 0 then UDim.new(0.5, 0) else UDim.new(0, rim)
		corner.Parent = piece

		-- Where the piece starts and ends, as shares of the heart's height, so
		-- the colours and the cut line up across all three.
		local from = (offset.Y - halfHeight - TOP) / HEIGHT
		local to = (offset.Y + halfHeight - TOP) / HEIGHT
		local gradient = Instance.new("UIGradient")
		gradient.Rotation = DOWN - angle
		gradient.Color = ColorSequence.new(
			top:Lerp(bottom, math.clamp(from, 0, 1)),
			top:Lerp(bottom, math.clamp(to, 0, 1))
		)
		gradient.Parent = piece
		table.insert(pieces, piece)
		table.insert(cuts, function(level: number)
			local cut = (1 - level - from) / (to - from)
			if cut <= STEP then
				gradient.Transparency = NumberSequence.new(0)
			elseif cut >= 1 - STEP then
				gradient.Transparency = NumberSequence.new(1)
			else
				gradient.Transparency = NumberSequence.new({
					NumberSequenceKeypoint.new(0, 1),
					NumberSequenceKeypoint.new(cut, 1),
					NumberSequenceKeypoint.new(math.min(cut + STEP, 1 - STEP / 2), 0),
					NumberSequenceKeypoint.new(1, 0),
				})
			end
		end)
	end
	add("Point", Vector2.zero, SQUARE_ANGLE, HALF_DIAGONAL)
	add("Left", Vector2.new(-DISC_OFFSET, -DISC_OFFSET), 0, C.LOBE / 2)
	add("Right", Vector2.new(DISC_OFFSET, -DISC_OFFSET), 0, C.LOBE / 2)

	return {
		pieces = pieces,
		setShown = function(isShown: boolean)
			for _, piece in pieces do
				piece.Visible = isShown
			end
		end,
		setLevel = function(level: number)
			for _, cut in cuts do
				cut(level)
			end
		end,
	}
end

function HealthHeartBuilder.build(): HealthHeart
	local gui = Instance.new("Frame")
	gui.Name = "HealthHeart"
	gui.Size = UDim2.fromOffset(WIDTH + C.RIM * 2, HEIGHT + C.RIM * 2)
	gui.BackgroundTransparency = 1
	local scale = Instance.new("UIScale")
	scale.Parent = gui

	local glow = newLayer("Glow", C.GLOW_RIM, C.GLOW_COLOR, C.GLOW_COLOR, Z.Glow, gui)
	local shield = newLayer("Shield", C.SHIELD_RIM, C.SHIELD_COLOR, C.SHIELD_COLOR, Z.Shield, gui)
	newLayer("Ink", C.RIM, C.INK_COLOR, C.INK_COLOR, Z.Ink, gui)
	newLayer("Empty", 0, C.EMPTY_COLOR, C.EMPTY_COLOR, Z.Empty, gui)
	local lost = newLayer("Lost", 0, C.LOST_COLOR, C.LOST_COLOR, Z.Lost, gui)
	-- It reaches down to the point; the red covers all but the top of it.
	local shieldFill = newLayer("ShieldFill", 0, C.SHIELD_TOP_COLOR, C.SHIELD_COLOR, Z.ShieldFill, gui)
	local fill = newLayer("Fill", 0, C.FILL_TOP_COLOR, C.FILL_COLOR, Z.Fill, gui)
	glow.setShown(false)
	shield.setShown(false)

	local gloss = HudKit.iconPiece("Gloss", C.GLOSS_SIZE, C.GLOSS_OFFSET, C.GLOSS_COLOR, Z.Gloss, gui)
	gloss.Rotation = C.GLOSS_ANGLE
	gloss.BackgroundTransparency = C.GLOSS_TRANSPARENCY
	local glossCorner = Instance.new("UICorner")
	glossCorner.CornerRadius = UDim.new(0.5, 0)
	glossCorner.Parent = gloss

	local number = HudKit.label({ name = "Number", size = C.NUMBER_SIZE, autoLocalize = false })
	number.Position = UDim2.fromOffset(0, C.NUMBER_Y)
	number.ZIndex = Z.Number
	number.Parent = gui

	-- Tweens run on these; each change cuts its layer again.
	local function newLevel(layer: Layer): NumberValue
		local level = Instance.new("NumberValue")
		level.Value = 1
		level.Changed:Connect(layer.setLevel)
		level.Parent = gui
		return level
	end
	local fillLevel = newLevel(fill)
	local shieldLevel = newLevel(shieldFill)
	local lostLevel = newLevel(lost)

	local health, maxHealth, shieldAmount = 0, 1, 0

	local lostWait: thread? = nil
	local beats: { Tween } = {}
	local lowState: string? = nil

	local function stopBeat()
		for _, beat in beats do
			beat:Cancel()
		end
		table.clear(beats)
		scale.Scale = 1
		for _, piece in glow.pieces do
			piece.BackgroundTransparency = 0
		end
	end

	local heart = { gui = gui } :: HealthHeart

	local function refresh()
		-- A shield left over does not keep a dead player going.
		local total = if health > 0 then health + shieldAmount else 0
		local level = math.clamp(total / maxHealth, 0, 1)
		number.Text = string.format(C.NUMBER_FORMAT, math.ceil(total))
		shield.setShown(shieldAmount > 0)
		TweenService:Create(fillLevel, C.FILL_TWEEN, { Value = math.clamp(health / maxHealth, 0, 1) }):Play()
		TweenService:Create(shieldLevel, C.FILL_TWEEN, { Value = level }):Play()
		if lostWait then
			task.cancel(lostWait)
		end
		lostWait = task.delay(C.LOST_LAG_SEC, function()
			lostWait = nil
			TweenService:Create(lostLevel, C.FILL_TWEEN, { Value = level }):Play()
		end)
	end

	function heart:setValue(current: number, max: number)
		health, maxHealth = current, math.max(max, 1)
		refresh()
	end

	function heart:setShield(amount: number)
		shieldAmount = math.max(amount, 0)
		refresh()
	end

	function heart:setLow(isLow: boolean, isStill: boolean)
		local state = LowHealth.stateOf(isLow, isStill)
		if state == lowState then
			return
		end
		lowState = state
		stopBeat()
		glow.setShown(isLow)
		if state == "Beating" then
			table.insert(beats, TweenService:Create(scale, LowHealth.BEAT, { Scale = C.BEAT_SCALE }))
			for _, piece in glow.pieces do
				piece.BackgroundTransparency = 1
				table.insert(beats, TweenService:Create(piece, LowHealth.BEAT, { BackgroundTransparency = 0 }))
			end
			for _, beat in beats do
				beat:Play()
			end
		end
	end

	function heart:destroy()
		stopBeat()
		if lostWait then
			task.cancel(lostWait)
			lostWait = nil
		end
		gui:Destroy()
	end

	return heart
end

return HealthHeartBuilder
