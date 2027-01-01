--!strict

----------------------------------------------------------------------
-- LeaveButtonBuilder
----------------------------------------------------------------------
-- View-only builder for the arena's Leave button: a door with an arrow out
-- of it. `LeaveGui` wires it.
----------------------------------------------------------------------

local HudKit = require(script.Parent.HudKit)
local LeaveButtonConfig = require(script.Parent.LeaveButtonConfig)

export type LeaveButton = {
	gui: Frame,
	activated: RBXScriptSignal,
	destroy: (self: LeaveButton) -> (),
}

local LeaveButtonBuilder = {}

local Z_DOOR = 1
local Z_HOLE = 2
-- Every arrow piece has its ink under every arrow piece's fill, so the
-- joints do not show.
local Z_ARROW_INK = 3
local Z_ARROW = 4

local function drawIcon(parent: Instance)
	local C = LeaveButtonConfig
	local icon = Instance.new("Frame")
	icon.Name = "DoorIcon"
	icon.Size = UDim2.fromScale(1, 1)
	icon.BackgroundTransparency = 1
	icon.ZIndex = Z_ARROW
	icon.Parent = parent

	local rim = Vector2.one * C.ICON_RIM * 2
	local hole = C.DOOR_SIZE - Vector2.one * C.DOOR_FRAME * 2
	for _, door in {
		HudKit.iconPiece("DoorInk", C.DOOR_SIZE + rim, C.DOOR_OFFSET, C.ICON_HOLE_COLOR, Z_DOOR, icon),
		HudKit.iconPiece("Door", C.DOOR_SIZE, C.DOOR_OFFSET, C.ICON_COLOR, Z_DOOR, icon),
	} do
		local corner = Instance.new("UICorner")
		corner.CornerRadius = UDim.new(0, C.DOOR_RADIUS)
		corner.Parent = door
	end
	HudKit.iconPiece("Opening", hole, C.DOOR_OFFSET, C.ICON_HOLE_COLOR, Z_HOLE, icon)

	local function arrowPiece(name: string, size: Vector2, offset: Vector2, angle: number)
		HudKit.iconPiece(name .. "Ink", size + rim, offset, C.ICON_HOLE_COLOR, Z_ARROW_INK, icon).Rotation = angle
		HudKit.iconPiece(name, size, offset, C.ICON_COLOR, Z_ARROW, icon).Rotation = angle
	end
	local bar = C.ARROW_BAR_OFFSET
	arrowPiece("Shaft", C.ARROW_SHAFT_SIZE, C.ARROW_SHAFT_OFFSET, 0)
	arrowPiece("HeadTop", C.ARROW_BAR_SIZE, Vector2.new(bar.X, -bar.Y), C.ARROW_BAR_ANGLE)
	arrowPiece("HeadBottom", C.ARROW_BAR_SIZE, bar, -C.ARROW_BAR_ANGLE)
end

function LeaveButtonBuilder.build(): LeaveButton
	local button = HudKit.button({
		name = "LeaveButton",
		size = LeaveButtonConfig.SIZE,
		variant = LeaveButtonConfig.VARIANT,
	})
	drawIcon(button.panel.face)
	button.gui.LayoutOrder = LeaveButtonConfig.LAYOUT_ORDER

	local handle = {} :: LeaveButton
	handle.gui = button.gui
	handle.activated = button.activated

	function handle:destroy()
		button:destroy()
	end

	return handle
end

return LeaveButtonBuilder
