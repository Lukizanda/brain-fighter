--!strict
----------------------------------------------------------------------
-- BufferDisplayBuilder
----------------------------------------------------------------------
-- Horizontal row of letter tiles showing the current WordBuffer state.
-- A filled tile looks like its letter block; an empty one is a HudKit
-- slot.
--
-- Interaction (when onReorder is provided):
--   Tap-to-swap  — tap a tile to select (white ring); tap another to
--                  swap positions; tap same tile or empty slot cancels.
--   Drag-to-swap — drag a tile; semi-transparent ghost follows the
--                  cursor; dropping over a target tile swaps the two.
--   Both modes work on mouse and touch; drop triggers a snap-flash.
--
-- Returned handle:
--   .gui             Frame to register with HudLayoutManager
--   :setTiles(t)     update display from a WordBuffer:tiles() snapshot
--   :destroy()       clean up
----------------------------------------------------------------------

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Colors = require(ReplicatedStorage.Shared.Core.Colors)
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")

local BufferDragRules = require(ReplicatedStorage.Shared.Hud.BufferDragRules)
local Defaults = require(ReplicatedStorage.Shared.Hud.BufferDisplayConfig)
local HudKit = require(ReplicatedStorage.Shared.Hud.HudKit)
local HudLayoutManager = require(ReplicatedStorage.Shared.Hud.HudLayoutManager)
local Logger = require(ReplicatedStorage.Shared.Core.Logger)
local Wildcard = require(ReplicatedStorage.Shared.Wildcard)

local log = Logger.new("BufferDisplay")

-- ── Interaction constants (sourced from BufferDisplayConfig) ──────
local DRAG_THRESHOLD_PX = Defaults.DRAG_THRESHOLD_PX
local GHOST_TRANSPARENCY = Defaults.GHOST_TRANSPARENCY
local GHOST_ZINDEX = Defaults.GHOST_ZINDEX
local SELECTION_STROKE_NAME = Defaults.SELECTION_STROKE_NAME
local SELECTION_STROKE_COLOR = Defaults.SELECTION_STROKE_COLOR
local SELECTION_STROKE_THICKNESS = Defaults.SELECTION_STROKE_THICKNESS
local SNAP_FLASH_DURATION = Defaults.SNAP_FLASH_DURATION
local PULSE_STROKE_NAME      = Defaults.PULSE_STROKE_NAME
local VALID_WORD_STROKE_NAME = Defaults.VALID_WORD_STROKE_NAME

export type Tile = { letter: string, color: string }

export type BuildOptions = {
	onReorder: ((fromIdx: number, toIdx: number) -> ())?,
	onRemove: ((idx: number) -> ())?,
}

export type Handle = {
	gui: Frame,
	setTiles: (self: Handle, tiles: { Tile }) -> (),
	popTile: (self: Handle, idx: number) -> (),
	setMindFullPulse: (self: Handle, active: boolean) -> (),
	setValidWordGlow: (self: Handle, active: boolean) -> (),
	setSparkle: (self: Handle, active: boolean) -> (),
	playMemorizeOk: (self: Handle) -> (),
	playMemorizeFail: (self: Handle) -> (),
	destroy: (self: Handle) -> (),
}

local BufferDisplayBuilder = {}

local LAYER_EDGE = 1
local LAYER_FACE = 2
local LAYER_RING = 3

-- One tile's instances. `cell` holds the footprint, takes input and carries
-- the rings; the others draw the slot or the letter block inside it.
type TileView = {
	cell: Frame,
	edge: Frame,
	edgeStroke: UIStroke,
	face: Frame,
	rim: UIStroke,
	colorFrame: Frame,
	colorStroke: UIStroke,
	label: TextLabel,
	labelStroke: UIStroke,
}

local function addCorner(target: GuiObject, radius: number)
	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0, radius)
	corner.Parent = target
end

local function addStroke(target: GuiObject, color: Color3, thickness: number): UIStroke
	local stroke = Instance.new("UIStroke")
	stroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	stroke.Color = color
	stroke.Thickness = thickness
	stroke.Parent = target
	return stroke
end

