--!strict

----------------------------------------------------------------------
-- BossDialogueBuilder
----------------------------------------------------------------------
-- View only: one speech bubble with a tail. BossDialogueGui says what is in
-- it, where it goes and when.
--
-- Nothing here is Active, so a tap on the bubble reaches the letter behind it.
----------------------------------------------------------------------

local TextService = game:GetService("TextService")

local C = require(script.Parent.BossDialogueConfig)

-- The edge of the bubble its tail is on.
export type TailSide = "Bottom" | "Top" | "Left" | "Right"

export type Handle = {
	screenGui: ScreenGui,
	-- Lays the bubble out for the whole of `text`, with none of it on show.
	-- Returns its size in the HUD's own pixels, at a scale of 1.
	setText: (self: Handle, text: string) -> Vector2,
	-- How many of its characters are on show.
	setTyped: (self: Handle, chars: number) -> (),
	setShown: (self: Handle, shown: boolean) -> (),
	-- `centre` in the HUD's own pixels; `tailAlong` is how far along its edge
	-- the tail is, in the bubble's pixels.
	place: (self: Handle, centre: Vector2, scale: number, side: TailSide, tailAlong: number) -> (),
	destroy: (self: Handle) -> (),
}

local CENTRE = Vector2.new(0.5, 0.5)
-- A square stood on its corner.
local TAIL_ROTATION = 45
local ZINDEX = { tailEdge = 1, bubble = 2, tail = 3, text = 4 }

local BossDialogueBuilder = {}

local function newTail(name: string, side: number, color: Color3, zIndex: number, parent: GuiObject): Frame
	local tail = Instance.new("Frame")
	tail.Name = name
	tail.AnchorPoint = CENTRE
	tail.Size = UDim2.fromOffset(side, side)
	tail.Rotation = TAIL_ROTATION
	tail.BackgroundColor3 = color
	tail.BorderSizePixel = 0
	tail.ZIndex = zIndex
	tail.Parent = parent
	return tail
end

function BossDialogueBuilder.build(): Handle
	local screenGui = Instance.new("ScreenGui")
	screenGui.Name = C.GUI_NAME
	screenGui.ResetOnSpawn = false
	screenGui.IgnoreGuiInset = true
	screenGui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling

	-- Holds the bubble and both halves of its tail, which the bubble's own
	-- outline has to run between.
	local holder = Instance.new("Frame")
	holder.Name = C.BUBBLE_NAME
	holder.AnchorPoint = CENTRE
	holder.BackgroundTransparency = 1
	holder.Visible = false
	holder.Parent = screenGui
	local holderScale = Instance.new("UIScale")
	holderScale.Parent = holder

	local bubble = Instance.new("Frame")
	bubble.Name = "Body"
	bubble.Size = UDim2.fromScale(1, 1)
	bubble.BackgroundColor3 = C.BUBBLE_COLOR
	bubble.BorderSizePixel = 0
	bubble.ZIndex = ZINDEX.bubble
	bubble.Parent = holder
	local corner = Instance.new("UICorner")
	corner.CornerRadius = C.CORNER
	corner.Parent = bubble
	local stroke = Instance.new("UIStroke")
	stroke.Color = C.STROKE_COLOR
	stroke.Thickness = C.STROKE
	stroke.Parent = bubble

	local tailEdge = newTail("TailEdge", C.TAIL_SIDE + C.STROKE * 2, C.STROKE_COLOR, ZINDEX.tailEdge, holder)
	local tail = newTail("Tail", C.TAIL_SIDE, C.BUBBLE_COLOR, ZINDEX.tail, holder)

	local label = Instance.new("TextLabel")
	label.Name = C.TEXT_NAME
	label.AnchorPoint = CENTRE
	label.Position = UDim2.fromScale(CENTRE.X, CENTRE.Y)
	label.Size = UDim2.new(1, -C.PADDING.X, 1, 0)
	label.BackgroundTransparency = 1
	label.Font = C.FONT
	label.TextSize = C.TEXT_SIZE
	label.TextColor3 = C.TEXT_COLOR
	label.TextWrapped = true
	label.Text = ""
	label.ZIndex = ZINDEX.text
	label.Parent = holder

	local size = Vector2.zero
	local handle = {} :: Handle
	handle.screenGui = screenGui

	function handle:setText(text: string): Vector2
		local bounds = TextService:GetTextSize(text, C.TEXT_SIZE, C.FONT, Vector2.new(C.TEXT_MAX_WIDTH, math.huge))
		size = Vector2.new(math.ceil(bounds.X * C.TEXT_SLACK), bounds.Y) + C.PADDING * 2
		holder.Size = UDim2.fromOffset(size.X, size.Y)
		label.MaxVisibleGraphemes = 0
		label.Text = text
		return size
	end

	function handle:setTyped(chars: number)
		label.MaxVisibleGraphemes = chars
	end

	function handle:setShown(shown: boolean)
		holder.Visible = shown
	end

	function handle:place(centre: Vector2, scale: number, side: TailSide, tailAlong: number)
		holder.Position = UDim2.fromOffset(centre.X, centre.Y)
		holderScale.Scale = scale
		-- From the tail's point back to the middle of its square.
		local inset = C.TAIL_REACH - C.TAIL_SIDE / math.sqrt(2)
		local at = if side == "Bottom"
			then UDim2.fromOffset(tailAlong, size.Y + inset)
			elseif side == "Top" then UDim2.fromOffset(tailAlong, -inset)
			elseif side == "Left" then UDim2.fromOffset(-inset, tailAlong)
			else UDim2.fromOffset(size.X + inset, tailAlong)
		tail.Position = at
		tailEdge.Position = at
	end

	function handle:destroy()
		screenGui:Destroy()
	end

	return handle
end

return BossDialogueBuilder
