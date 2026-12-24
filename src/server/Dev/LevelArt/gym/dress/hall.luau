-- Dress pass: the school hall. Court floor, wall bays and bench rows round the rim,
-- exit markers, ledges, the Overhang landing mat, the court's edge and the slab
-- underneath, from Kit_GymHall. Dresses the same greybox parts as dress/terrain.luau.
-- Run the kit first, then:
-- return require(game.ServerStorage.LevelArtRun:Clone())("gym/dress/hall.luau")
-- Deterministic: every random draw comes from a seeded Random, in a fixed order.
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
local MARKER_BASE = "Ridge_Mass_Plain" -- the silhouette is lifted onto this, unstretched
local MARKER_MIN_LENGTH = 19
local MARKER_MIN_HEIGHT = 16
local MARKER_MIN_GATE_DIST = 14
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
local PAINT_TOP = 0.1
local LINE_TOP = 0.12
local BOARD_W = 8
local BOARD_MAX_LEN = 72
local BOARD_JOINT = 0.12
local BOARD_DARK_EVERY = 7
local BOARD_TONE = 0.02
local LINE_W = 0.7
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
-- Ridge
----------------------------------------------------------------------
local usage: { [string]: number } = {}
local assignments: { string } = {}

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

local function placeRidge(part: BasePart, asset: string, name: string): Model
	usage[asset] = (usage[asset] or 0) + 1
	local model = ART.place(PASS, KIT, asset, part, { name = name, turn = inwardTurn(part) })
	table.insert(assignments, string.format("%s (%g x %g x %g) -> %s [%s]", name:match("^Ridge_%d+"), math.round(part.Size.X * 10) / 10, math.round(part.Size.Y * 10) / 10, math.round(part.Size.Z * 10) / 10, asset, model:GetAttribute("ArtStretch")))
	pace()
	return model
end

-- Lift a marker's silhouette, at its built size, onto the placed bay.
local function addSilhouette(model: Model, part: BasePart, marker: string)
	local source = kitAsset(marker)
	local ref = source.PrimaryPart :: BasePart
	local from = ref.CFrame * CFrame.new(0, ref.Size.Y / 2, 0)
	local to = part.CFrame * CFrame.Angles(0, math.rad(inwardTurn(part)), 0) * CFrame.new(0, part.Size.Y / 2, 0)
	local silhouette = source:FindFirstChild("Silhouette")
	assert(silhouette, marker .. " has no Silhouette (re-run the kit)")
	local clone = silhouette:Clone()
	clone.Name = marker
	for _, d in clone:GetChildren() do
		local p = d :: BasePart
		p.CFrame = to * from:ToObjectSpace(p.CFrame)
		pace()
	end
	clone.Parent = model
end

local function dressRidge()
	local segments = ART.greybox("Ridge_Segment")
	-- exit markers: the nearest long, tall mass beside each gate, never the gate's lane
	local markerFor: { [BasePart]: string } = {}
	for _, exit in { "Spit", "Stones", "Overhang" } do
		local gate = ART.greybox(MARKERS[exit])[1]
		local best, bestDist = nil, math.huge
		for _, s in segments do
			local flat = V3(s.Position.X - gate.Position.X, 0, s.Position.Z - gate.Position.Z).Magnitude
			if
				s.Size.Z >= MARKER_MIN_LENGTH
				and s.Size.Y >= MARKER_MIN_HEIGHT
				and flat >= MARKER_MIN_GATE_DIST
				and flat < bestDist
				and not markerFor[s]
				and fitCost(s, MARKER_BASE)
			then
				best, bestDist = s, flat
			end
		end
		assert(best, "no ridge mass beside " .. MARKERS[exit])
		markerFor[best] = "Ridge_Marker_" .. exit
	end
	for i, s in segments do
		local name = string.format("Ridge_%02d", i)
		local marker = markerFor[s]
		if marker then
			local model = placeRidge(s, MARKER_BASE, name .. "_" .. marker)
			addSilhouette(model, s, marker)
			assignments[#assignments] ..= " + " .. marker .. " silhouette"
		else
			local asset
			if s.Size.Y <= LIP_MAX_HEIGHT then
				-- benches wherever one fits; the low wall takes the short lips
				asset = pickAsset(s, BENCHES) or pickAsset(s, { LOW_WALL })
			else
				asset = pickAsset(s, MASSES)
			end
			assert(asset, "no ridge asset fits " .. tostring(s.Size))
			placeRidge(s, asset, name .. "_" .. asset)
		end
	end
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
		ART.place(PASS, KIT, "Ledge_Spit_" .. n, part, { name = "Ledge_Spit_" .. n, turn = turn })
		pace()
	end
end

local function dressReturns()
	for i, part in ART.greybox("Ledge_Return_") do
		ART.place(PASS, KIT, "Ledge_Return", part, { name = "Ledge_Return_" .. i })
		pace()
	end
end

----------------------------------------------------------------------
-- The court's edge: the kit's timber kerb and concrete edge, segment by segment
----------------------------------------------------------------------
local function dressRim(folder: Folder)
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
				piece.CFrame = to * CFrame.new(0, -0.02 * (i % 2), 0) * rel
				piece.Size = V3(piece.Size.X, piece.Size.Y, len)
				piece.Name = "Rim_" .. partName .. "_" .. i
				piece.Parent = folder
				pace()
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
				local size = V3(2 * out * math.tan(step / 2) + UNDER_OVERLAP, tier.top - bottom, tier.thick)
				local pos = center + radial * (out - tier.thick / 2) + V3(0, (tier.top + bottom) / 2, 0)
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
local total = 0
local report = ART.dress(PASS, function(folder)
	local wedges = ART.greybox("Floor_Wedge")
	measureOutline(wedges)
	for _, w in wedges do
		ART.skin(PASS, w, "GymRunoff")
	end
	-- one disc over the wedges, under the boards: hides their hairline seams
	local nearest = math.huge
	for i = 0, OUTLINE_STEPS - 1 do
		nearest = math.min(nearest, outline[i])
	end
	local d = (nearest - SHEET_INSET) * 2
	prim(folder, "GymRunoff", V3(INLAY_THICK, d, d), CFrame.new(center.X, floorTop + SHEET_TOP - INLAY_THICK / 2, center.Z) * CFrame.Angles(0, 0, math.rad(90)), "GroundSheet", { shape = "Cylinder", shadow = false })
	task.wait()
	dressBoards(folder)
	dressLines(folder)
	task.wait()
	dressRidge()
	task.wait()
	dressStones(folder)
	dressSpit()
	dressReturns()
	ART.adopt(PASS, KIT, "Overhang_Slab", ART.greybox("Gate_OverhangSlab")[1])
	task.wait()
	dressUnderside(folder)
	task.wait()
	dressRim(folder)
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
	table.concat(assignments, "\n"),
	"still grey:\n" .. ART.undressed(),
}, "\n")