local function makeTile(): TileView
	local size = UDim2.fromOffset(Defaults.TILE_WIDTH, Defaults.TILE_HEIGHT)

	local cell = Instance.new("Frame")
	cell.Size = size
	cell.BackgroundTransparency = 1
	cell.BorderSizePixel = 0

	local edge = Instance.new("Frame")
	edge.Name = "Edge"
	edge.Position = UDim2.fromOffset(0, Defaults.EDGE_HEIGHT)
	edge.Size = UDim2.fromScale(1, 1)
	edge.BackgroundColor3 = Defaults.RIM_COLOR
	edge.BorderSizePixel = 0
	edge.ZIndex = LAYER_EDGE
	edge.Visible = false
	addCorner(edge, Defaults.CORNER_RADIUS)
	local edgeStroke = addStroke(edge, Defaults.RIM_COLOR, Defaults.RIM_THICKNESS)
	edge.Parent = cell

	local face = HudKit.slot({ name = "Face", size = UDim2.fromScale(1, 1), radius = Defaults.CORNER_RADIUS })
	face.ZIndex = LAYER_FACE
	local rim = face:FindFirstChildOfClass("UIStroke") :: UIStroke
	rim.Thickness = Defaults.RIM_THICKNESS
	face.Parent = cell

	-- The coloured frame is the stroke of an inset Frame, drawn outward to
	-- the face's edge.
	local inset = Defaults.FRAME_THICKNESS * 2
	local colorFrame = Instance.new("Frame")
	colorFrame.Name = "ColorFrame"
	colorFrame.AnchorPoint = Vector2.new(0.5, 0.5)
	colorFrame.Position = UDim2.fromScale(0.5, 0.5)
	colorFrame.Size = UDim2.new(1, -inset, 1, -inset)
	colorFrame.BackgroundTransparency = 1
	colorFrame.BorderSizePixel = 0
	colorFrame.Visible = false
	addCorner(colorFrame, Defaults.CORNER_RADIUS - Defaults.FRAME_THICKNESS)
	local colorStroke = addStroke(colorFrame, Defaults.FACE_COLOR, Defaults.FRAME_THICKNESS)
	colorFrame.Parent = face

	local label = HudKit.label({
		name = "Letter",
		font = Defaults.TEXT_FONT,
		size = Defaults.TEXT_SIZE,
		color = Defaults.TEXT_COLOR,
		autoLocalize = false,
	})
	local labelStroke = label:FindFirstChildOfClass("UIStroke") :: UIStroke
	label.Parent = face

	return {
		cell = cell,
		edge = edge,
		edgeStroke = edgeStroke,
		face = face,
		rim = rim,
		colorFrame = colorFrame,
		colorStroke = colorStroke,
		label = label,
		labelStroke = labelStroke,
	}
end

-- Draw `view` as a letter block in `color`, or as an empty slot when nil.
local function paintTile(view: TileView, letter: string, color: Color3?)
	local filled = color ~= nil
	view.face.BackgroundColor3 = if filled then Defaults.FACE_COLOR else Defaults.EMPTY_COLOR
	view.face.BackgroundTransparency = if filled then 0 else Defaults.EMPTY_TRANSPARENCY
	view.rim.Color = if filled then Defaults.RIM_COLOR else Defaults.EMPTY_RIM_COLOR
	view.rim.Transparency = if filled then 0 else Defaults.EMPTY_RIM_TRANSPARENCY
	view.edge.Visible = filled
	view.colorFrame.Visible = filled
	if color then
		view.colorStroke.Color = color
	end
	view.label.Text = letter
end

-- A ring is its own Frame around the cell, because one UIStroke renders per
-- object. Returns the ring's stroke, creating the ring if it is missing.
local function ensureRing(cell: Frame, name: string, color: Color3, thickness: number): UIStroke
	local existing = cell:FindFirstChild(name)
	if existing then
		return existing:FindFirstChildOfClass("UIStroke") :: UIStroke
	end
	local outset = Defaults.RIM_THICKNESS
	local ring = Instance.new("Frame")
	ring.Name = name
	ring.Position = UDim2.fromOffset(-outset, -outset)
	ring.Size = UDim2.new(1, outset * 2, 1, outset * 2)
	ring.BackgroundTransparency = 1
	ring.BorderSizePixel = 0
	ring.ZIndex = LAYER_RING
	addCorner(ring, Defaults.CORNER_RADIUS + outset)
	local stroke = addStroke(ring, color, thickness)
	ring.Parent = cell
	return stroke
end

local function removeRing(cell: Frame, name: string)
	local ring = cell:FindFirstChild(name)
	if ring then
		ring:Destroy()
	end
end

