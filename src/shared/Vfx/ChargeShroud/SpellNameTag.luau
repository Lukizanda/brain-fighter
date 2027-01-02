--!strict

----------------------------------------------------------------------
-- SpellNameTag — the words over a charging head, in the school's colours,
-- with small pieces of its element circling them.
----------------------------------------------------------------------
-- The words are a BillboardGui on the head. The ornaments are real parts on
-- a ring that faces the camera and tips toward it: the near half passes under
-- the words and the far half over them, so a letter is never covered.
--
-- CLIENT ONLY. Whoever makes a tag steps it until it says it is finished.
----------------------------------------------------------------------

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")

local HudTheme = require(ReplicatedStorage.Shared.Hud.HudTheme)
local ShroudConfig = require(ReplicatedStorage.Shared.Vfx.ChargeShroud.ShroudConfig)
local ShroudPart = require(ReplicatedStorage.Shared.Vfx.ChargeShroud.ShroudPart)

-- Above the head's middle. Clears a rival's nameplate (NameplateConfig puts
-- its top near 3.3) and the ornaments passing under the words.
local HEIGHT_STUDS = 4.8
-- The words are scaled to fit this box, in studs.
local WIDTH_STUDS = 9
local TEXT_HEIGHT_STUDS = 1.6
-- At range a rival should read that you are charging, not exactly what.
local MAX_DISTANCE_STUDS = 120

-- Lifts the words clear of the scene's haze.
local BRIGHTNESS = 1.5
local PLAIN_STROKE_COLOR = Color3.fromRGB(12, 10, 18)
local GRADIENT_ROTATION_DEG = 90

-- Grows from nothing and settles past full size, so a tier crossing is an
-- event and not a swap of words.
local POP_TWEEN = TweenInfo.new(0.22, Enum.EasingStyle.Back, Enum.EasingDirection.Out)

-- A cast lifts the words away; anything else just fades them.
local RISE_SEC = 0.3
local RISE_STUDS = 1.2
local FADE_SEC = 0.14

local ORNAMENT_COUNT = NumberRange.new(4, 9)
local ORNAMENT_TURN_DEG_PER_SEC = NumberRange.new(70, 130)
-- The ring round the words: past their ends, above and below, near and far.
local ORNAMENT_SIDE_GAP_STUDS = 0.8
local ORNAMENT_RISE_STUDS = 1.5
local ORNAMENT_DEPTH_STUDS = 1
local ORNAMENT_BOB_STUDS = 0.12
local ORNAMENT_BOB_RAD_PER_SEC = 5
local ORNAMENT_GROW_SEC = 0.2
-- How fast the ring follows a longer or shorter name.
local WIDTH_FOLLOW_PER_SEC = 12
local FULL_TURN = math.pi * 2

type Ornament = {
	piece: ShroudPart.Piece,
	grown: number,
}

export type Tag = {
	head: BasePart,
	element: ShroudConfig.Element,
	countScale: number,
	gui: BillboardGui,
	text: TextLabel,
	gradient: UIGradient,
	outline: UIStroke,
	scale: UIScale,
	pop: Tween?,
	words: string?,
	-- False while the words are a notice and not the spell's name.
	ornamented: boolean,
	ornaments: { Ornament },
	halfWidth: number,
	turned: number,
	clock: number,
	leaving: { age: number, duration: number, rise: number }?,
}

local SpellNameTag = {}

function SpellNameTag.new(head: BasePart, element: ShroudConfig.Element, countScale: number): Tag
	local gui = Instance.new("BillboardGui")
	gui.Name = "SpellChargeName"
	gui.Size = UDim2.fromScale(WIDTH_STUDS, TEXT_HEIGHT_STUDS)
	gui.MaxDistance = MAX_DISTANCE_STUDS
	gui.LightInfluence = 0
	gui.Brightness = BRIGHTNESS
	-- Cover hides the words as it hides the caster; reading them through a
	-- wall would give the charge away.
	gui.AlwaysOnTop = false
	gui.StudsOffsetWorldSpace = Vector3.new(0, HEIGHT_STUDS, 0)

	local text = Instance.new("TextLabel")
	text.Name = "Name"
	text.AnchorPoint = Vector2.new(0.5, 0.5)
	text.Position = UDim2.fromScale(0.5, 0.5)
	text.Size = UDim2.fromScale(1, 1)
	text.BackgroundTransparency = 1
	text.Font = HudTheme.FONT.DISPLAY
	text.TextScaled = true
	text.Text = ""
	text.Parent = gui

	local gradient = Instance.new("UIGradient")
	gradient.Color = ColorSequence.new(element.textTop, element.textBottom)
	gradient.Rotation = GRADIENT_ROTATION_DEG
	gradient.Parent = text

	local outline = Instance.new("UIStroke")
	outline.StrokeSizingMode = Enum.StrokeSizingMode.ScaledSize
	outline.Thickness = HudTheme.TEXT_STROKE_RATIO
	outline.LineJoinMode = Enum.LineJoinMode.Round
	outline.Parent = text

	local scale = Instance.new("UIScale")
	scale.Scale = 0
	scale.Parent = text

	gui.Parent = head

	return {
		head = head,
		element = element,
		countScale = countScale,
		gui = gui,
		text = text,
		gradient = gradient,
		outline = outline,
		scale = scale,
		pop = nil,
		words = nil,
		ornamented = false,
		ornaments = {},
		halfWidth = WIDTH_STUDS / 2,
		turned = 0,
		clock = 0,
		leaving = nil,
	}
end

