--!strict

----------------------------------------------------------------------
-- ChargeWarningBuilder
----------------------------------------------------------------------
-- View only: the edge glow of the incoming-Inferno warning, its card and
-- its sound.
-- ChargeWarningController says where on the edge it is and how strong.
----------------------------------------------------------------------

local ChargeWarningConfig = require(script.Parent.ChargeWarningConfig)
local HudConstants = require(script.Parent.HudConstants)
local HudKit = require(script.Parent.HudKit)

export type ChargeWarning = {
	screenGui: ScreenGui,
	-- `position` is the point of the screen's edge, in scale; `rotation` turns
	-- the glow from the top edge, clockwise, in degrees.
	place: (self: ChargeWarning, position: Vector2, rotation: number) -> (),
	-- 0 is gone, 1 full. The sound starts when the glow appears and stops when
	-- it has gone.
	setStrength: (self: ChargeWarning, strength: number) -> (),
	destroy: (self: ChargeWarning) -> (),
}

local ChargeWarningBuilder = {}

function ChargeWarningBuilder.build(): ChargeWarning
	local screenGui = Instance.new("ScreenGui")
	-- The kit's edge/face/content ZIndexes compare within a parent.
	screenGui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
	screenGui.Name = ChargeWarningConfig.GUI_NAME
	screenGui.ResetOnSpawn = false
	screenGui.IgnoreGuiInset = true

	local outer, inner = ChargeWarningConfig.OUTER_BAND, ChargeWarningConfig.INNER_BAND
	local glow = Instance.new("Frame")
	glow.Name = ChargeWarningConfig.GLOW_NAME
	glow.AnchorPoint = Vector2.new(0.5, 0.5)
	glow.SizeConstraint = Enum.SizeConstraint.RelativeYY
	glow.Size = UDim2.fromScale(outer.X, outer.Y)
	glow.BackgroundTransparency = 1
	glow.Active = false
	glow.Visible = false
	glow.Parent = screenGui

	local bands: { Frame } = {}
	for index = 1, ChargeWarningConfig.BAND_COUNT do
		local size = outer:Lerp(inner, (index - 1) / (ChargeWarningConfig.BAND_COUNT - 1))
		local frame = Instance.new("Frame")
		frame.Name = "Band"
		frame.AnchorPoint = Vector2.new(0.5, 0.5)
		frame.Position = UDim2.fromScale(0.5, 0.5)
		frame.Size = UDim2.fromScale(size.X / outer.X, size.Y / outer.Y)
		frame.BackgroundColor3 = ChargeWarningConfig.COLOR
		frame.BackgroundTransparency = 1
		frame.BorderSizePixel = 0
		frame.Active = false

		local corner = Instance.new("UICorner")
		corner.CornerRadius = UDim.new(0.5, 0)
		corner.Parent = frame

		frame.Parent = glow
		table.insert(bands, frame)
	end

	local card = HudKit.panel({
		name = ChargeWarningConfig.CARD_NAME,
		size = ChargeWarningConfig.CARD_SIZE,
		variant = "card",
		radius = ChargeWarningConfig.CARD_RADIUS,
	})
	local mark = HudKit.label({
		text = ChargeWarningConfig.CARD_MARK,
		size = ChargeWarningConfig.CARD_MARK_SIZE,
		color = ChargeWarningConfig.CARD_MARK_COLOR,
		autoLocalize = false,
	})
	mark.Parent = card.face
	card.gui.Visible = false
	card.gui.Parent = screenGui

	-- This gui is not one the HUD layout scales (the glow is sized in screen
	-- shares), so the card carries its own scale, stepped like the HUD's.
	local cardScale = Instance.new("UIScale")
	cardScale.Parent = card.gui
	local shownStrength = 0
	local function refreshCardScale()
		local hudScale = math.max(screenGui.AbsoluteSize.Y / HudConstants.REFERENCE_HEIGHT, HudConstants.MIN_SCALE)
		cardScale.Scale = hudScale * shownStrength
		-- Anchored at the same share as its position, so it hangs inward from
		-- whichever edge it is on; the margin pushes it in the same way.
		local anchor = card.gui.AnchorPoint
		local margin = ChargeWarningConfig.CARD_MARGIN * hudScale
		card.gui.Position = UDim2.new(anchor.X, (1 - anchor.X * 2) * margin, anchor.Y, (1 - anchor.Y * 2) * margin)
	end
	local sizeConnection = screenGui:GetPropertyChangedSignal("AbsoluteSize"):Connect(refreshCardScale)

	local sound = Instance.new("Sound")
	sound.SoundId = ChargeWarningConfig.SOUND_ID
	sound.Parent = screenGui

	local handle: ChargeWarning = {
		screenGui = screenGui,
		place = function(_self: ChargeWarning, position: Vector2, rotation: number)
			glow.Position = UDim2.fromScale(position.X, position.Y)
			-- A turned parent turns its bands.
			glow.Rotation = rotation
			card.gui.AnchorPoint = position
			refreshCardScale()
		end,
		setStrength = function(_self: ChargeWarning, strength: number)
			local shows = strength > 0
			if shows and not glow.Visible then
				sound:Play()
			elseif not shows and glow.Visible then
				sound:Stop()
			end
			glow.Visible = shows
			card.gui.Visible = shows
			shownStrength = strength
			refreshCardScale()
			sound.Volume = ChargeWarningConfig.SOUND_VOLUME * strength
			for _, band in bands do
				band.BackgroundTransparency = 1 - ChargeWarningConfig.BAND_OPACITY * strength
			end
		end,
		destroy = function(self: ChargeWarning)
			sizeConnection:Disconnect()
			card:destroy()
			self.screenGui:Destroy()
		end,
	}

	return handle
end

return ChargeWarningBuilder
