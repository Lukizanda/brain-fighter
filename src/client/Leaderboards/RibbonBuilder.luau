--!strict

----------------------------------------------------------------------
-- RibbonBuilder — draws the ribbon that fills a nameplate's badge slot
----------------------------------------------------------------------
-- Pure view code: a numbered disc over two tails. Built once for each plate
-- and only recoloured after that.
----------------------------------------------------------------------

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local HudKit = require(ReplicatedStorage.Shared.Hud.HudKit)

local Config = require(script.Parent.RibbonConfig)

local HALF = 0.5
local ROUND = UDim.new(HALF, 0)
local Z_TAIL, Z_RIM, Z_FACE, Z_NUMBER = 1, 2, 3, 4

export type Ribbon = {
	frame: Frame,
	-- Nil takes the ribbon off.
	setRank: (self: Ribbon, rank: number?) -> (),
}

local RibbonBuilder = {}

local function newPiece(parent: Instance, name: string, zIndex: number): Frame
	local piece = Instance.new("Frame")
	piece.Name = name
	piece.AnchorPoint = Vector2.new(HALF, HALF)
	piece.Position = UDim2.fromScale(HALF, HALF)
	piece.BorderSizePixel = 0
	piece.ZIndex = zIndex
	piece.Parent = parent
	return piece
end

local function addInk(piece: Frame)
	local ink = Instance.new("UIStroke")
	ink.Color = Config.INK
	ink.StrokeSizingMode = Enum.StrokeSizingMode.ScaledSize
	ink.Thickness = Config.INK_RATIO
	ink.Parent = piece
end

local function addRound(piece: Frame)
	local corner = Instance.new("UICorner")
	corner.CornerRadius = ROUND
	corner.Parent = piece
end

function RibbonBuilder.build(parent: GuiObject): Ribbon
	local frame = Instance.new("Frame")
	frame.Name = "Ribbon"
	frame.Size = UDim2.fromScale(1, 1)
	frame.BackgroundTransparency = 1
	frame.Visible = false

	local tails: { Frame } = {}
	for _, side in { -1, 1 } do
		local tail = newPiece(frame, "Tail", Z_TAIL)
		tail.Position = UDim2.fromScale(HALF + side * Config.TAIL_X, Config.TAIL_Y)
		tail.Size = UDim2.fromScale(Config.TAIL_SIZE.X, Config.TAIL_SIZE.Y)
		tail.Rotation = -side * Config.TAIL_TILT
		addInk(tail)
		table.insert(tails, tail)
	end

	local rim = newPiece(frame, "Rim", Z_RIM)
	rim.AnchorPoint = Vector2.new(HALF, 0)
	rim.Position = UDim2.fromScale(HALF, 0)
	rim.Size = UDim2.fromScale(1, 1)
	rim.SizeConstraint = Enum.SizeConstraint.RelativeXX
	addRound(rim)
	addInk(rim)

	local face = newPiece(rim, "Face", Z_FACE)
	face.Size = UDim2.fromScale(Config.RIM_SHARE, Config.RIM_SHARE)
	addRound(face)

	local number = HudKit.label({
		name = "Number",
		font = Config.FONT,
		color = Config.NUMBER_COLOR,
		stroke = 0,
		-- A digit is never translated.
		autoLocalize = false,
	})
	number.AnchorPoint = Vector2.new(HALF, HALF)
	number.Position = UDim2.fromScale(HALF, HALF)
	number.Size = UDim2.fromScale(1, Config.NUMBER_SHARE)
	number.TextScaled = true
	number.ZIndex = Z_NUMBER
	number.Parent = face

	frame.Parent = parent

	local ribbon = { frame = frame } :: Ribbon

	function ribbon:setRank(rank: number?)
		frame.Visible = rank ~= nil
		if not rank then
			return
		end
		local colors = Config.MEDALS[rank] or Config.NAVY
		number.Text = tostring(rank)
		face.BackgroundColor3 = colors.face
		rim.BackgroundColor3 = colors.edge
		for _, tail in tails do
			tail.BackgroundColor3 = colors.edge
		end
	end

	return ribbon
end

return RibbonBuilder
