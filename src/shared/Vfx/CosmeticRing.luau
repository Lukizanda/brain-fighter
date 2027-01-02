--!strict

----------------------------------------------------------------------
-- CosmeticRing — a flat ground marker, round or a box: an outline plus a fill
-- that grows.
----------------------------------------------------------------------
-- Geometry and Parts only, so both the lob telegraph (CosmeticLob) and the
-- seekers' burst radius (BombVisuals) can require it without
-- depending on each other, the Skills layer or the Boss layer.
--
-- One thin invisible Part lying on the surface with a top-face SurfaceGui:
-- a round Frame with a UIStroke is the outline, a second round Frame scaled
-- from the centre is the fill. It reads as an outline, not a slab, so
-- several can overlap. No image assets (third-party images do not load).
--
-- `CosmeticRing.warning` is the one look of "this ground is about to hurt":
-- a solid edge on the exact reach, the inside barely tinted so the floor and
-- fighters show through, and a line that sweeps out from the centre with
-- `setFill` and meets the edge as the hit lands.
--
-- Client-local and nothing here can block a ray: CanCollide, CanQuery and
-- CanTouch are all false. The caller owns the lifetime (`destroy`).
----------------------------------------------------------------------

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local makeInert = require(ReplicatedStorage.Shared.Vfx.makeInert)

local CosmeticRing = {}

-- The top face is drawn at this density, so a stroke of N studs is the same
-- width on a 3-stud marker and an 8-stud one.
local PIXELS_PER_STUD = 32
-- The Part is a sheet; the SurfaceGui is on its top face.
local SHEET_THICKNESS_STUDS = 0.1
-- How far above the surface the top face sits. Floor art may rise 0.2 over the
-- collision a ray finds (tools/levelart/README.md): at 0.15 the planks cut
-- through the ring.
local SURFACE_CLEARANCE_STUDS = 0.3
-- 0.3 broke up into dashes at 30 studs (playtest 2026-11-20).
local DEFAULT_STROKE_STUDS = 0.6
local DEFAULT_OUTLINE_TRANSPARENCY = 0.1
local DEFAULT_FILL_TRANSPARENCY = 0.6
-- The look of `CosmeticRing.warning`.
local WARNING_OUTLINE_TRANSPARENCY = 0
local WARNING_WASH_TRANSPARENCY = 0.88
local WARNING_FILL_TRANSPARENCY = 0.85
local WARNING_SWEEP_TRANSPARENCY = 0.35
-- The sweep line's width as a share of the outline's.
local SWEEP_STROKE_SHARE = 0.5
local FULL_CORNER_RADIUS = 0.5
local DIAMETER_PER_RADIUS = 2
local CENTRE = 0.5
local PART_NAME = "CosmeticRing"

export type RingStyle = {
	radius: number,
	-- A box this wide and deep instead of a circle; `radius` is then unused.
	box: Vector2?,
	color: Color3,
	-- Defaults to `color`.
	fillColor: Color3?,
	strokeStuds: number?,
	outlineTransparency: number?,
	fillTransparency: number?,
	-- A tint over the whole marker, whatever the fill. None when nil.
	washTransparency: number?,
	-- A line round the edge of the fill. None when nil.
	sweepTransparency: number?,
}

export type WarningStyle = {
	radius: number,
	color: Color3,
	-- Defaults to `color`.
	fillColor: Color3?,
	strokeStuds: number?,
}

export type Ring = {
	part: Part,
	-- 0 to 1: the fill's radius as a fraction of the marker's.
	setFill: (fraction: number) -> (),
	-- Every part of the marker together.
	setColor: (color: Color3) -> (),
	-- `ground` as in `new`.
	-- A box's depth lies along `facing`.
	moveTo: (ground: Vector3, facing: Vector3?) -> (),
	destroy: () -> (),
}

local function round(frame: Frame)
	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(FULL_CORNER_RADIUS, 0)
	corner.Parent = frame
end

local function sheetAt(ground: Vector3): CFrame
	return CFrame.new(
		ground.X,
		ground.Y + SURFACE_CLEARANCE_STUDS - SHEET_THICKNESS_STUDS * CENTRE,
		ground.Z
	)
end

