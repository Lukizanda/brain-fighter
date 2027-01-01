--!strict

----------------------------------------------------------------------
-- ChargeWarningBuilder
----------------------------------------------------------------------
-- View only: the edge glow of the incoming-Inferno warning and its sound.
-- ChargeWarningController says where on the edge it is and how strong.
----------------------------------------------------------------------

local ChargeWarningConfig = require(script.Parent.ChargeWarningConfig)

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

	local sound = Instance.new("Sound")
	sound.SoundId = ChargeWarningConfig.SOUND_ID
	sound.Parent = screenGui

	local handle: ChargeWarning = {
		screenGui = screenGui,
		place = function(_self: ChargeWarning, position: Vector2, rotation: number)
			glow.Position = UDim2.fromScale(position.X, position.Y)
			-- A turned parent turns its bands.
			glow.Rotation = rotation
		end,
		setStrength = function(_self: ChargeWarning, strength: number)
			local shows = strength > 0
			if shows and not glow.Visible then
				sound:Play()
			elseif not shows and glow.Visible then
				sound:Stop()
			end
			glow.Visible = shows
			sound.Volume = ChargeWarningConfig.SOUND_VOLUME * strength
			for _, band in bands do
				band.BackgroundTransparency = 1 - ChargeWarningConfig.BAND_OPACITY * strength
			end
		end,
		destroy = function(self: ChargeWarning)
			self.screenGui:Destroy()
		end,
	}

	return handle
end

return ChargeWarningBuilder
