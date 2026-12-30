-- Dress pass: the school hall. Court floor, wall bays and bench rows round the rim,
-- exit markers, ledges, the Overhang landing mat, the court's edge and the slab
-- underneath, from Kit_GymHall. Dresses the same greybox parts as dress/terrain.luau.
-- Run the kit first, then:
-- return require(game.ServerStorage.LevelArtRun:Clone())("gym/dress/hall.luau")
-- Deterministic: every random draw comes from a seeded Random, in a fixed order.
-- Run it after Gym_Cover, Gym_SetPieces and Gym_POI: the rim is trimmed round them.
local ART = require(game.ServerStorage.LevelArtPrelude:Clone())

local PASS = "Gym_Hall"
local KIT = "Kit_GymHall"
local V3 = Vector3.new
local TAU = math.pi * 2

----------------------------------------------------------------------
-- Constants
----------------------------------------------------------------------
local SEED_UNDERSIDE = 7202
local SEED_TONE = 7204
local PACE_EVERY = 60

-- Outline of the floor, found by raycasting down onto the wedges.
local OUTLINE_STEPS = 96
local OUTLINE_FROM = 100
local OUTLINE_TO = 180
local OUTLINE_STEP = 1
local OUTLINE_REFINE = 0.25
local RAY_UP = 10
local RAY_DOWN = 20

-- Ridge
local LIP_MAX_HEIGHT = 6
local BENCHES = { "Ridge_Lip_A", "Ridge_Lip_C" }
local LOW_WALL = "Ridge_Lip_B"
local MASSES = { "Ridge_Mass_A", "Ridge_Mass_B", "Ridge_Mass_C", "Ridge_Mass_Small", "Ridge_Mass_Plain" }
-- assets whose fittings must not be distorted
local TIGHT = { Ridge_Mass_C = true }
local TIGHT_FIT = { 0.85, 1.2 }
local MARKERS = { Spit = "Gate_Spit", Stones = "Gate_Stones", Overhang = "Gate_Overhang" }
local MARKER_MIN_LENGTH = 19
local MARKER_MIN_HEIGHT = 16
local MARKER_MIN_GATE_DIST = 14
local MARKER_MAX_GATE_DIST = 75 -- farther than this it no longer marks the gate
-- tried in order: full size clear of the joints, then smaller, then closer to them
local MARKER_FITS = { { scale = 1, clear = 2 }, { scale = 0.85, clear = 2 }, { scale = 0.85, clear = 0.2 } }
local VARIETY_SLACK = 0.15

-- The court: rectangles { xMin, xMax, zMin, zMax } from the island centre, in z
-- order. Measured: the widest five bands of 8-stud rows that stay 5 studs or
-- more inside the Ridge_Collider ring (gate parts closing its openings).
local COURT = {
	{ -62, 42, -120, -96 },
	{ -63, 93, -96, -64 },
	{ -122, 122, -64, 48 },
	{ -112, 106, 48, 96 },
	{ -78, 68, 96, 120 },
}
local INLAY_THICK = 0.2
local SHEET_TOP = 0.04
local SHEET_INSET = 1.5
local BOARD_TOP = 0.08
local PAINT_TOP = 0.12
local LINE_TOP = 0.15
local FLICKER_STEP = 0.04
local BOARD_W = 8
local BOARD_MAX_LEN = 72
local BOARD_JOINT = 0.12
local BOARD_DARK_EVERY = 7
local BOARD_TONE = 0.02
local LINE_W = 0.74
local LINE_INSET = 1.5
local CENTRE_STOP = 23 -- the boss's centre circle (radius 22) belongs to the set pieces
local KEY_DEPTH = 28
local KEY_HALF = 16
local KEY_ARC = 11
local ARC_SEGMENTS = 10

-- Rim strip
local RIM_STEPS = 96
local RIM_SHIFT = 0.9 -- the kit's rim origin sits this far outside the floor outline
local RIM_JOIN = 0.8
local RIM_STEP = 0.03 -- neighbours differ in height by this, so tops never flicker

-- Underside: tiers from the floor outline down, each stepping inward.
local UNDER_TIERS = {
	{ n = 48, top = -0.6, bottom = -10, out = 0.2, thick = 14, role = "GymConcrete" },
	{ n = 32, top = -9, bottom = -20, out = -9, thick = 24, role = "GymConcreteDark" },
	{ n = 24, top = -19, bottom = -30, out = -24, thick = 32, role = "GymConcrete" },
}
local UNDER_OVERLAP = 2.5
local UNDER_RETRIES = 4
local UNDER_BACKOFF = 3.5
local UNDER_CAP_BOTTOM = -3
local UNDER_CORES = { -- { size, y top, y bottom, yaw, role }
	{ 150, -4, -28, 20, "GymConcreteDark" },
	{ 104, -28, -42, 55, "GymConcrete" },
	{ 62, -42, -56, 10, "GymConcreteDark" },
}
local JOIST_Y = -31.5 -- top of the steel under the third tier
local JOISTS = 9
local JOIST_PITCH = 24
local DUCTS = 8
local PIPES = 16

----------------------------------------------------------------------
-- Helpers
----------------------------------------------------------------------
local pacing = 0
local function pace()
	pacing += 1
	if pacing % PACE_EVERY == 0 then
		task.wait()
	end
end

local center = ART.islandCenter()
local floorTop = center.Y
local toneRng = Random.new(SEED_TONE)

local function kitAsset(name: string): Model
	local folder = ART.root():FindFirstChild(KIT)
	local model = folder and folder:FindFirstChild(name)
	assert(model, "run gym/kits/hall.luau first: missing " .. name)
	return model :: Model
end

local function prim(folder: Instance, role: string, size: Vector3, cf: CFrame, name: string, opts)
	opts = opts or {}
	pace()
	return ART.prim(folder, {
		role = role,
		name = name,
		size = size,
		cf = cf,
		shape = opts.shape,
		shadow = opts.shadow,
		color = opts.color,
	})
end

----------------------------------------------------------------------
-- Floor
----------------------------------------------------------------------
-- A flat slab given relative to the island centre, its top `top` over the floor.
local function inlay(folder: Folder, role: string, x: number, z: number, w: number, d: number, top: number, name: string, yaw: number?, color: Color3?)
	prim(folder, role, V3(w, INLAY_THICK, d), CFrame.new(center.X + x, floorTop + top - INLAY_THICK / 2, center.Z + z) * CFrame.Angles(0, math.rad(yaw or 0), 0), name, { shadow = false, color = color })
end

local function dressBoards(folder: Folder)
	local n = 0
	for _, r in COURT do
		local xMin, xMax, zMin, zMax = r[1], r[2], r[3], r[4]
		for z0 = zMin, zMax - BOARD_W, BOARD_W do
			local row = math.floor(z0 / BOARD_W)
			local width = xMax - xMin
			local pieces = math.ceil(width / BOARD_MAX_LEN)
			local len = width / pieces
			-- butt joints shift from row to row
			local shift = ((row * 5) % 7 - 3) / 3 * len * 0.3
			local x = xMin
			for i = 1, pieces do
				local x1 = if i == pieces then xMax else xMin + len * i + shift
				n += 1
				local role = if n % BOARD_DARK_EVERY == 3 then "GymFloorDark" else "GymFloor"
				inlay(folder, role, (x + x1) / 2, z0 + BOARD_W / 2, x1 - x - BOARD_JOINT, BOARD_W - BOARD_JOINT, BOARD_TOP, "Board_" .. n, 0, ART.shade(role, toneRng:NextNumber(-BOARD_TONE, BOARD_TONE)))
				x = x1
			end
		end
	end
end