-- `ground` is the surface point the ring is centred on.
function CosmeticRing.new(ground: Vector3, style: RingStyle): Ring
	local box = style.box
	local diameter = style.radius * DIAMETER_PER_RADIUS
	local footprint = box or Vector2.new(diameter, diameter)
	local strokeStuds = style.strokeStuds or DEFAULT_STROKE_STUDS
	local strokePixels = math.max(1, math.floor(strokeStuds * PIXELS_PER_STUD))

	local part = Instance.new("Part")
	part.Name = PART_NAME
	makeInert(part, true)
	part.Transparency = 1
	part.Size = Vector3.new(footprint.X, SHEET_THICKNESS_STUDS, footprint.Y)
	part.CFrame = sheetAt(ground)

	local gui = Instance.new("SurfaceGui")
	gui.Face = Enum.NormalId.Top
	gui.Adornee = part
	gui.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
	gui.PixelsPerStud = PIXELS_PER_STUD
	gui.LightInfluence = 0
	gui.Parent = part

	-- Inset by the stroke so the outline is not clipped by the canvas edge.
	local outline = Instance.new("Frame")
	outline.AnchorPoint = Vector2.new(CENTRE, CENTRE)
	outline.Position = UDim2.fromScale(CENTRE, CENTRE)
	outline.Size = UDim2.new(1, -strokePixels * 2, 1, -strokePixels * 2)
	outline.BackgroundColor3 = style.fillColor or style.color
	outline.BackgroundTransparency = style.washTransparency or 1
	outline.BorderSizePixel = 0
	outline.Parent = gui
	if not box then
		round(outline)
	end

	local stroke = Instance.new("UIStroke")
	stroke.Color = style.color
	stroke.Thickness = strokePixels
	stroke.Transparency = style.outlineTransparency or DEFAULT_OUTLINE_TRANSPARENCY
	stroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	stroke.Parent = outline

	local fill = Instance.new("Frame")
	fill.AnchorPoint = Vector2.new(CENTRE, CENTRE)
	fill.Position = UDim2.fromScale(CENTRE, CENTRE)
	fill.Size = UDim2.fromScale(0, 0)
	fill.BackgroundColor3 = style.fillColor or style.color
	fill.BackgroundTransparency = style.fillTransparency or DEFAULT_FILL_TRANSPARENCY
	fill.BorderSizePixel = 0
	fill.Visible = false
	fill.Parent = outline
	if not box then
		round(fill)
	end

	local sweep: UIStroke? = nil
	if style.sweepTransparency then
		local line = Instance.new("UIStroke")
		line.Color = style.color
		line.Thickness = math.max(1, strokePixels * SWEEP_STROKE_SHARE)
		line.Transparency = style.sweepTransparency
		line.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
		line.Parent = fill
		sweep = line
	end

	part.Parent = workspace

	return {
		part = part,
		setFill = function(fraction: number)
			local clamped = math.clamp(fraction, 0, 1)
			fill.Visible = clamped > 0
			fill.Size = UDim2.fromScale(clamped, clamped)
		end,
		setColor = function(color: Color3)
			stroke.Color = color
			outline.BackgroundColor3 = color
			fill.BackgroundColor3 = color
			if sweep then
				sweep.Color = color
			end
		end,
		moveTo = function(at: Vector3, facing: Vector3?)
			local sheet = sheetAt(at)
			part.CFrame = if facing then CFrame.lookAlong(sheet.Position, facing) else sheet
		end,
		destroy = function()
			part:Destroy()
		end,
	}
end

-- Ground that is about to hurt. `setFill` runs 0 to 1 as the hit comes.
function CosmeticRing.warning(ground: Vector3, style: WarningStyle): Ring
	return CosmeticRing.new(ground, {
		radius = style.radius,
		color = style.color,
		fillColor = style.fillColor,
		strokeStuds = style.strokeStuds,
		outlineTransparency = WARNING_OUTLINE_TRANSPARENCY,
		washTransparency = WARNING_WASH_TRANSPARENCY,
		fillTransparency = WARNING_FILL_TRANSPARENCY,
		sweepTransparency = WARNING_SWEEP_TRANSPARENCY,
	})
end

return CosmeticRing
