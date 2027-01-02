--!strict

----------------------------------------------------------------------
-- SpellNameTag — the words over a charging head, in the school's colours.
----------------------------------------------------------------------
-- A BillboardGui on the head. Nothing circles the words: small pieces of the
-- element did at first, and the user asked for them gone.
--
-- CLIENT ONLY. Whoever makes a tag steps it until it says it is finished.
----------------------------------------------------------------------

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")

local HudTheme = require(ReplicatedStorage.Shared.Hud.HudTheme)
local ShroudConfig = require(ReplicatedStorage.Shared.Vfx.ChargeShroud.ShroudConfig)

-- Above the head's middle. Clears a rival's nameplate (NameplateConfig puts
-- its top near 3.3).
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

export type Tag = {
	head: BasePart,
	element: ShroudConfig.Element,
	gui: BillboardGui,
	text: TextLabel,
	gradient: UIGradient,
	outline: UIStroke,
	scale: UIScale,
	pop: Tween?,
	words: string?,
	leaving: { age: number, duration: number, rise: number }?,
}

local SpellNameTag = {}

function SpellNameTag.new(head: BasePart, element: ShroudConfig.Element): Tag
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
		gui = gui,
		text = text,
		gradient = gradient,
		outline = outline,
		scale = scale,
		pop = nil,
		words = nil,
		leaving = nil,
	}
end

-- Show `words`, popping when they change. A `plainColor` makes them a notice
-- in that one colour.
function SpellNameTag.show(self: Tag, words: string, plainColor: Color3?)
	if self.words == words or self.leaving then
		return
	end
	self.words = words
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

-- One frame. Returns false when the tag has gone and destroyed itself.
function SpellNameTag.step(self: Tag, dt: number): boolean
	local leaving = self.leaving
	if leaving then
		leaving.age += dt
		local progress = math.min(leaving.age / leaving.duration, 1)
		local eased = 1 - (1 - progress) * (1 - progress)
		self.text.TextTransparency = eased
		self.outline.Transparency = eased
		self.gui.StudsOffsetWorldSpace = Vector3.new(0, HEIGHT_STUDS + leaving.rise * eased, 0)
		if progress >= 1 then
			SpellNameTag.destroy(self)
			return false
		end
	end
	return true
end

function SpellNameTag.destroy(self: Tag)
	local pop = self.pop
	if pop then
		pop:Cancel()
		self.pop = nil
	end
	self.gui:Destroy()
end

return SpellNameTag