-- Show `words`, popping when they change. A `plainColor` makes them a notice:
-- that one colour and no ornaments.
function SpellNameTag.show(self: Tag, words: string, plainColor: Color3?)
	if self.words == words or self.leaving then
		return
	end
	self.words = words
	self.ornamented = plainColor == nil
	self.text.Text = words
	self.text.TextColor3 = plainColor or Color3.new(1, 1, 1)
	self.outline.Color = if plainColor then PLAIN_STROKE_COLOR else self.element.textStroke
	self.gradient.Enabled = plainColor == nil

	local previous = self.pop
	if previous then
		previous:Cancel()
	end
	self.scale.Scale = 0
	local pop = TweenService:Create(self.scale, POP_TWEEN, { Scale = 1 })
	self.pop = pop
	pop:Play()
end

-- Start going. `step` returns false once it is over.
function SpellNameTag.leave(self: Tag, rises: boolean)
	if self.leaving then
		return
	end
	self.leaving = {
		age = 0,
		duration = if rises then RISE_SEC else FADE_SEC,
		rise = if rises then RISE_STUDS else 0,
	}
end

-- Half the drawn width of the words, in studs.
local function halfTextWidth(text: TextLabel): number
	local box = text.AbsoluteSize.X
	local share = if box > 1 then math.clamp(text.TextBounds.X / box, 0, 1) else 1
	return share * WIDTH_STUDS / 2
end

local function stepOrnaments(
	self: Tag,
	dt: number,
	intensity: number,
	rise: number,
	remaining: number,
	batch: ShroudPart.Batch
)
	local wanted = if self.ornamented
		then math.round(ShroudConfig.ramp(ORNAMENT_COUNT, intensity) * self.countScale)
		else 0
	while #self.ornaments < wanted do
		local piece = ShroudPart.new(self.element.ornament)
		if not piece then
			break
		end
		table.insert(self.ornaments, { piece = piece, grown = 0 })
	end

	local camera = workspace.CurrentCamera
	if not camera or #self.ornaments == 0 then
		return
	end
	local facing = camera.CFrame.Rotation
	local center = self.head.Position + Vector3.new(0, HEIGHT_STUDS + rise, 0)
	local inRange = (camera.CFrame.Position - center).Magnitude <= MAX_DISTANCE_STUDS

	local target = halfTextWidth(self.text)
	self.halfWidth += (target - self.halfWidth) * math.min(dt * WIDTH_FOLLOW_PER_SEC, 1)
	self.turned += dt * math.rad(ShroudConfig.ramp(ORNAMENT_TURN_DEG_PER_SEC, intensity))

	local standing = self.element.ornament.shape == "flame"
	local fullLength = ShroudConfig.ramp(self.element.ornamentLength, intensity)
	local tumble = self.clock * math.rad(self.element.ornamentTumbleDegPerSec)
	for index = #self.ornaments, 1, -1 do
		local ornament = self.ornaments[index]
		local toward = if index <= wanted then 1 else -1
		ornament.grown = math.clamp(ornament.grown + toward * dt / ORNAMENT_GROW_SEC, 0, 1)
		if toward < 0 and ornament.grown == 0 then
			ShroudPart.destroy(ornament.piece)
			table.remove(self.ornaments, index)
			continue
		end
		local phase = FULL_TURN * index / math.max(wanted, #self.ornaments)
		local angle = self.turned + phase
		local near = math.sin(angle)
		local bob = ORNAMENT_BOB_STUDS * math.sin(self.clock * ORNAMENT_BOB_RAD_PER_SEC + phase)
		local length = if inRange then fullLength * ornament.grown * remaining else 0
		-- A standing piece hangs from its foot, so lower it by half to keep
		-- it centred on the ring like the others.
		local drop = if standing then length / 2 else 0
		local offset = Vector3.new(
			math.cos(angle) * (self.halfWidth + ORNAMENT_SIDE_GAP_STUDS),
			-near * ORNAMENT_RISE_STUDS + bob - drop,
			near * ORNAMENT_DEPTH_STUDS
		)
		local cframe = CFrame.new(center) * facing * CFrame.new(offset)
		if not standing then
			cframe *= CFrame.Angles(0, tumble + phase, tumble + phase)
		end
		ShroudPart.pose(ornament.piece, batch, cframe, length, standing, 0, self.clock)
	end
end

-- One frame. Returns false when the tag has gone and destroyed itself.
function SpellNameTag.step(self: Tag, dt: number, intensity: number, batch: ShroudPart.Batch): boolean
	self.clock += dt
	local rise, remaining = 0, 1
	local leaving = self.leaving
	if leaving then
		leaving.age += dt
		local progress = math.min(leaving.age / leaving.duration, 1)
		local eased = 1 - (1 - progress) * (1 - progress)
		rise, remaining = leaving.rise * eased, 1 - eased
		self.text.TextTransparency = eased
		self.outline.Transparency = eased
		self.gui.StudsOffsetWorldSpace = Vector3.new(0, HEIGHT_STUDS + rise, 0)
		if progress >= 1 then
			SpellNameTag.destroy(self)
			return false
		end
	end
	stepOrnaments(self, dt, intensity, rise, remaining, batch)
	return true
end

function SpellNameTag.destroy(self: Tag)
	local pop = self.pop
	if pop then
		pop:Cancel()
		self.pop = nil
	end
	for _, ornament in self.ornaments do
		ShroudPart.destroy(ornament.piece)
	end
	table.clear(self.ornaments)
	self.gui:Destroy()
end

return SpellNameTag