local function dressLines(folder: Folder)
	local n = 0
	-- a straight line between two points on the floor
	local function line(x0: number, z0: number, x1: number, z1: number, top: number?)
		local dx, dz = x1 - x0, z1 - z0
		local len = math.sqrt(dx * dx + dz * dz)
		if len < LINE_W then
			return
		end
		n += 1
		inlay(folder, "GymLine", (x0 + x1) / 2, (z0 + z1) / 2, len + LINE_W, LINE_W, top or LINE_TOP, "Line_" .. n, -math.deg(math.atan2(dz, dx)))
	end

	-- the boundary: round the outside of the rectangles, LINE_INSET inside them
	local first, last = COURT[1], COURT[#COURT]
	for side = 1, 2 do
		local inward = if side == 1 then LINE_INSET else -LINE_INSET
		local from = first[3] + LINE_INSET
		for i, r in COURT do
			local x = r[side] + inward
			local nextRect = COURT[i + 1]
			local to = r[4] - LINE_INSET
			if nextRect then
				-- the step sits inside whichever rectangle reaches further out
				local nextX = nextRect[side] + inward
				local wider = if side == 1 then nextRect[1] < r[1] else nextRect[2] > r[2]
				to = r[4] + if wider then LINE_INSET else -LINE_INSET
				line(x, from, x, to)
				line(x, to, nextX, to)
				from = to
			else
				line(x, from, x, to)
			end
		end
	end
	line(first[1] + LINE_INSET, first[3] + LINE_INSET, first[2] - LINE_INSET, first[3] + LINE_INSET)
	line(last[1] + LINE_INSET, last[4] - LINE_INSET, last[2] - LINE_INSET, last[4] - LINE_INSET)

	-- centre line, broken round the boss's circle
	line(0, first[3] + LINE_INSET, 0, -CENTRE_STOP)
	line(0, CENTRE_STOP, 0, last[4] - LINE_INSET)

	-- a key at each end of the widest rectangle
	local wide = COURT[3]
	for side, s in { -1, 1 } do
		local edge = if s < 0 then wide[1] + LINE_INSET else wide[2] - LINE_INSET
		local inner = edge - s * KEY_DEPTH
		inlay(folder, "GymPaint", (edge + inner) / 2, 0, KEY_DEPTH, KEY_HALF * 2, PAINT_TOP, "Key_Paint_" .. side)
		line(edge, -KEY_HALF, inner, -KEY_HALF)
		line(edge, KEY_HALF, inner, KEY_HALF)
		line(inner, -KEY_HALF, inner, KEY_HALF)
		for i = 1, ARC_SEGMENTS do
			local a0 = -math.pi / 2 + math.pi * (i - 1) / ARC_SEGMENTS
			local a1 = -math.pi / 2 + math.pi * i / ARC_SEGMENTS
			line(inner - s * KEY_ARC * math.cos(a0), KEY_ARC * math.sin(a0), inner - s * KEY_ARC * math.cos(a1), KEY_ARC * math.sin(a1))
		end
	end
end

----------------------------------------------------------------------
-- The floor outline: how far the walkable floor reaches at each angle.
----------------------------------------------------------------------
local outline: { [number]: number } = {}
local function measureOutline(wedges: { BasePart })
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Include
	params.FilterDescendantsInstances = wedges
	local function floorAt(dir: Vector3, r: number): boolean
		return workspace:Raycast(center + dir * r + V3(0, RAY_UP, 0), V3(0, -RAY_DOWN, 0), params) ~= nil
	end
	for i = 0, OUTLINE_STEPS - 1 do
		local theta = i / OUTLINE_STEPS * TAU
		local dir = V3(math.cos(theta), 0, math.sin(theta))
		local reach = OUTLINE_FROM
		for r = OUTLINE_FROM, OUTLINE_TO, OUTLINE_STEP do
			if floorAt(dir, r) then
				reach = r
			end
		end
		for fine = reach + OUTLINE_REFINE, reach + OUTLINE_STEP - OUTLINE_REFINE, OUTLINE_REFINE do
			if floorAt(dir, fine) then
				reach = fine
			end
		end
		outline[i] = reach
	end
end

local function edgeR(theta: number): number
	local f = (theta / TAU * OUTLINE_STEPS) % OUTLINE_STEPS
	local i = math.floor(f)
	local a, b = outline[i], outline[(i + 1) % OUTLINE_STEPS]
	return a + (b - a) * (f - i)
end

----------------------------------------------------------------------
-- Boxes: everything on the rim is solid. Art may touch or sit on other art, never
-- pass through it, so each piece is trimmed against what was built before it.
----------------------------------------------------------------------
-- An upright box: centre in the floor plane, its two horizontal unit axes with
-- their half sizes, and its bottom and top (world Y).
type Box = { c: Vector2, a: Vector2, b: Vector2, ha: number, hb: number, y0: number, y1: number, upper: boolean? }

local function flat(v: Vector3): Vector2
	return Vector2.new(v.X, v.Z)
end

local function partBox(part: BasePart): Box?
	local cf, h = part.CFrame, part.Size / 2
	local axes = { { cf.XVector, h.X }, { cf.YVector, h.Y }, { cf.ZVector, h.Z } }
	for i, up in axes do
		if math.abs(up[1].Y) > 0.99 then
			local a, b = axes[i % 3 + 1], axes[(i + 1) % 3 + 1]
			return {
				c = flat(part.Position),
				a = flat(a[1]).Unit,
				b = flat(b[1]).Unit,
				ha = a[2],
				hb = b[2],
				y0 = part.Position.Y - up[2],
				y1 = part.Position.Y + up[2],
			}
		end
	end
	return nil
end

-- The box round `parts`, square to the horizontal axes of `frame`.
local function boundsBox(frame: CFrame, parts: { BasePart }): Box
	local x = flat(frame.XVector)
	if x.Magnitude < 0.5 then
		x = flat(frame.YVector)
	end
	x = x.Unit
	local z = Vector2.new(-x.Y, x.X)
	local lo, hi = Vector3.one * math.huge, -Vector3.one * math.huge
	for _, p in parts do
		local h = p.Size / 2
		for _, sx in { -1, 1 } do
			for _, sy in { -1, 1 } do
				for _, sz in { -1, 1 } do
					local w = p.CFrame:PointToWorldSpace(V3(sx * h.X, sy * h.Y, sz * h.Z))
					local l = V3(flat(w):Dot(x), w.Y, flat(w):Dot(z))
					lo, hi = lo:Min(l), hi:Max(l)
				end
			end
		end
	end
	local mid, half = (lo + hi) / 2, (hi - lo) / 2
	return { c = x * mid.X + z * mid.Z, a = x, b = z, ha = half.X, hb = half.Z, y0 = lo.Y, y1 = hi.Y }
end

local function corners(box: Box, grow: number): { Vector2 }
	local a, b = box.a * (box.ha + grow), box.b * (box.hb + grow)
	return { box.c - a - b, box.c + a - b, box.c + a + b, box.c - a + b }
end

local function clipPolygon(points: { Vector2 }, axis: Vector2, limit: number): { Vector2 }
	local out = {}
	for i, p in points do
		local q = points[i % #points + 1]
		local dp, dq = p:Dot(axis) - limit, q:Dot(axis) - limit
		if dp <= 0 then
			table.insert(out, p)
		end
		if (dp < 0 and dq > 0) or (dp > 0 and dq < 0) then
			table.insert(out, p:Lerp(q, dp / (dp - dq)))
		end
	end
	return out
end

-- How far along `t` the box `other` (grown by `grow`) reaches inside the strip
-- |s - centre.s| < halfS. nil if it stays out of the strip.
local function reachAlong(centre: Vector2, t: Vector2, s: Vector2, halfS: number, other: Box, grow: number): (number?, number?)
	local points = corners(other, grow)
	points = clipPolygon(points, s, centre:Dot(s) + halfS)
	points = clipPolygon(points, -s, -centre:Dot(s) + halfS)
	local lo, hi = math.huge, -math.huge
	for _, p in points do
		local v = (p - centre):Dot(t)
		lo, hi = math.min(lo, v), math.max(hi, v)
	end
	if hi < lo then
		return nil, nil
	end
	return lo, hi
end

local SKIN = 0.05 -- touching is fine: overlaps thinner than this are left
local function meets(one: Box, other: Box, grow: number?): boolean
	if math.min(one.y1, other.y1) - math.max(one.y0, other.y0) < SKIN then
		return false
	end
	local lo, hi = reachAlong(one.c, one.a, one.b, one.hb - SKIN, other, grow or 0)
	return lo ~= nil and (hi :: number) > -one.ha + SKIN and (lo :: number) < one.ha - SKIN
end

-- Some ridge segments are tilted a few degrees: how far a part's top and bottom
-- lean out past the upright box.
local function lean(part: BasePart): number
	local cf, h = part.CFrame, part.Size / 2
	for _, up in { { cf.XVector, h.X }, { cf.YVector, h.Y }, { cf.ZVector, h.Z } } do
		if math.abs(up[1].Y) > 0.99 then
			return flat(up[1]).Magnitude * up[2]
		end
	end
	return 0
end

-- Cut `part` back so it stays out of `obstacle`. Returns what is left (0, 1 or
-- more parts). `whole` parts (ribs, legs) are dropped rather than shortened.
local MIN_PIECE = 0.6
-- Layers of one piece overlap each other. Cut flush, their end faces would share a
-- plane and flicker, so the inner ones are cut this much shorter.
local SETBACK = { Wall = 0.18, Wainscot = 0.11, Rail = 0.05, Core = 0.03, Rim_Edge = 0.03, Line = 0.2 }
local function cut(part: BasePart, obstacle: Box, whole: boolean, along: Vector2?): { BasePart }
	local box = partBox(part)
	if not box then
		return { part }
	end
	local grow = lean(part)
	if not meets(box, obstacle, grow) then
		return { part }
	end
	if whole or not (part:IsA("Part") and part.Shape == Enum.PartType.Block) then
		part:Destroy()
		return {}
	end
	local out = {}
	local cf = part.CFrame
	local axes = { cf.XVector, cf.YVector, cf.ZVector }
	local function indexOf(dir: Vector2?): number
		for i, axis in axes do
			if dir then
				if math.abs(flat(axis):Dot(dir)) > 0.99 then
					return i
				end
			elseif math.abs(axis.Y) > 0.99 then
				return i
			end
		end
		error("no axis")
	end
	-- resize along one local axis to the interval lo..hi (measured from the centre)
	local function piece(from: BasePart, index: number, sign: number, lo: number, hi: number): BasePart
		local size = { from.Size.X, from.Size.Y, from.Size.Z }
		size[index] = hi - lo
		local clone = from:Clone()
		clone.Size = V3(size[1], size[2], size[3])
		clone.CFrame = from.CFrame + axes[index] * sign * (lo + hi) / 2
		clone.Parent = from.Parent
		return clone
	end
	-- an obstacle that may be sat on: keep what stands above it
	if obstacle.upper and box.y1 > obstacle.y1 + 0.3 then
		local v = indexOf(nil)
		local sign = math.sign(axes[v].Y)
		local half = (box.y1 - box.y0) / 2
		table.insert(out, piece(part, v, sign, obstacle.y1 - box.y0 - half, half))
		local lower = piece(part, v, sign, -half, obstacle.y1 - box.y0 - half)
		part:Destroy()
		part = lower
		box = partBox(part) :: Box
	end
	local t, s, ht, hs = box.a, box.b, box.ha, box.hb
	-- shorten along the piece's length where it is given, else the longer side
	local second = box.hb > box.ha
	if along then
		second = math.abs(box.b:Dot(along)) > math.abs(box.a:Dot(along))
	end
	if second then
		t, s, ht, hs = box.b, box.a, box.hb, box.ha
	end
	local lo, hi = reachAlong(box.c, t, s, hs - SKIN, obstacle, grow)
	local setback = SETBACK[(part.Name:gsub("_%d+$", ""))] or 0
	if lo then
		lo, hi = lo - setback, (hi :: number) + setback
	end
	local index = indexOf(t)
	local sign = math.sign(flat(axes[index]):Dot(t))
	if lo and lo - -ht >= MIN_PIECE then
		table.insert(out, piece(part, index, sign, -ht, math.min(lo, ht)))
	end
	if hi and ht - hi >= MIN_PIECE then
		table.insert(out, piece(part, index, sign, math.max(hi, -ht), ht))
	end
	part:Destroy()
	return out
end

local WHOLE = { "^Rib_", "^Leg_", "^FrontLeg_", "^RestPost_", "^Slat_" }
local function isWhole(part: BasePart): boolean
	for _, pattern in WHOLE do
		if part.Name:match(pattern) then
			return true
		end
	end
	return false
end

local function trim(parts: { BasePart }, obstacles: { Box }, along: Vector2?): { BasePart }
	for _, obstacle in obstacles do
		local kept = {}
		for _, part in parts do
			for _, p in cut(part, obstacle, isWhole(part), along) do
				table.insert(kept, p)
			end
		end
		parts = kept
	end
	pace()
	return parts
end

local function append(to: { Box }, from: { Box })
	for _, b in from do
		table.insert(to, b)
	end
end

local function artOf(model: Model): { BasePart }
	local out = {}
	for _, d in model:GetDescendants() do
		if d:IsA("BasePart") and d ~= model.PrimaryPart then
			table.insert(out, d)
		end
	end
	return out
end

----------------------------------------------------------------------
-- What stands against the rim and belongs to other passes (read only)
----------------------------------------------------------------------
local function visibleParts(node: Instance): { BasePart }
	local out = {}
	if node:IsA("BasePart") and node.Transparency < 1 then
		table.insert(out, node)
	end
	for _, d in node:GetDescendants() do
		if d:IsA("BasePart") and d.Transparency < 1 then
			table.insert(out, d)
		end
	end
	return out
end

local function otherArt()
	local found = { store = {}, gates = {}, cover = {}, landmarks = {}, fixtures = {}, masts = {}, trusses = {} }
	local root = workspace:FindFirstChild(ART.DRESS_ROOT_NAME)
	-- the equipment store: its greybox shell, widened to its art below the roof
	local roof = ART.greybox("Cave_Ridge_Roof")[1]
	local shell = ART.greybox("Cave_Ridge_")
	local roofTop = 0
	for _, p in shell do
		roofTop = math.max(roofTop, boundsBox(roof.CFrame, { p }).y1)
	end
	local setPieces = root and root:FindFirstChild("Gym_SetPieces")
	if setPieces then
		for _, m in setPieces:GetChildren() do
			if m.Name:match("^Cave_Ridge") then
				for _, p in visibleParts(m) do
					local b = boundsBox(roof.CFrame, { p })
					if b.y1 <= roofTop + 1.5 then
						table.insert(shell, p)
					end
				end
			end
		end
	end
	-- stacks and other floor pieces are as solid to a wall as the store is
	local stacks = {}
	if setPieces then
		for _, m in setPieces:GetChildren() do
			local name = m.Name
			if not (name:match("^Cave_Ridge") or name:match("^Overlook") or name:match("^Floodlight") or name:match("^Truss") or name:match("^Roof")) then
				for _, p in visibleParts(m) do
					table.insert(stacks, partBox(p) or boundsBox(roof.CFrame, { p }))
				end
			end
		end
	end
	append(found.store, stacks)
	-- the spectators' gallery and the floodlight masts, part by part
	if setPieces then
		for _, m in setPieces:GetChildren() do
			-- roof trusses and lamps only matter to the tall marker silhouettes
			local list = if m.Name:match("^Overlook")
				then found.fixtures
				elseif m.Name:match("^Floodlight") then found.masts
				elseif m.Name:match("^Truss") or m.Name:match("^Roof") then found.trusses
				else nil
			if list then
				for _, p in visibleParts(m) do
					table.insert(list, partBox(p) or boundsBox(p.CFrame, { p }))
				end
			end
		end
	end
	found.shell = boundsBox(roof.CFrame, shell)
	-- walls are cut only by what can actually be seen of the store
	for _, p in shell do
		if p.Transparency < 1 then
			table.insert(found.store, partBox(p) or boundsBox(roof.CFrame, { p }))
		end
	end

	for _, wall in ART.island():GetChildren() do
		if wall:IsA("BasePart") and (wall.Name:match("^Gate_") or wall.Name:match("^Cover")) and wall.Name ~= "Gate_OverhangSlab" and wall.Name ~= "Gate_CaveRidge" then
			local parts = { wall }
			for _, child in wall:GetChildren() do
				if child:IsA("BasePart") then
					table.insert(parts, child)
				end
			end
			table.insert(if wall.Name:match("^Gate_") then found.gates else found.cover, boundsBox(wall.CFrame, parts))
		end
	end
	local cover = root and root:FindFirstChild("Gym_Cover")
	if cover then
		for _, m in cover:GetChildren() do
			local parts = visibleParts(m)
			if #parts > 0 then
				local frame = if m:IsA("Model") then m:GetPivot() else (m :: BasePart).CFrame
				table.insert(found.cover, boundsBox(frame, parts))
			end
		end
	end
	local poi = root and root:FindFirstChild("Gym_POI")
	if poi then
		for _, p in visibleParts(poi) do
			local box = partBox(p) or boundsBox(p.CFrame, { p })
			if p.Material ~= Enum.Material.Concrete then
				table.insert(found.landmarks, box)
			end
		end
	end
	return found
end

----------------------------------------------------------------------
-- Ridge
----------------------------------------------------------------------
local usage: { [string]: number } = {}
local assignments: { string } = {}
local ridgeStats = { posts = 0, stubs = 0, plain = 0, bays = 0, carrying = 0, Window = 0, Bars = 0, Hoop = 0 }

local function inwardTurn(part: BasePart): number
	-- the kit's playfield face is local +X
	return if ART.towardCenter(part).X < 0 then 180 else 0
end

local function fitCost(part: BasePart, asset: string): number?
	local scale = part.Size / kitAsset(asset).PrimaryPart.Size
	local lo, hi = ART.FIT_MIN, ART.FIT_MAX
	if TIGHT[asset] then
		lo, hi = TIGHT_FIT[1], TIGHT_FIT[2]
	end
	local worst = 0
	for _, f in { scale.X, scale.Y, scale.Z } do
		-- tolerance: 6 / 10 in single precision must still count as 0.6
		if f < lo - 1e-4 or f > hi + 1e-4 then
			return nil
		end
		worst = math.max(worst, math.abs(math.log(f)))
	end
	return worst
end

-- Best-fitting asset, preferring the least used among nearly-as-good ones.
local function pickAsset(part: BasePart, list: { string }): string?
	local best, bestCost = nil, math.huge
	local fits = {}
	for _, name in list do
		local cost = fitCost(part, name)
		if cost then
			fits[name] = cost
			if cost < bestCost then
				best, bestCost = name, cost
			end
		end
	end
	local chosen = best
	for _, name in list do
		local cost = fits[name]
		if cost and cost <= bestCost + VARIETY_SLACK and (usage[name] or 0) < (usage[chosen] or 0) then
			chosen = name
		end
	end
	return chosen
end

local function segmentBox(part: BasePart): Box
	return boundsBox(part.CFrame, { part })
end

-- the segment's own frame: +X toward the court, Z along its length
local function segmentFrame(part: BasePart): CFrame
	return part.CFrame * CFrame.Angles(0, math.rad(inwardTurn(part)), 0)
end

----------------------------------------------------------------------
-- Corner posts
----------------------------------------------------------------------
local POST_PROUD = 0.45 -- the shaft stands this far out of the wall on each face
local POST_CAP_OUT = 0.15
local POST_CAP_H = 0.7
local POST_FOOT_H = 0.9
local POST_RISE = 1 -- over the taller neighbour
local POST_MIN = 2
local POST_MIN_LONG = 3.5 -- along the wall: a pilaster, not a slab
local POST_MAX_LONG = 6
local JOINT_REACH = 0.5 -- each side: pieces within 1 stud of each other are joined

local function insideBox(p: Vector2, box: Box, grow: number): boolean
	return math.abs((p - box.c):Dot(box.a)) <= box.ha + grow and math.abs((p - box.c):Dot(box.b)) <= box.hb + grow
end

local function buildPost(folder: Folder, frame: CFrame, width: number, z0: number, z1: number, height: number)
	ridgeStats.posts += 1
	local model = Instance.new("Model")
	model.Name = "Post_" .. ridgeStats.posts
	model.Parent = folder
	local function block(role: string, grow: number, y0: number, y1: number, name: string)
		local y = floorTop + (y0 + y1) / 2 - frame.Position.Y
		prim(model, role, V3(width + 2 * grow, y1 - y0, z1 - z0 + 2 * grow), frame * CFrame.new(0, y, (z0 + z1) / 2), name)
	end
	block("GymTimberDark", POST_CAP_OUT, 0, POST_FOOT_H, "Post_Foot")
	block("GymTimber", 0, POST_FOOT_H, height - POST_CAP_H, "Post_Shaft")
	block("GymTimber", POST_CAP_OUT, height - POST_CAP_H, height, "Post_Cap")
end

type Post = { frame: CFrame, width: number, z0: number, z1: number, height: number, box: Box }

-- Keep z0..z1 of a post's footprint out of `blockers`, keeping the longer side.
local function clipPost(origin: Vector2, axisX: Vector2, axisZ: Vector2, reach: number, z0: number, z1: number, y1: number, blockers: { Box }): (number, number)
	for _, b in blockers do
		if math.min(b.y1, y1) - math.max(b.y0, floorTop) > SKIN then
			local from, to = reachAlong(origin, axisZ, axisX, reach - SKIN, b, POST_CAP_OUT)
			if from and (to :: number) > z0 and from < z1 then
				if from - z0 >= z1 - (to :: number) then
					z1 = from
				else
					z0 = to :: number
				end
			end
		end
	end
	return z0, z1
end

local function postBlockers(others): { Box }
	local blockers = {}
	for _, list in { others.gates, others.cover, others.store, others.fixtures, others.masts, others.landmarks } do
		append(blockers, list)
	end
	return blockers
end

local function addPost(specs: { Post }, posts: { Box }, frame: CFrame, width: number, z0: number, z1: number, height: number)
	local axisX, axisZ = flat(frame.XVector).Unit, flat(frame.ZVector).Unit
	-- posts stand upright even where the segment leans
	local upright = CFrame.fromMatrix(frame.Position, V3(axisX.X, 0, axisX.Y), V3(0, 1, 0), V3(axisZ.X, 0, axisZ.Y))
	local box: Box = {
		c = flat(frame.Position) + axisZ * (z0 + z1) / 2,
		a = axisX,
		b = axisZ,
		ha = width / 2 + POST_CAP_OUT,
		hb = (z1 - z0) / 2 + POST_CAP_OUT,
		y0 = floorTop,
		y1 = floorTop + height,
	}
	table.insert(posts, box)
	table.insert(specs, { frame = upright, width = width, z0 = z0, z1 = z1, height = height, box = box })
end

-- One post per joint between a ridge segment and its neighbour (segment or gate).
local function planPosts(specs: { Post }, segments: { BasePart }, others): { Box }
	local posts: { Box } = {}
	local joints = {}
	local boxes = {}
	for i, s in segments do
		boxes[i] = segmentBox(s)
	end
	local function consider(i: number, j: number?, other: Box)
		local s = segments[i]
		local own = boxes[i]
		local overlap = corners(own, JOINT_REACH)
		for _, side in { { other.a, other.ha }, { other.b, other.hb } } do
			local axis, half = side[1], side[2] + JOINT_REACH
			overlap = clipPolygon(overlap, axis, other.c:Dot(axis) + half)
			overlap = clipPolygon(overlap, -axis, -other.c:Dot(axis) + half)
		end
		if #overlap == 0 then
			return
		end
		table.insert(joints, { i = i, j = j, other = other, overlap = overlap, height = math.max(s.Size.Y, other.y1 - floorTop) })
	end
	for i = 1, #segments do
		for j = i + 1, #segments do
			-- the post stands on the taller (then longer) of the two
			local a, b = i, j
			if segments[b].Size.Y > segments[a].Size.Y or (segments[b].Size.Y == segments[a].Size.Y and segments[b].Size.Z > segments[a].Size.Z) then
				a, b = b, a
			end
			consider(a, b, boxes[b])
		end
		for _, gate in others.gates do
			consider(i, nil, gate)
		end
	end
	table.sort(joints, function(x, y)
		if x.height ~= y.height then
			return x.height > y.height
		end
		if x.i ~= y.i then
			return x.i < y.i
		end
		return (x.j or 0) < (y.j or 0)
	end)

	for _, joint in joints do
		local s = segments[joint.i]
		local frame = segmentFrame(s)
		local axisZ = flat(frame.ZVector).Unit
		local axisX = flat(frame.XVector).Unit
		local origin = flat(frame.Position)
		local lo, hi = math.huge, -math.huge
		for _, p in joint.overlap do
			local z = (p - origin):Dot(axisZ)
			lo, hi = math.min(lo, z), math.max(hi, z)
		end
		local thick = s.Size.X
		local width = thick + 2 * POST_PROUD
		local length = math.clamp(hi - lo + 0.6, POST_MIN_LONG, POST_MAX_LONG)
		local mid = (lo + hi) / 2
		local z0, z1 = mid - length / 2, mid + length / 2
		-- stay inside the two boxes plus a stud
		local reach = width / 2 + POST_CAP_OUT
		local function allowed(z: number): boolean
			for _, x in { -reach, reach } do
				local p = origin + axisX * x + axisZ * z
				if not (insideBox(p, boxes[joint.i], 1) or insideBox(p, joint.other, 1)) then
					return false
				end
			end
			return true
		end
		while z1 - z0 > POST_MIN and not allowed(z0 - POST_CAP_OUT) do
			z0 += 0.25
		end
		while z1 - z0 > POST_MIN and not allowed(z1 + POST_CAP_OUT) do
			z1 -= 0.25
		end
		-- stay out of earlier posts, gate frames, cover and the store
		local blockers = postBlockers(others)
		append(blockers, posts)
		local height = joint.height + POST_RISE
		z0, z1 = clipPost(origin, axisX, axisZ, reach, z0, z1, floorTop + height, blockers)
		if z1 - z0 >= POST_MIN then
			addPost(specs, posts, frame, width, z0, z1, height)
		end
	end
	return posts
end

----------------------------------------------------------------------
-- Fittings and markers: keeping clear along a bay
----------------------------------------------------------------------
local JOINT_CLEAR = 2.25
local TOUCH_CLEAR = 0.3

local function isFitting(part: BasePart): boolean
	local name = part.Name
	return name:match("^Frame_%d$") ~= nil
		or name:match("^Glass_%d$") ~= nil
		or name:match("^Mullion_%d$") ~= nil
		or name:match("^Sill_%d$") ~= nil
		or name == "Upright"
		or name == "Rung"
		or name == "BoardFrame"
		or name == "Board"
		or name == "Bracket"
		or name:match("^Square_") ~= nil
		or name:match("^Rim_") ~= nil
end

-- The nearest shift that puts z0..z1 inside lo..hi and clear of `blocked`.
local function freeShift(z0: number, z1: number, lo: number, hi: number, blocked: { { number } }): number?
	local candidates = { 0, lo - z0, hi - z1 }
	for _, b in blocked do
		table.insert(candidates, b[1] - z1)
		table.insert(candidates, b[2] - z0)
	end
	local best: number? = nil
	for _, d in candidates do
		local ok = z0 + d >= lo - 0.01 and z1 + d <= hi + 0.01
		for _, b in blocked do
			if z0 + d < b[2] - 0.01 and z1 + d > b[1] + 0.01 then
				ok = false
			end
		end
		if ok and (not best or math.abs(d) < math.abs(best)) then
			best = d
		end
	end
	return best
end

-- Where along the bay `frame` a fitting of this cross-section cannot stand.
local function blockedZ(frame: CFrame, x0: number, x1: number, y0: number, y1: number, lists: { { any } }): { { number } }
	local axisX, axisZ = flat(frame.XVector).Unit, flat(frame.ZVector).Unit
	local centre = flat(frame.Position) + axisX * (x0 + x1) / 2
	local out = {}
	for _, list in lists do
		local boxes, clear = list[1], list[2]
		for _, b in boxes do
			if math.min(b.y1, y1) - math.max(b.y0, y0) > SKIN then
				local from, to = reachAlong(centre, axisZ, axisX, (x1 - x0) / 2, b, 0)
				if from then
					table.insert(out, { from - clear, (to :: number) + clear })
				end
			end
		end
	end
	return out
end

-- extents of parts in `frame`: min and max corner
local function extents(frame: CFrame, parts: { BasePart }): (Vector3, Vector3)
	local lo, hi = Vector3.one * math.huge, -Vector3.one * math.huge
	for _, p in parts do
		local h = p.Size / 2
		for _, sx in { -1, 1 } do
			for _, sy in { -1, 1 } do
				for _, sz in { -1, 1 } do
					local l = frame:PointToObjectSpace(p.CFrame:PointToWorldSpace(V3(sx * h.X, sy * h.Y, sz * h.Z)))
					lo, hi = lo:Min(l), hi:Max(l)
				end
			end
		end
	end
	return lo, hi
end

local function moveAlong(frame: CFrame, parts: { BasePart }, d: number)
	for _, p in parts do
		p.CFrame += frame.ZVector * d
	end
end

----------------------------------------------------------------------
-- Plain wall behind the store: the kit's layers, cut round what stands there
----------------------------------------------------------------------
-- layer: role, face (from the greybox face), bottom, top (above the bay floor)
local WALL_LAYERS = {
	{ "Wall", "GymWall", -0.3, 0, -0.8 },
	{ "Skirting", "GymTimberDark", 0.05, 0, 0.9 },
	{ "Wainscot", "GymWainscot", -0.1, 0.9, 5.6 },
	{ "Rail", "GymTimber", 0.1, 5.6, 6.2 },
	{ "Cap", "GymTimber", 0.2, -0.8, 0 }, -- negative heights count from the top
}
local WALL_MIN = 1.2

-- The parts of the bay's face (along z, up y; segment local) that are still free.
-- `inner` narrows the test to a strip behind the face, from there outward.
local function freeCells(s: BasePart, blockers: { Box }, inner: number?): { { z0: number, z1: number, spans: { { number } } } }
	local frame = segmentFrame(s)
	local axisX, axisZ = flat(frame.XVector).Unit, flat(frame.ZVector).Unit
	local half, top = s.Size.Z / 2, s.Size.Y / 2
	local outer = s.Size.X / 2 + 0.15
	local back = inner or -outer
	local centre = flat(frame.Position) + axisX * (back + outer) / 2
	local rects = {}
	local edges = { -half, half }
	for _, b in blockers do
		local y0, y1 = b.y0 - frame.Position.Y, b.y1 - frame.Position.Y
		if math.min(y1, top) - math.max(y0, -top) > SKIN then
			local from, to = reachAlong(centre, axisZ, axisX, (outer - back) / 2 + lean(s), b, 0.1)
			if from and (to :: number) > -half and from < half then
				local z0 = math.max(math.floor(from * 2) / 2, -half)
				local z1 = math.min(math.ceil((to :: number) * 2) / 2, half)
				y0 = if y0 < -top + 1.5 then -top else math.floor(y0 * 2) / 2
				table.insert(rects, { z0, z1, y0, math.ceil(y1 * 2) / 2 })
				table.insert(edges, z0)
				table.insert(edges, z1)
			end
		end
	end
	table.sort(edges)
	local cells = {}
	for i = 1, #edges - 1 do
		local z0, z1 = edges[i], edges[i + 1]
		if z1 - z0 < 0.01 then
			continue
		end
		local mid = (z0 + z1) / 2
		local cuts = {}
		for _, r in rects do
			if mid > r[1] and mid < r[2] then
				table.insert(cuts, r)
			end
		end
		table.sort(cuts, function(a, b)
			return a[3] < b[3]
		end)
		local spans, y = {}, -top
		for _, r in cuts do
			if r[3] - y >= WALL_MIN then
				table.insert(spans, { y, math.min(r[3], top) })
			end
			y = math.max(y, r[4])
		end
		if top - y >= WALL_MIN then
			table.insert(spans, { y, top })
		end
		local last = cells[#cells]
		local same = last ~= nil and #last.spans == #spans and math.abs(last.z1 - z0) < 0.01
		for k, span in spans do
			same = same and math.abs(last.spans[k][1] - span[1]) < 0.01 and math.abs(last.spans[k][2] - span[2]) < 0.01
		end
		if same then
			last.z1 = z1
		else
			table.insert(cells, { z0 = z0, z1 = z1, spans = spans })
		end
	end
	return cells
end

-- A post at each end of the wall that stops against the store.
local function storePosts(specs: { Post }, posts: { Box }, s: BasePart, blockers: { Box }, others)
	local frame = segmentFrame(s)
	local axisX, axisZ = flat(frame.XVector).Unit, flat(frame.ZVector).Unit
	local half, top = s.Size.Z / 2, s.Size.Y / 2
	local width = s.Size.X + 2 * POST_PROUD
	local function whole(cell): boolean
		return cell ~= nil and #cell.spans == 1 and cell.spans[1][1] <= -top + 0.01 and cell.spans[1][2] >= top - 0.01
	end
	local cells = freeCells(s, blockers)
	for i, cell in cells do
		if not whole(cell) then
			continue
		end
		for _, side in { -1, 1 } do
			local beside = cells[i + side]
			if beside and not whole(beside) then
				local edge = if side < 0 then cell.z0 else cell.z1
				local z0 = math.max(math.min(edge, edge - side * POST_MIN_LONG), -half)
				local z1 = math.min(math.max(edge, edge - side * POST_MIN_LONG), half)
				local height = s.Position.Y + top - floorTop + POST_RISE
				local list = postBlockers(others)
				append(list, posts)
				z0, z1 = clipPost(flat(frame.Position), axisX, axisZ, width / 2 + POST_CAP_OUT, z0, z1, floorTop + height, list)
				if z1 - z0 >= POST_MIN then
					addPost(specs, posts, frame, width, z0, z1, height)
				end
			end
		end
	end
end

local CLOSER_T = 1.4 -- a thin facing where a neighbour grazed the back of a bay away
local CLOSER_MIN = 3

local function buildStoreWall(model: Model, s: BasePart, blockers: { Box }, inner: number?): { BasePart }
	local frame = segmentFrame(s)
	local bottom, top = -s.Size.Y / 2, s.Size.Y / 2
	local out = {}
	for _, cell in freeCells(s, blockers, inner) do
		if cell.z1 - cell.z0 < (if inner then CLOSER_MIN else WALL_MIN) then
			continue
		end
		for _, span in cell.spans do
			for _, layer in WALL_LAYERS do
				local y0 = if layer[4] < 0 then top + layer[4] else bottom + layer[4]
				local y1 = if layer[5] > 0 then bottom + layer[5] else top + layer[5]
				y0, y1 = math.max(y0, span[1]), math.min(y1, span[2])
				if y1 - y0 >= 0.4 then
					local cf = frame * CFrame.new(0, (y0 + y1) / 2, (cell.z0 + cell.z1) / 2)
					local x1 = s.Size.X / 2 + layer[3]
					local x0 = inner or -x1
					cf *= CFrame.new((x0 + x1) / 2, 0, 0)
					table.insert(out, prim(model, layer[2], V3(x1 - x0, y1 - y0, cell.z1 - cell.z0), cf, layer[1]))
				end
			end
		end
	end
	return out
end

----------------------------------------------------------------------
-- Stubs: a short end of wall beyond a post goes into the post
----------------------------------------------------------------------
local STUB_MAX = 4

local function clearStubs(s: BasePart, model: Model, specs: { Post }, others, grown: { Box })
	local frame = segmentFrame(s)
	local walls = {}
	for _, p in artOf(model) do
		if p.Name:match("^Wall") then
			table.insert(walls, p)
		end
	end
	for _, wall in walls do
		if wall.Parent == nil then
			continue
		end
		local lo, hi = extents(frame, { wall })
		-- judged along the length, over every piece that continues it
		local z0, z1 = lo.Z, hi.Z
		if z1 - z0 >= STUB_MAX then
			continue
		end
		local box = boundsBox(frame, { wall })
		local post: Post? = nil
		for _, spec in specs do
			if meets(box, spec.box, 0.7) then
				post = spec
				break
			end
		end
		if not post then
			continue
		end
		local continues = false
		for _, other in walls do
			if other ~= wall and other.Parent then
				local a, b = extents(frame, { other })
				if b.Z - a.Z >= STUB_MAX and a.Z < z1 + 0.5 and b.Z > z0 - 0.5 then
					continues = true
				end
			end
		end
		if continues then
			continue
		end
		for _, p in artOf(model) do
			local a, b = extents(frame, { p })
			local mid = (a.Z + b.Z) / 2
			if (a.Z >= z0 - 0.4 and b.Z <= z1 + 0.4) or (p.Name:match("^Rib_") and mid >= z0 - 0.7 and mid <= z1 + 0.7) then
				p:Destroy()
			end
		end
		ridgeStats.stubs += 1
		-- widen the post over it, as far as 6 studs and its neighbours allow
		local b = post.box
		local mid = (post.z0 + post.z1) / 2
		local from, to = post.z0, post.z1
		for _, corner in corners(box, 0) do
			local v = mid + (corner - b.c):Dot(b.b)
			from, to = math.min(from, v), math.max(to, v)
		end
		local spare = math.max(POST_MAX_LONG - (post.z1 - post.z0), 0)
		local low = math.min(post.z0 - from, spare)
		local high = math.min(to - post.z1, spare - low)
		local origin = b.c - b.b * mid
		local blockers = postBlockers(others)
		for _, spec in specs do
			if spec ~= post then
				table.insert(blockers, spec.box)
			end
		end
		local nz0, nz1 = clipPost(origin, b.a, b.b, post.width / 2 + POST_CAP_OUT, post.z0 - low, post.z1 + high, b.y1, blockers)
		nz0, nz1 = math.min(nz0, post.z0), math.max(nz1, post.z1)
		post.z0, post.z1 = nz0, nz1
		b.c = origin + b.b * (nz0 + nz1) / 2
		b.hb = (nz1 - nz0) / 2 + POST_CAP_OUT
		table.insert(grown, b)
	end
end

----------------------------------------------------------------------
-- Fittings, built into whatever clear stretch each wall bay has
----------------------------------------------------------------------
local CLEAR_MIN = 6 -- between posts, cover and the like
local TALL = 20 -- windows from this height, wall bars under it
local FIT_GAP = 3 -- between two of a kind
local FIT_WIDEST = 8
local FIT_NARROWEST = 2
local HOOPS = 2
local HOOP_W = 12
local HOOP_NARROWEST = 8
local HOOP_R = 1.2
local HOOP_SIDES = 8
local LONG_AXIS = V3(1, 0, 0) -- the court's keys are at the two X ends
local DEPTH = { Window = 0.9, Bars = 0.8, Hoop = 3.3 }

-- {a, b} minus the {a, b} intervals of `blocked`
local function subtract(spans: { { number } }, blocked: { { number } }): { { number } }
	for _, b in blocked do
		local out = {}
		for _, sp in spans do
			if b[1] > sp[1] then
				table.insert(out, { sp[1], math.min(sp[2], b[1]) })
			end
			if b[2] < sp[2] then
				table.insert(out, { math.max(sp[1], b[2]), sp[2] })
			end
		end
		spans = out
	end
	return spans
end

-- The wall's face (local x) and the clear stretches for a fitting y0..y1 up the bay.
local function clearStretches(s: BasePart, model: Model, kind: string, y0: number, y1: number, posts: { Box }, walls: { Box }, others): (number, { { number } })
	local frame = segmentFrame(s)
	local face = -math.huge
	local spans = {}
	local ribs = {}
	for _, p in artOf(model) do
		if p.Name:match("^Rib_") then
			table.insert(ribs, partBox(p) :: Box)
		elseif p.Name:match("^Wall") and not p.Name:match("^Wainscot") then
			local lo, hi = extents(frame, { p })
			if lo.Y <= y0 + 0.1 and hi.Y >= y1 - 0.1 then
				face = math.max(face, (frame:PointToObjectSpace(p.Position)).X + p.Size.X / 2)
				table.insert(spans, { lo.Z, hi.Z })
			end
		end
	end
	if #spans == 0 then
		return 0, spans
	end
	table.sort(spans, function(a, b)
		return a[1] < b[1]
	end)
	local joined = { spans[1] }
	for i = 2, #spans do
		local last = joined[#joined]
		if spans[i][1] <= last[2] + 0.3 then
			last[2] = math.max(last[2], spans[i][2])
		else
			table.insert(joined, spans[i])
		end
	end
	local y = frame.Position.Y
	local function blocked(lists)
		return blockedZ(frame, face + 0.05, face + (DEPTH :: any)[kind], y + y0, y + y1, lists)
	end
	-- 6 clear studs first, then the 2 kept from every post
	local free = subtract(joined, blocked({ { posts, 0 }, { others.gates, 0 }, { others.cover, 0 }, { others.landmarks, 0 }, { others.store, 0 }, { others.fixtures, 0 } }))
	local wide = {}
	for _, sp in free do
		if sp[2] - sp[1] >= CLEAR_MIN then
			table.insert(wide, sp)
		end
	end
	wide = subtract(wide, blocked({
		{ posts, JOINT_CLEAR },
		{ walls, 0.5 },
		{ others.gates, JOINT_CLEAR },
		{ others.cover, 0.5 },
		{ others.landmarks, 0.5 },
		{ others.store, 0.5 },
		{ others.fixtures, 0.5 },
		{ if kind == "Hoop" then {} else ribs, TOUCH_CLEAR }, -- a backboard takes the rib down
	}))
	return face, wide
end

local function fittingHeights(s: BasePart, kind: string): (number, number)
	local bottom, height = -s.Size.Y / 2, s.Size.Y
	if kind == "Window" then
		local y1 = math.min(20.5, height - 2.3)
		return bottom + y1 - 7.5, bottom + y1
	elseif kind == "Bars" then
		return bottom, bottom + math.min(12.5, height - 2)
	end
	local y1 = math.min(19.4, height - 1.4)
	return bottom + y1 - 7.4, bottom + y1
end

local function buildFitting(model: Model, frame: CFrame, kind: string, face: number, z: number, w: number, y0: number, y1: number)
	-- a block from its bottom and top, `out` studs proud of the wall
	local function block(role: string, out: number, thick: number, b: number, t: number, zc: number, length: number, name: string)
		prim(model, role, V3(thick, t - b, length), frame * CFrame.new(face + out, (b + t) / 2, zc), name)
	end
	if kind == "Window" then
		ridgeStats.Window += 1
		block("GymTimber", 0.15, 0.3, y0, y1, z, w, "Frame_1")
		block("Crystal", 0.35, 0.2, y0 + 0.5, y1 - 0.5, z, w - 0.8, "Glass_1")
		block("GymTimber", 0.45, 0.2, y0 + 0.3, y1 - 0.3, z, 0.4, "Mullion_1")
		block("GymTimber", 0.4, 0.8, y0 - 0.5, y0, z, w + 0.6, "Sill_1")
	elseif kind == "Bars" then
		ridgeStats.Bars += 1
		for _, k in { -1, 1 } do
			block("GymTimber", 0.75, 0.5, y0, y1, z + k * (w - 0.6) / 2, 0.6, "Upright")
		end
		for i = 1, 7 do
			local y = y0 + 1.6 + (i - 1) * (y1 - y0 - 2.4) / 6
			block("GymTimberDark", 0.6, 0.4, y, y + 0.45, z, w, "Rung")
		end
	else
		ridgeStats.Hoop += 1
		block("GymPaint", 0.25, 0.5, y0, y1, z, w, "BoardFrame")
		block("GymLine", 0.55, 0.2, y0 + 0.5, y1 - 0.5, z, w - 1, "Board")
		local q0, q1, qw = y0 + 2, y0 + 5, 4.4
		block("GymPaint", 0.7, 0.12, q0, q0 + 0.4, z, qw, "Square_Bottom")
		block("GymPaint", 0.7, 0.12, q1 - 0.4, q1, z, qw, "Square_Top")
		for _, k in { -1, 1 } do
			block("GymPaint", 0.7, 0.12, q0 + 0.4, q1 - 0.4, z + k * (qw - 0.4) / 2, 0.4, "Square_Side")
		end
		local rimY = y0 + 1.8
		block("GymSteel", 0.8, 0.4, rimY - 0.5, rimY + 0.2, z, 1.6, "Bracket")
		local side = 2 * HOOP_R * math.tan(math.pi / HOOP_SIDES) + 0.2
		for i = 1, HOOP_SIDES do
			local a = math.pi * 2 * i / HOOP_SIDES
			local at = frame * CFrame.new(face + 0.65 + HOOP_R + math.cos(a) * HOOP_R, rimY, z + math.sin(a) * HOOP_R)
			prim(model, "GymSteel", V3(0.3, 0.3, side), at * CFrame.Angles(0, -a, 0), "Rim_" .. i)
		end
	end
end

-- n of them spread over one clear stretch
local function fill(model: Model, frame: CFrame, kind: string, face: number, sp: { number }, y0: number, y1: number)
	local room = sp[2] - sp[1] - (if kind == "Window" then 0.6 else 0) -- the sill overhangs
	if room < FIT_NARROWEST then
		return false
	end
	local n = math.max(1, math.floor((room + FIT_GAP) / (FIT_WIDEST + FIT_GAP) + 0.5))
	local w = math.min(FIT_WIDEST, (room - FIT_GAP * (n - 1)) / n)
	if w < FIT_NARROWEST then
		n, w = 1, math.min(FIT_WIDEST, room)
	end
	local pitch = (sp[2] - sp[1]) / n
	for i = 1, n do
		buildFitting(model, frame, kind, face, sp[1] + pitch * (i - 0.5), w, y0, y1)
	end
	return true
end

local function fitBays(bays: { { s: BasePart, model: Model } }, posts: { Box }, occupied: { Box }, others)
	local function otherWalls(model: Model): { Box }
		local walls = {}
		for _, b in occupied do
			if (b :: any).owner ~= model then
				table.insert(walls, b)
			end
		end
		return walls
	end
	-- hoops first: the bays facing down the court with the widest stretch
	local hoops = {}
	for _, bay in bays do
		if math.abs(segmentFrame(bay.s).XVector:Dot(LONG_AXIS)) < 0.8 or bay.s.Size.Y < 16 then
			continue
		end
		local y0, y1 = fittingHeights(bay.s, "Hoop")
		local face, spans = clearStretches(bay.s, bay.model, "Hoop", y0 - 0.5, y1, posts, otherWalls(bay.model), others)
		for i, sp in spans do
			if sp[2] - sp[1] >= HOOP_NARROWEST + 0.5 then
				table.insert(hoops, { bay = bay, i = i, face = face, spans = spans, y0 = y0, y1 = y1, room = sp[2] - sp[1] })
				break
			end
		end
	end
	table.sort(hoops, function(a, b)
		return a.room > b.room
	end)
	local hooped: { [Model]: { number } } = {}
	for i = 1, math.min(HOOPS, #hoops) do
		local h = hoops[i]
		local sp = h.spans[h.i]
		local z = (sp[1] + sp[2]) / 2
		local w = math.min(HOOP_W, sp[2] - sp[1] - 0.5)
		local frame = segmentFrame(h.bay.s)
		for _, p in artOf(h.bay.model) do
			if p.Name:match("^Rib_") and math.abs(frame:PointToObjectSpace(p.Position).Z - z) < w / 2 + 1 then
				p:Destroy()
			end
		end
		buildFitting(h.bay.model, frame, "Hoop", h.face, z, w, h.y0, h.y1)
		hooped[h.bay.model] = { z - w / 2 - FIT_GAP, z + w / 2 + FIT_GAP }
	end
	for _, bay in bays do
		local s, model = bay.s, bay.model
		local kind = if s.Size.Y >= TALL then "Window" else "Bars"
		local y0, y1 = fittingHeights(s, kind)
		local face, spans = clearStretches(s, model, kind, if kind == "Window" then y0 - 0.5 else y0, y1, posts, otherWalls(model), others)
		if hooped[model] then
			spans = subtract(spans, { hooped[model] })
		end
		local any = hooped[model] ~= nil
		for _, sp in spans do
			any = fill(model, segmentFrame(s), kind, face, sp, y0, y1) or any
		end
		ridgeStats.carrying += if any then 1 else 0
		pace()
	end
end

----------------------------------------------------------------------
-- Markers
----------------------------------------------------------------------
-- The silhouette of a marker asset, at its built size, standing on a segment.
local function silhouetteFor(part: BasePart, marker: string, scale: number): Model
	local source = kitAsset(marker)
	local ref = source.PrimaryPart :: BasePart
	local from = ref.CFrame * CFrame.new(0, ref.Size.Y / 2, 0)
	local to = segmentFrame(part) * CFrame.new(0, part.Size.Y / 2, 0)
	local silhouette = source:FindFirstChild("Silhouette")
	assert(silhouette, marker .. " has no Silhouette (re-run the kit)")
	local clone = silhouette:Clone() :: Model
	clone.Name = marker
	for _, d in clone:GetChildren() do
		local p = d :: BasePart
		local rel = from:ToObjectSpace(p.CFrame)
		p.Size *= scale
		p.CFrame = to * CFrame.new(rel.Position * scale) * rel.Rotation
	end
	return clone
end

-- Where the silhouette can stand on segment `s`: the shift along it, or nil.
local function silhouetteShift(s: BasePart, model: Model, posts: { Box }, others, clear: number): number?
	local frame = segmentFrame(s)
	local lo, hi = extents(frame, model:GetChildren() :: any)
	local y = frame.Position.Y
	local blocked = blockedZ(frame, lo.X, hi.X, y + lo.Y, y + hi.Y, {
		{ posts, clear },
		{ others.gates, clear },
		{ others.landmarks, TOUCH_CLEAR },
		{ { others.shell }, TOUCH_CLEAR },
		{ others.masts, TOUCH_CLEAR },
		{ others.trusses, TOUCH_CLEAR },
	})
	return freeShift(lo.Z, hi.Z, -s.Size.Z / 2, s.Size.Z / 2, blocked)
end

----------------------------------------------------------------------
-- Place, then trim in order of who keeps the space
----------------------------------------------------------------------
local BODY = { Skirting = true, Rail = true, End = true, Wall = true, Seat_1 = true, Backrest = true, Wainscot = true, Cap = true }

local function dressRidge(folder: Folder, others, occupied: { Box })
	local segments = ART.greybox("Ridge_Segment")
	local specs: { Post } = {}
	local posts = planPosts(specs, segments, others)

	-- exit markers: the nearest long, tall segment beside each gate with room for one
	local markerFor: { [BasePart]: { any } } = {}
	for _, exit in { "Spit", "Stones", "Overhang" } do
		local gate = ART.greybox(MARKERS[exit])[1]
		local marker = "Ridge_Marker_" .. exit
		local best, bestShift, fit = nil, 0, MARKER_FITS[1]
		for _, try in MARKER_FITS do
			local bestDist = math.huge
			for _, s in segments do
				local dist = V3(s.Position.X - gate.Position.X, 0, s.Position.Z - gate.Position.Z).Magnitude
				if
					s.Size.Z >= MARKER_MIN_LENGTH
					and s.Size.Y >= MARKER_MIN_HEIGHT
					and dist >= MARKER_MIN_GATE_DIST
					and dist <= MARKER_MAX_GATE_DIST
					and dist < bestDist
					and not markerFor[s]
					and not meets(segmentBox(s), others.shell)
				then
					local model = silhouetteFor(s, marker, try.scale)
					local shift = silhouetteShift(s, model, posts, others, try.clear)
					if shift then
						best, bestDist, bestShift, fit = s, dist, shift, try
					end
					model:Destroy()
				end
			end
			if best then
				break
			end
		end
		assert(best, "no ridge mass with room for " .. marker)
		markerFor[best] = { marker, bestShift, fit.scale }
	end

	local placed = {}
	for i, s in segments do
		local name = string.format("Ridge_%02d", i)
		local asset
		if s.Size.Y <= LIP_MAX_HEIGHT then
			-- benches wherever one fits; the low wall takes the short lips
			asset = pickAsset(s, BENCHES) or pickAsset(s, { LOW_WALL })
		else
			asset = pickAsset(s, MASSES)
		end
		assert(asset, "no ridge asset fits " .. tostring(s.Size))
		usage[asset] = (usage[asset] or 0) + 1
		local model = ART.place(PASS, KIT, asset, s, { name = name .. "_" .. asset, turn = inwardTurn(s) })
		local rank = if s.Size.Y > LIP_MAX_HEIGHT then 3 elseif asset ~= LOW_WALL then 2 else 1
		table.insert(placed, { s = s, model = model, asset = asset, rank = rank, name = name })
		table.insert(assignments, string.format("%s (%g x %g x %g) -> %s [%s]", name, math.round(s.Size.X * 10) / 10, math.round(s.Size.Y * 10) / 10, math.round(s.Size.Z * 10) / 10, asset, model:GetAttribute("ArtStretch")))
		pace()
	end
	table.sort(placed, function(a, b)
		if a.rank ~= b.rank then
			return a.rank > b.rank
		end
		if a.s.Size.Y ~= b.s.Size.Y then
			return a.s.Size.Y > b.s.Size.Y
		end
		return a.name < b.name
	end)

	-- walls and benches
	local bays = {}
	for _, piece in placed do
		if piece.rank == 3 and meets(segmentBox(piece.s), others.shell) then
			local list = postBlockers(others)
			append(list, posts)
			storePosts(specs, posts, piece.s, list, others)
		end
	end
	for _, piece in placed do
		local s, model = piece.s, piece.model
		local frame = segmentFrame(s)
		local behindStore = piece.rank == 3 and meets(segmentBox(s), others.shell)
		local body = {}
		for _, p in artOf(model) do
			if behindStore or isFitting(p) then
				p:Destroy()
			else
				table.insert(body, p)
			end
		end
		local obstacles = {}
		append(obstacles, posts)
		append(obstacles, occupied)
		append(obstacles, others.gates)
		append(obstacles, others.store)
		append(obstacles, others.fixtures)
		if piece.rank < 3 then
			append(obstacles, others.cover)
		end
		if behindStore then
			ridgeStats.plain += 1
			body = buildStoreWall(model, s, obstacles)
		else
			body = trim(body, obstacles, flat(frame.ZVector).Unit)
		end
		if piece.rank == 3 then
			ridgeStats.bays += 1
			local grown = {}
			clearStubs(s, model, specs, others, grown)
			-- a widened post swallows what was built up to its old face
			for _, done in bays do
				trim(artOf(done.model), grown, flat(segmentFrame(done.s).ZVector).Unit)
			end
			body = artOf(model)
			trim(body, grown, flat(frame.ZVector).Unit)
			body = artOf(model)
			local left = {}
			for _, p in body do
				if p.Parent then
					table.insert(left, p)
				end
			end
			body = left
			if not behindStore then
				table.insert(bays, { s = s, model = model })
			end
		end

		-- what is left is solid for everything built after it
		local scale = s.Size.X / kitAsset(piece.asset).PrimaryPart.Size.X
		local x0, x1, top = -s.Size.X / 2 - 0.2, s.Size.X / 2 + 0.2, s.Size.Y
		if piece.rank == 2 then
			x1, top = s.Size.X / 2 + 0.5 * scale, s.Size.Y + 0.4
		end
		for _, p in body do
			if BODY[p.Name] then
				local lo, hi = extents(frame, { p })
				local out = lean(p)
				-- skirting and rails can stand a little proud of the box
				local px0, px1 = math.min(x0, lo.X), math.max(x1, hi.X)
				table.insert(occupied, {
					c = flat(frame:PointToWorldSpace(V3((px0 + px1) / 2, (lo.Y + hi.Y) / 2, (lo.Z + hi.Z) / 2))),
					a = flat(frame.XVector).Unit,
					b = flat(frame.ZVector).Unit,
					ha = (px1 - px0) / 2 + out,
					hb = (hi.Z - lo.Z) / 2,
					y0 = floorTop,
					y1 = floorTop + top,
					owner = model,
				} :: any)
			end
		end
	end

	-- close any stretch of a tall bay's face that was trimmed away
	for _, piece in placed do
		if piece.rank == 3 then
			local s = piece.s
			local list = {}
			for _, from in { posts, occupied, others.gates, others.store, others.fixtures, others.landmarks } do
				append(list, from)
			end
			local frame = segmentFrame(s)
			for _, p in buildStoreWall(piece.model, s, list, s.Size.X / 2 - CLOSER_T) do
				if p.Name == "Cap" then
					local lo, hi = extents(frame, { p })
					table.insert(occupied, {
						c = flat(frame:PointToWorldSpace((lo + hi) / 2)),
						a = flat(frame.XVector).Unit,
						b = flat(frame.ZVector).Unit,
						ha = (hi.X - lo.X) / 2,
						hb = (hi.Z - lo.Z) / 2,
						y0 = floorTop,
						y1 = floorTop + s.Size.Y,
						owner = piece.model,
					} :: any)
				end
			end
		end
	end

	-- fittings, after every wall is where it will stay
	table.sort(bays, function(a, b)
		return a.model.Name < b.model.Name
	end)
	fitBays(bays, posts, occupied, others)
	for _, piece in placed do
		local s, model = piece.s, piece.model
		local marker = markerFor[s]
		if marker then
			local silhouette = silhouetteFor(s, marker[1], marker[3])
			moveAlong(segmentFrame(s), silhouette:GetChildren() :: any, marker[2])
			silhouette.Parent = model
			assignments[#assignments + 1] = string.format("%s carries the %s silhouette (moved %.1f along, size %.2f)", piece.name, marker[1], marker[2], marker[3])
		end
		pace()
	end
	for _, spec in specs do
		buildPost(folder, spec.frame, spec.width, spec.z0, spec.z1, spec.height)
	end
	return posts
end

----------------------------------------------------------------------
-- Ledges
----------------------------------------------------------------------
-- The drums are built at the greybox cylinders' exact sizes: moved, not stretched.
local function dressStones(folder: Folder)
	local source = kitAsset("Ledge_Stones")
	for _, p in ART.greybox("Ledge_Stone_") do
		local d = math.round(p.Size.Y)
		local drum = source:FindFirstChild("Drum_" .. d)
		assert(drum, "no drum for diameter " .. d)
		local clone = drum:Clone() :: Model
		clone.Name = "Ledge_Stone_d" .. d
		clone:PivotTo(CFrame.new(p.Position))
		clone:SetAttribute("ArtFor", p.Name)
		clone:SetAttribute("ArtStretch", "1.00, 1.00, 1.00")
		clone.Parent = folder
		ART.hide(PASS, p)
		pace()
	end
end

-- Each spit piece follows its own greybox part (the ramp is tilted). The assets'
-- +Z end (the springs) points away from the island.
local function dressSpit()
	for _, n in { "Ramp", "Mid", "Tip" } do
		local part = ART.greybox("Ledge_Spit_" .. n)[1]
		local turn = if ART.towardCenter(part).Z > 0 then 180 else 0
		local model = ART.place(PASS, KIT, "Ledge_Spit_" .. n, part, { name = "Ledge_Spit_" .. n, turn = turn })
		-- the greybox pieces overlap a little: the ramp covers the mid's near end,
		-- and the tip stops where the mid does
		local mid = ART.greybox("Ledge_Spit_Mid")[1]
		local neighbour = if n == "Mid" then ART.greybox("Ledge_Spit_Ramp")[1] elseif n == "Tip" then mid else nil
		if neighbour then
			local box = boundsBox(mid.CFrame, { neighbour })
			box.y0, box.y1 = mid.Position.Y - 20, mid.Position.Y + 20
			trim(artOf(model), { box }, flat(part.CFrame.ZVector).Unit)
		end
		pace()
	end
end

-- The taller step keeps the space where two overlap; both stop at the wall bays.
local function dressReturns(occupied: { Box })
	local returns = ART.greybox("Ledge_Return_")
	local order = {}
	for i, part in returns do
		table.insert(order, { i = i, part = part })
	end
	table.sort(order, function(a, b)
		if a.part.Size.Y ~= b.part.Size.Y then
			return a.part.Size.Y > b.part.Size.Y
		end
		return a.i < b.i
	end)
	for _, entry in order do
		local model = ART.place(PASS, KIT, "Ledge_Return", entry.part, { name = "Ledge_Return_" .. entry.i })
		local left = trim(artOf(model), occupied)
		for _, p in left do
			if p.Name == "Top" or p.Name == "Core" or p.Name:match("^Course_") then
				table.insert(occupied, partBox(p) :: Box)
			end
		end
	end
end

----------------------------------------------------------------------
-- The court's edge: the kit's timber kerb and concrete edge, segment by segment
----------------------------------------------------------------------
local function dressRim(folder: Folder, obstacles: { Box })
	local overlap = OverlapParams.new()
	overlap.FilterType = Enum.RaycastFilterType.Include
	local solids = {}
	for _, prefix in { "Ledge_Spit", "Ledge_Stone" } do
		for _, p in ART.greybox(prefix) do
			table.insert(solids, p)
		end
	end
	overlap.FilterDescendantsInstances = solids

	local source = kitAsset("Rim_Strip")
	local ref = source.PrimaryPart :: BasePart
	local from = ref.CFrame * CFrame.new(0, ref.Size.Y / 2, 0) -- floor level, +X outward
	local function at(i: number): Vector3
		local theta = (i % RIM_STEPS) / RIM_STEPS * TAU
		return center + V3(math.cos(theta), 0, math.sin(theta)) * outline[i % OUTLINE_STEPS]
	end
	for i = 0, RIM_STEPS - 1 do
		local a, b = at(i), at(i + 1)
		local along = (b - a).Unit
		local len = (b - a).Magnitude + RIM_JOIN
		local outward = along:Cross(V3(0, 1, 0))
		local mid = (a + b) / 2
		if outward:Dot(mid - center) < 0 then
			outward = -outward
		end
		local to = CFrame.fromMatrix(mid + outward * RIM_SHIFT, outward, V3(0, 1, 0))
		-- a ramp or drum meets the floor edge here: leave the opening clear
		if #workspace:GetPartBoundsInBox(to * CFrame.new(0, -ref.Size.Y / 2, 0), V3(ref.Size.X, ref.Size.Y, len), overlap) == 0 then
			for _, partName in { "Edge", "Kerb" } do
				local piece = (source:FindFirstChild(partName) :: BasePart):Clone()
				local rel = from:ToObjectSpace(piece.CFrame)
				-- neighbours overlap: a hair of height difference stops the tops flickering
				piece.CFrame = to * CFrame.new(0, -RIM_STEP * (i % 2), 0) * rel
				-- the edge ends a little inside the kerb: no shared end faces
				piece.Size = V3(piece.Size.X, piece.Size.Y, if partName == "Edge" then len - 0.1 else len)
				piece.Name = "Rim_" .. partName .. "_" .. i
				piece.Parent = folder
				local near = {}
				for _, box in obstacles do
					if (box.c - flat(piece.Position)).Magnitude < box.ha + box.hb + len then
						table.insert(near, box)
					end
				end
				trim({ piece }, near)
			end
		end
	end
end

----------------------------------------------------------------------
-- The slab the hall stands on
----------------------------------------------------------------------
local function dressUnderside(folder: Folder)
	local rng = Random.new(SEED_UNDERSIDE)
	local overlap = OverlapParams.new()
	overlap.FilterType = Enum.RaycastFilterType.Include
	local solids = {}
	for _, prefix in { "Ledge_Spit", "Ledge_Stone", "Gate_OverhangSlab" } do
		for _, p in ART.greybox(prefix) do
			table.insert(solids, p)
		end
	end
	overlap.FilterDescendantsInstances = solids

	for li, tier in UNDER_TIERS do
		local step = TAU / tier.n
		for i = 1, tier.n do
			local theta = (i - 0.5) * step
			local reach = math.min(edgeR(theta - step / 2), edgeR(theta), edgeR(theta + step / 2))
			local rOut = reach + tier.out
			local bottom = tier.bottom - (i % 2) * 0.4
			local radial = V3(math.cos(theta), 0, math.sin(theta))
			local function frame(out: number): (CFrame, Vector3)
				local top = tier.top - (i % 2) * FLICKER_STEP
				local size = V3(2 * out * math.tan(step / 2) + UNDER_OVERLAP, top - bottom, tier.thick)
				local pos = center + radial * (out - tier.thick / 2) + V3(0, (top + bottom) / 2, 0)
				return CFrame.lookAt(pos, pos + radial), size
			end
			local cf, size = frame(rOut)
			if li == 1 and #workspace:GetPartBoundsInBox(cf, size, overlap) > 0 then
				bottom = UNDER_CAP_BOTTOM
				cf, size = frame(rOut)
				local tries = 0
				while tries < UNDER_RETRIES and #workspace:GetPartBoundsInBox(cf, size, overlap) > 0 do
					rOut -= UNDER_BACKOFF
					cf, size = frame(rOut)
					tries += 1
				end
			end
			prim(folder, tier.role, size, cf, string.format("Under_%d_%d", li, i), { color = ART.shade(tier.role, rng:NextNumber(-0.03, 0.03)) })
		end
	end

	for i, c in UNDER_CORES do
		prim(folder, c[5], V3(c[1], c[2] - c[3], c[1]), CFrame.new(center.X, floorTop + (c[2] + c[3]) / 2, center.Z) * CFrame.Angles(0, math.rad(c[4]), 0), "Under_Core_" .. i)
	end

	-- steel joists under the third tier, each a web and a flange, reaching past the concrete
	local third = UNDER_TIERS[#UNDER_TIERS]
	local reach = math.huge
	for i = 0, OUTLINE_STEPS - 1 do
		reach = math.min(reach, outline[i])
	end
	reach += third.out
	for i = 1, JOISTS do
		local z = (i - (JOISTS + 1) / 2) * JOIST_PITCH
		local half = math.sqrt(math.max(reach * reach - z * z, 0)) + 4
		local x = center.X
		prim(folder, "GymSteel", V3(2 * half, 3, 2.4), CFrame.new(x, floorTop + JOIST_Y, center.Z + z), "Joist_Web_" .. i)
		prim(folder, "GymSteel", V3(2 * half, 0.8, 4.4), CFrame.new(x, floorTop + JOIST_Y - 1.9, center.Z + z), "Joist_Flange_" .. i)
	end

	-- ducts round the steel, pipes hanging from the third tier
	for i = 1, DUCTS do
		local theta = (i - 0.5) / DUCTS * TAU
		local radial = V3(math.cos(theta), 0, math.sin(theta))
		local pos = center + radial * (reach - 6) + V3(0, JOIST_Y - 5, 0)
		prim(folder, "GymSteelLight", V3(rng:NextNumber(30, 50), 5, 5), CFrame.lookAt(pos, pos + radial), "Duct_" .. i, { shape = "Cylinder" })
		prim(folder, "GymSteel", V3(1.4, 7, 6), CFrame.lookAt(pos, pos + radial) * CFrame.new(0, 1, 0), "DuctStrap_" .. i)
	end
	for i = 1, PIPES do
		local theta = (i - 0.3 + rng:NextNumber(-0.25, 0.25)) / PIPES * TAU
		local r = edgeR(theta) + third.out - 4
		local len = rng:NextNumber(10, 24)
		local pos = center + V3(math.cos(theta) * r, third.bottom - len / 2 + 0.5, math.sin(theta) * r)
		prim(folder, "GymSteelLight", V3(len, 1.8, 1.8), CFrame.new(pos) * CFrame.Angles(0, 0, math.pi / 2), "Pipe_" .. i, { shape = "Cylinder" })
		prim(folder, "GymSteel", V3(1.2, 2.8, 2.8), CFrame.new(pos - V3(0, len / 2, 0)) * CFrame.Angles(0, 0, math.pi / 2), "PipeCap_" .. i, { shape = "Cylinder" })
	end
end

----------------------------------------------------------------------
-- Run
----------------------------------------------------------------------
----------------------------------------------------------------------
-- Trimming can leave two layers ending on the same plane, which flickers: pull
-- the second one back. Parts of one built piece, turned the same way.
----------------------------------------------------------------------
local FACE_EPS = 0.03
local FACE_STEP = 0.09
local function deflicker(model: Instance)
	local parts = {}
	for _, d in model:GetDescendants() do
		if d:IsA("Part") and d.Shape == Enum.PartType.Block and d.Transparency < 1 then
			table.insert(parts, d)
		end
	end
	for i, a in parts do
		for j = i + 1, #parts do
			local b = parts[j]
			if (a.Color == b.Color and a.Material == b.Material) or a.CFrame.Rotation:ToObjectSpace(b.CFrame.Rotation).LookVector.Z > -0.99999 then
				continue
			end
			for _, k in { "X", "Y", "Z" } do
				for _, sign in { -1, 1 } do
					if k == "Y" and sign < 0 then
						continue -- bottoms are never seen
					end
					local rel = a.CFrame:PointToObjectSpace(b.Position)
					local ha, hb = a.Size / 2, b.Size / 2
					local overlaps = true
					for _, m in { "X", "Y", "Z" } do
						if m ~= k and math.abs((rel :: any)[m]) > (ha :: any)[m] + (hb :: any)[m] - 0.02 then
							overlaps = false
						end
					end
					if overlaps and math.abs(sign * (ha :: any)[k] - ((rel :: any)[k] + sign * (hb :: any)[k])) < FACE_EPS then
						local axis = Vector3.FromAxis((Enum.Axis :: any)[k])
						b.Size -= axis * FACE_STEP
						b.CFrame *= CFrame.new(axis * (-sign * FACE_STEP / 2))
					end
				end
			end
		end
	end
	pace()
end

local total = 0
local report = ART.dress(PASS, function(folder)
	local wedges = ART.greybox("Floor_Wedge")
	measureOutline(wedges)
	for _, w in wedges do
		ART.skin(PASS, w, "GymRunoff")
	end
	-- every built thing is its own Model, so it can be checked against the others
	local function group(name: string): Folder
		local model = Instance.new("Model")
		model.Name = name
		model.Parent = folder
		return model :: any
	end
	local court = group("Court")
	-- one disc over the wedges, under the boards: hides their hairline seams
	local nearest = math.huge
	for i = 0, OUTLINE_STEPS - 1 do
		nearest = math.min(nearest, outline[i])
	end
	local d = (nearest - SHEET_INSET) * 2
	prim(court, "GymRunoff", V3(INLAY_THICK, d, d), CFrame.new(center.X, floorTop + SHEET_TOP - INLAY_THICK / 2, center.Z) * CFrame.Angles(0, 0, math.rad(90)), "GroundSheet", { shape = "Cylinder", shadow = false })
	task.wait()
	dressBoards(court)
	dressLines(court)
	task.wait()
	local others = otherArt()
	local occupied: { Box } = {}
	local posts = dressRidge(folder, others, occupied)
	task.wait()
	dressStones(folder)
	dressSpit()
	local solid = {}
	append(solid, posts)
	append(solid, occupied)
	append(solid, others.gates)
	append(solid, others.store)
	dressReturns(solid)
	ART.adopt(PASS, KIT, "Overhang_Slab", ART.greybox("Gate_OverhangSlab")[1])
	task.wait()
	dressUnderside(group("Underside"))
	task.wait()
	append(solid, others.cover)
	append(solid, others.landmarks)
	append(solid, others.fixtures)
	local rim = group("Rim")
	dressRim(rim, solid)
	-- the kerb lies over the ends of any board that reaches it
	local kerbs = {}
	for _, p in rim:GetChildren() do
		if p.Name:match("^Rim_Kerb") then
			table.insert(kerbs, partBox(p) :: Box)
		end
	end
	local boards = {}
	for _, p in court:GetChildren() do
		if p.Name:match("^Board_") or p.Name:match("^Line_") then
			table.insert(boards, p)
		end
	end
	trim(boards, kerbs)
	for _, m in folder:GetChildren() do
		if m.Name:match("^Ridge_") or m.Name:match("^Ledge_Return") or m.Name == "Rim" then
			deflicker(m)
		end
	end
	for _, x in folder:GetDescendants() do
		if x:IsA("BasePart") and x.Name ~= "GreyboxRef" then
			total += 1
		end
	end
end)

local used = {}
for name, n in usage do
	table.insert(used, name .. "=" .. n)
end
table.sort(used)
return table.concat({
	report,
	"art parts in folder excluding GreyboxRef: " .. total,
	"ridge: " .. table.concat(used, " "),
	string.format("corner posts %d, stubs taken into posts %d, bays behind the store %d", ridgeStats.posts, ridgeStats.stubs, ridgeStats.plain),
	string.format("wall bays %d, carrying a fitting %d: windows %d, wall bars %d, hoops %d", ridgeStats.bays, ridgeStats.carrying, ridgeStats.Window, ridgeStats.Bars, ridgeStats.Hoop),
	table.concat(assignments, "\n"),
	"still grey:\n" .. ART.undressed(),
}, "\n")