function BufferDisplayBuilder.build(options: BuildOptions?): Handle
	local onReorder = options and options.onReorder or nil
	local onRemove = options and options.onRemove or nil

	local cap = Defaults.CAP
	local cellWidth = Defaults.TILE_WIDTH
	local gap = Defaults.TILE_GAP
	local totalWidth = cellWidth * cap + gap * (cap - 1)

	local container = Instance.new("Frame")
	container.Name = "BufferDisplay"
	container.Size = UDim2.new(
		0, totalWidth,
		0, Defaults.TILE_HEIGHT + Defaults.EDGE_HEIGHT + Defaults.ROW_PADDING * 2
	)
	container.BackgroundTransparency = 1
	container.BorderSizePixel = 0

	local layout = Instance.new("UIListLayout")
	layout.FillDirection = Enum.FillDirection.Horizontal
	layout.VerticalAlignment = Enum.VerticalAlignment.Center
	layout.Padding = UDim.new(0, gap)
	layout.SortOrder = Enum.SortOrder.LayoutOrder
	layout.Parent = container

	local views: { TileView } = {}
	local cells: { Frame } = {}

	for i = 1, cap do
		local view = makeTile()
		view.cell.LayoutOrder = i
		view.cell.Parent = container
		views[i] = view
		cells[i] = view.cell
	end

	-- ── Interaction state ─────────────────────────────────────────
	local currentTiles: { Tile } = {}
	local selectedIdx: number? = nil
	local dragFrom: number? = nil
	-- The pointer that pressed the tile; set and cleared with `dragFrom`.
	local dragInput: InputObject? = nil
	local dragStartPos: Vector2? = nil
	local isDragging = false
	local dragGhost: Frame? = nil
	local connections: { RBXScriptConnection } = {}
	local pulseStrokeTweens: { Tween } = {}
	local validWordStrokeTweens: { Tween } = {}
	local sparkleActive = false
	local sparkleTask: thread? = nil

	-- ── Helpers ───────────────────────────────────────────────────

	local function clearSelectionStroke()
		for i = 1, cap do
			removeRing(cells[i], SELECTION_STROKE_NAME)
		end
	end

	local function setSelectionHighlight(idx: number?)
		clearSelectionStroke()
		if idx and currentTiles[idx] then
			ensureRing(cells[idx], SELECTION_STROKE_NAME, SELECTION_STROKE_COLOR, SELECTION_STROKE_THICKNESS)
		end
	end

	local function snapFlash(idx: number)
		local flash = Instance.new("Frame")
		flash.Name = "SnapFlash"
		flash.Size = UDim2.fromScale(1, 1)
		flash.BackgroundColor3 = Defaults.SNAP_FLASH_COLOR
		flash.BorderSizePixel = 0
		flash.ZIndex = LAYER_RING
		addCorner(flash, Defaults.CORNER_RADIUS)
		flash.Parent = cells[idx]
		local tween = TweenService:Create(
			flash,
			TweenInfo.new(SNAP_FLASH_DURATION, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
			{ BackgroundTransparency = 1 }
		)
		tween.Completed:Connect(function()
			flash:Destroy()
		end)
		tween:Play()
	end

	local function destroyGhost()
		if dragGhost then
			dragGhost:Destroy()
			dragGhost = nil
		end
	end

	-- Let go of the held tile, leaving any tap-to-swap selection alone.
	local function endDrag()
		dragFrom = nil
		dragInput = nil
		dragStartPos = nil
		isDragging = false
		destroyGhost()
	end

	local function cancelAll()
		selectedIdx = nil
		endDrag()
		clearSelectionStroke()
	end

	local function getCellIndexAtPos(screenPos: Vector2): number?
		for i = 1, cap do
			local ap = cells[i].AbsolutePosition
			local as_ = cells[i].AbsoluteSize
			if
				screenPos.X >= ap.X
				and screenPos.X <= ap.X + as_.X
				and screenPos.Y >= ap.Y
				and screenPos.Y <= ap.Y + as_.Y
			then
				return i
			end
		end
		return nil
	end

	-- Center the ghost on the cursor.
	-- Ghost Position.Offset is in ScreenGui UI-space (pre-UIScale). The ghost's
	-- visual half-size in screen pixels = TILE_W/H * scale, so dividing through
	-- gives the clean form below, which avoids reading AbsoluteSize before the
	-- first layout pass has rendered the ghost.
	local function moveGhost(ghost: Frame, screenPos: Vector2)
		local screenGui = HudLayoutManager:getScreenGui()
		local uiScaleObj = screenGui:FindFirstChildWhichIsA("UIScale")
		local scale = if uiScaleObj then uiScaleObj.Scale else 1
		local sgAbsPos = screenGui.AbsolutePosition
		ghost.Position = UDim2.fromOffset(
			(screenPos.X - sgAbsPos.X) / scale - Defaults.TILE_WIDTH / 2,
			(screenPos.Y - sgAbsPos.Y) / scale - Defaults.TILE_HEIGHT / 2
		)
	end

	local function createGhost(fromIdx: number): Frame
		local source = views[fromIdx]
		local view = makeTile()
		paintTile(view, source.label.Text, source.colorStroke.Color)
		view.face.BackgroundTransparency = GHOST_TRANSPARENCY
		view.colorStroke.Transparency = GHOST_TRANSPARENCY
		view.edge.Visible = false

		local ghost = view.cell
		ghost.Name = "DragGhost"
		ghost.ZIndex = GHOST_ZINDEX
		for _, child in ghost:GetDescendants() do
			if child:IsA("GuiObject") then
				child.ZIndex += GHOST_ZINDEX
			end
		end

		ghost.Parent = HudLayoutManager:getScreenGui()
		return ghost
	end

	-- ── Per-cell input: record which tile the gesture started on ──
	for i = 1, cap do
		local idx = i
		local conn = cells[i].InputBegan:Connect(function(input: InputObject)
			if not BufferDragRules.canStart(dragInput :: any, input :: any) then
				return
			end
			-- Clears a drag whose release was missed.
			endDrag()
			dragFrom = idx
			dragInput = input
			dragStartPos = Vector2.new(input.Position.X, input.Position.Y)
			log:info(string.format("InputBegan cell %d", idx))
		end)
		table.insert(connections, conn)
	end

	-- ── Global: move ghost while dragging ─────────────────────────
	local inputChangedConn = UserInputService.InputChanged:Connect(function(input: InputObject)
		if dragFrom == nil or not BufferDragRules.moves(dragInput :: any, input :: any) then
			return
		end
		local pos = Vector2.new(input.Position.X, input.Position.Y)
		if not isDragging then
			local startPos = dragStartPos
			if startPos and (pos - startPos).Magnitude >= DRAG_THRESHOLD_PX then
				if currentTiles[dragFrom] then
					isDragging = true
					local ghost = createGhost(dragFrom)
					dragGhost = ghost
					moveGhost(ghost, pos)
					log:info(string.format("Drag started cell %d", dragFrom))
				else
					endDrag()
				end
			end
		else
			if dragGhost then
				moveGhost(dragGhost, pos)
			end
		end
	end)
	table.insert(connections, inputChangedConn)

	-- ── Global: commit or cancel on release ───────────────────────
	local inputEndedConn = UserInputService.InputEnded:Connect(function(input: InputObject)
		if dragFrom == nil then
			return
		end
		local ending = BufferDragRules.ending(dragInput :: any, input :: any)
		if ending == "ignore" then
			return
		end
		if ending == "cancel" then
			endDrag()
			return
		end

		local endPos = Vector2.new(input.Position.X, input.Position.Y)
		local fromIdx = dragFrom :: number

		if isDragging then
			-- ── Drag path ────────────────────────────────────────
			endDrag()
			local targetIdx = getCellIndexAtPos(endPos)
			if targetIdx and targetIdx ~= fromIdx and currentTiles[fromIdx] and onReorder then
				onReorder(fromIdx, targetIdx)
				snapFlash(targetIdx)
				log:info(string.format("Drag swap %d → %d", fromIdx, targetIdx))
			end
		else
			-- ── Tap path ─────────────────────────────────────────
			endDrag()
			local tappedIdx = fromIdx

			if not currentTiles[tappedIdx] then
				-- Empty slot — cancel any pending selection
				cancelAll()
				log:info("Tapped empty slot, cancelled")
				return
			end

			if selectedIdx == nil then
				selectedIdx = tappedIdx
				setSelectionHighlight(tappedIdx)
				log:info(string.format("Selected cell %d", tappedIdx))
			elseif selectedIdx == tappedIdx then
				local removeIdx = selectedIdx :: number
				cancelAll()
				if onRemove then
					onRemove(removeIdx)
					log:info(string.format("Tap destroy cell %d", removeIdx))
				end
			else
				local fromSel = selectedIdx :: number
				cancelAll()
				if onReorder then
					onReorder(fromSel, tappedIdx)
					snapFlash(tappedIdx)
					log:info(string.format("Tap swap %d → %d", fromSel, tappedIdx))
				end
			end
		end
	end)
	table.insert(connections, inputEndedConn)

	-- ── Handle ────────────────────────────────────────────────────
	local handle = { gui = container } :: Handle

	function handle:setTiles(tiles: { Tile })
		-- Update cached snapshot used by interaction code
		currentTiles = {}
		for i, t in tiles do
			currentTiles[i] = t
		end

		for i = 1, cap do
			local tile = tiles[i]
			if tile then
				-- Wildcard tiles hold "*" but render as "★".
				paintTile(views[i], Wildcard.toDisplay(tile.letter), Colors.tint(tile.color))
			else
				paintTile(views[i], "", nil)
			end
		end

		-- Re-apply selection ring after visual reset (the ring is a child
		-- Instance and survives a repaint, but explicitly re-sync in case the
		-- tile at selectedIdx became empty after a remove).
		if selectedIdx then
			setSelectionHighlight(selectedIdx)
		end
	end

	function handle:popTile(idx: number)
		local cell = cells[idx]
		if not cell then return end
		local scaleInst: UIScale = cell:FindFirstChildOfClass("UIScale") or Instance.new("UIScale")
		scaleInst.Parent = cell
		scaleInst.Scale = Defaults.POP_SCALE
		TweenService:Create(scaleInst, Defaults.POP_TWEEN, { Scale = 1 }):Play()
	end

	function handle:setMindFullPulse(active: boolean)
		for _, t in pulseStrokeTweens do
			t:Cancel()
		end
		table.clear(pulseStrokeTweens)
		for i = 1, cap do
			if active then
				local stroke = ensureRing(
					cells[i], PULSE_STROKE_NAME,
					Defaults.PULSE_STROKE_COLOR, Defaults.PULSE_STROKE_THICKNESS
				)
				local t = TweenService:Create(stroke, Defaults.PULSE_TWEEN,
					{ Transparency = Defaults.PULSE_STROKE_TRANSPARENCY })
				t:Play()
				table.insert(pulseStrokeTweens, t)
			else
				removeRing(cells[i], PULSE_STROKE_NAME)
			end
		end
	end

	function handle:setValidWordGlow(active: boolean)
		for _, t in validWordStrokeTweens do t:Cancel() end
		table.clear(validWordStrokeTweens)

		for i = 1, cap do
			if active and currentTiles[i] then
				local stroke = ensureRing(
					cells[i], VALID_WORD_STROKE_NAME,
					Defaults.VALID_WORD_STROKE_COLOR, Defaults.VALID_WORD_STROKE_THICKNESS
				)
				local strokeTween = TweenService:Create(stroke, Defaults.VALID_WORD_STROKE_PULSE,
					{ Transparency = Defaults.VALID_WORD_STROKE_TRANSPARENCY })
				strokeTween:Play()
				table.insert(validWordStrokeTweens, strokeTween)
			else
				removeRing(cells[i], VALID_WORD_STROKE_NAME)
			end
		end
	end

	local function spawnSparkleLabel()
		local filledIndices: { number } = {}
		for i = 1, cap do
			if currentTiles[i] then
				table.insert(filledIndices, i)
			end
		end
		if #filledIndices == 0 then return end

		local sg        = HudLayoutManager:getScreenGui()
		local uiScaleObj = sg:FindFirstChildWhichIsA("UIScale")
		local scale     = if uiScaleObj then uiScaleObj.Scale else 1
		local sgAbsPos  = sg.AbsolutePosition

		local cellIdx  = filledIndices[math.random(1, #filledIndices)]
		local cell     = cells[cellIdx]
		local cellPos  = cell.AbsolutePosition
		local cellSize = cell.AbsoluteSize

		local screenX = cellPos.X + math.random(0, math.floor(cellSize.X))
		local screenY = cellPos.Y + math.random(0, math.floor(cellSize.Y))
		local uiX = (screenX - sgAbsPos.X) / scale
		local uiY = (screenY - sgAbsPos.Y) / scale

		local label = Instance.new("TextLabel")
		label.Size                = UDim2.fromOffset(Defaults.SPARKLE_TEXT_SIZE, Defaults.SPARKLE_TEXT_SIZE)
		label.AnchorPoint         = Vector2.new(0.5, 0.5)
		label.Position            = UDim2.fromOffset(uiX, uiY)
		label.BackgroundTransparency = 1
		label.Text                = Defaults.SPARKLE_CHAR
		label.TextColor3          = Defaults.SPARKLE_COLOR
		label.TextSize            = Defaults.SPARKLE_TEXT_SIZE
		label.Font                = Defaults.SPARKLE_FONT
		label.TextTransparency    = 0
		label.ZIndex              = Defaults.SPARKLE_ZINDEX
		label.Parent              = sg

		local driftX = math.random(-Defaults.SPARKLE_WOBBLE, Defaults.SPARKLE_WOBBLE)
		TweenService:Create(label, TweenInfo.new(Defaults.SPARKLE_DURATION, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
			Position         = UDim2.fromOffset(uiX + driftX, uiY - Defaults.SPARKLE_DRIFT),
			TextTransparency = 1,
		}):Play()

		task.delay(Defaults.SPARKLE_DURATION, function()
			if label.Parent then label:Destroy() end
		end)
	end

	function handle:setSparkle(active: boolean)
		sparkleActive = active
		if active and not sparkleTask then
			sparkleTask = task.spawn(function()
				while sparkleActive do
					spawnSparkleLabel()
					task.wait(1 / Defaults.SPARKLE_RATE)
				end
				sparkleTask = nil
			end)
		elseif not active and sparkleTask then
			task.cancel(sparkleTask)
			sparkleTask = nil
		end
	end

	function handle:playMemorizeOk()
		local faded: { TileView } = {}
		local function fade(target: Instance, goal: { [string]: any })
			TweenService:Create(target, Defaults.MEMORIZE_FADE, goal):Play()
		end
		for i = 1, cap do
			if currentTiles[i] then
				local view = views[i]
				table.insert(faded, view)
				fade(view.face, { BackgroundTransparency = 1 })
				fade(view.rim, { Transparency = 1 })
				fade(view.edge, { BackgroundTransparency = 1 })
				fade(view.edgeStroke, { Transparency = 1 })
				fade(view.colorStroke, { Transparency = 1 })
				fade(view.label, { TextTransparency = 1 })
				fade(view.labelStroke, { Transparency = 1 })
			end
		end
		task.delay(Defaults.MEMORIZE_FADE.Time, function()
			if not container.Parent then return end
			handle:setTiles({})
			for _, view in faded do
				view.edge.BackgroundTransparency = 0
				view.edgeStroke.Transparency = 0
				view.colorStroke.Transparency = 0
				view.label.TextTransparency = 0
				view.labelStroke.Transparency = 0
			end
		end)
	end

	function handle:playMemorizeFail()
		for i = 1, cap do
			if currentTiles[i] then
				local face = views[i].face
				local origColor = face.BackgroundColor3
				TweenService:Create(face, Defaults.REJECT_TWEEN, { BackgroundColor3 = Defaults.REJECT_COLOR }):Play()
				task.delay(Defaults.REJECT_TWEEN.Time, function()
					if face.Parent then
						TweenService:Create(face, Defaults.REJECT_TWEEN, { BackgroundColor3 = origColor }):Play()
					end
				end)
			end
		end
		local origPos = container.Position
		local shakeStep = Defaults.SHAKE_DURATION_SEC / (Defaults.SHAKE_CYCLES * 2)
		task.spawn(function()
			for _ = 1, Defaults.SHAKE_CYCLES do
				if not container.Parent then return end
				container.Position = UDim2.new(
					origPos.X.Scale, origPos.X.Offset + Defaults.SHAKE_OFFSET_PX,
					origPos.Y.Scale, origPos.Y.Offset
				)
				task.wait(shakeStep)
				if not container.Parent then return end
				container.Position = UDim2.new(
					origPos.X.Scale, origPos.X.Offset - Defaults.SHAKE_OFFSET_PX,
					origPos.Y.Scale, origPos.Y.Offset
				)
				task.wait(shakeStep)
			end
			if container.Parent then
				container.Position = origPos
			end
		end)
	end

	function handle:destroy()
		cancelAll()
		for _, t in pulseStrokeTweens do t:Cancel() end
		table.clear(pulseStrokeTweens)
		for _, t in validWordStrokeTweens do t:Cancel() end
		table.clear(validWordStrokeTweens)
		for _, conn in connections do conn:Disconnect() end
		table.clear(connections)
		sparkleActive = false
		if sparkleTask then
			task.cancel(sparkleTask)
			sparkleTask = nil
		end
		container:Destroy()
	end

	return handle
end

return BufferDisplayBuilder
