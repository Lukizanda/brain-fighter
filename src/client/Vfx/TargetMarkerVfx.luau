--!strict

----------------------------------------------------------------------
-- TargetMarkerVfx
----------------------------------------------------------------------
-- The mark on whatever this player's attack spells will go to: four corners
-- round it and an arrow over it, white with a dark edge. On a plant the
-- corners go round the bulb and the arrow over its flower. Only this client sees it, and there is one at a time.
--
-- For the client code behind tap to target:
--   show(part, "plant")   on the plant's marker part (at the floor)
--   show(part, "player")  on a rival's root part
--   hide()
-- `show` moves the mark and pops it; showing the same part again does
-- nothing. It hides itself if its part is removed. It never takes a tap.
--
-- It is hidden by walls, like its target, so it never gives away a rival
-- behind cover.
----------------------------------------------------------------------

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")

local C = require(ReplicatedStorage.Shared.Vfx.PootuniaConstants)
local VfxConfig = require(ReplicatedStorage.Shared.Vfx.VfxConfig)
local spawnEffect = require(ReplicatedStorage.Shared.Vfx.spawnEffect)

local M = C.Marker
local FOLDER_NAME = "TargetMarkerVfx"
local CENTRE = 0.5
local FULL_ROUND = UDim.new(0.5, 0)
local BAR_ROUND = UDim.new(0.3, 0)
local CHEVRON_DEG = 45

export type TargetKind = "plant" | "player"

local TargetMarkerVfx = {}

local folder: Folder? = nil
local marked: BasePart? = nil
local watching: RBXScriptConnection? = nil

-- A bar with a dark edge: two frames, every edge under every bar.
local function bar(
	parent: Instance,
	centre: Vector2,
	size: Vector2,
	edge: number,
	rotation: number,
	round: UDim
)
	for layer, grow in { edge * 2, 0 } do
		local frame = Instance.new("Frame")
		frame.AnchorPoint = Vector2.one * CENTRE
		frame.Position = UDim2.fromScale(centre.X, centre.Y)
		frame.Size = UDim2.fromScale(size.X + grow, size.Y + grow)
		frame.Rotation = rotation
		frame.BackgroundColor3 = if layer == 1 then M.EDGE_COLOR else M.COLOR
		frame.BorderSizePixel = 0
		frame.ZIndex = layer
		local corner = Instance.new("UICorner")
		corner.CornerRadius = round
		corner.Parent = frame
		frame.Parent = parent
	end
end

local function drawCorners(canvas: Frame)
	local length, thickness = M.CORNER_LENGTH, M.CORNER_THICKNESS
	local inset = M.EDGE + thickness / 2
	local along = M.EDGE + length / 2
	for _, x in { 0, 1 } do
		for _, y in { 0, 1 } do
			local function mirror(point: Vector2): Vector2
				return Vector2.new(math.abs(x - point.X), math.abs(y - point.Y))
			end
			bar(canvas, mirror(Vector2.new(along, inset)), Vector2.new(length, thickness), M.EDGE, 0, BAR_ROUND)
			bar(canvas, mirror(Vector2.new(inset, along)), Vector2.new(thickness, length), M.EDGE, 0, BAR_ROUND)
		end
	end
end

-- `centre`: how far down the canvas, as a share of it; negative is above.
local function drawChevron(canvas: Frame, centre: number)
	local holder = Instance.new("Frame")
	holder.AnchorPoint = Vector2.one * CENTRE
	holder.Position = UDim2.fromScale(CENTRE, centre)
	holder.Size = UDim2.fromScale(M.CHEVRON_SIDE, M.CHEVRON_SIDE)
	holder.BackgroundTransparency = 1
	holder.Parent = canvas

	local length = M.CHEVRON_BAR_LENGTH
	-- Half a bar's run along each axis at 45 degrees.
	local reach = length / 2 * math.sin(math.rad(CHEVRON_DEG))
	local size = Vector2.new(length + M.CHEVRON_BAR_THICKNESS / 2, M.CHEVRON_BAR_THICKNESS)
	bar(holder, Vector2.new(CENTRE - reach, CENTRE), size, M.CHEVRON_EDGE, CHEVRON_DEG, FULL_ROUND)
	bar(holder, Vector2.new(CENTRE + reach, CENTRE), size, M.CHEVRON_EDGE, -CHEVRON_DEG, FULL_ROUND)
	TweenService:Create(
		holder,
		TweenInfo.new(M.BOB_SEC, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut, -1, true),
		{ Position = UDim2.fromScale(CENTRE, centre - M.BOB) }
	):Play()
end

-- A square canvas facing the camera, `side` studs across, standing `foot`
-- studs over the part. It pops as it appears.
local function board(holder: Instance, part: BasePart, side: number, foot: number): Frame
	-- Room round the canvas for the pop and the arrow: nothing is drawn outside
	-- a board.
	local room = M.POP_FROM_SCALE * (1 + 2 * (M.CHEVRON_GAP + M.CHEVRON_SIDE + M.BOB))
	local gui = Instance.new("BillboardGui")
	gui.Adornee = part
	gui.Active = false
	gui.LightInfluence = 0
	gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
	gui.Size = UDim2.new(side * room, M.EXTRA_PX * room, side * room, M.EXTRA_PX * room)
	-- The canvas stands on `foot`, so the extra pixels grow it upward.
	gui.StudsOffsetWorldSpace = Vector3.yAxis * foot
	gui.SizeOffset = Vector2.new(0, CENTRE / room)
	gui.StudsOffset = Vector3.zAxis * M.FORWARD_STUDS
	gui.Parent = holder

	local canvas = Instance.new("Frame")
	canvas.AnchorPoint = Vector2.one * CENTRE
	canvas.Position = UDim2.fromScale(CENTRE, CENTRE)
	canvas.Size = UDim2.fromScale(1 / room, 1 / room)
	canvas.BackgroundTransparency = 1
	canvas.Parent = gui
	local scale = Instance.new("UIScale")
	scale.Scale = M.POP_FROM_SCALE
	scale.Parent = canvas
	TweenService:Create(
		scale,
		TweenInfo.new(M.POP_SEC, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
		{ Scale = 1 }
	):Play()
	return canvas
end

function TargetMarkerVfx.hide()
	if watching then
		watching:Disconnect()
		watching = nil
	end
	if folder then
		folder:Destroy()
		folder = nil
	end
	marked = nil
end

function TargetMarkerVfx.show(part: BasePart, kind: TargetKind)
	if part == marked then
		return
	end
	TargetMarkerVfx.hide()
	if not part:IsDescendantOf(workspace) then
		return
	end
	marked = part

	local shape = M.Shape[kind]
	local holder = Instance.new("Folder")
	holder.Name = FOLDER_NAME

	local frame = board(holder, part, shape.size, shape.foot)
	drawCorners(frame)
	if shape.arrowFoot then
		drawChevron(board(holder, part, shape.size, shape.arrowFoot), 1 - M.CHEVRON_SIDE / 2)
	else
		drawChevron(frame, -(M.CHEVRON_GAP + M.CHEVRON_SIDE / 2))
	end
	holder.Parent = workspace
	folder = holder

	watching = part.AncestryChanged:Connect(function()
		if not part:IsDescendantOf(workspace) then
			TargetMarkerVfx.hide()
		end
	end)

	local effect = VfxConfig.EFFECTS[C.Vfx.TARGET_PICKED]
	if effect then
		spawnEffect(effect, part)
	end
end

return TargetMarkerVfx
