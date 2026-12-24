-- Gym dress pass: hazards. The three fall pits under the school-gym boss island as
-- pits of giant sharpened pencils, points up (gym/README.md): pale and sharp still
-- means lethal. Takes the place of dress/hazards.luau (bone fangs in a jaw of crags).
-- Shelf skinned dark concrete, broken slab edge with steel joist ends round the sides
-- and far end, broken piers stepping up to the hall's underside on the inner end.
-- Needs greybox/hazards.luau (Pit_Floor_<Exit>) and gym/dress/hall.luau (the piers
-- are measured against its underside) to have run first.
-- Run: return require(game.ServerStorage.LevelArtRun:Clone())("gym/dress/hazards.luau")
-- Deterministic: every random draw comes from a seeded Random, in a fixed order.
-- Heights below are studs above the island's floor top.
local ART = require(game.ServerStorage.LevelArtPrelude:Clone())

local PASS = "Gym_Hazards"
local OLD_PASS = "Dress_Hazards"
local HALL_PASS = "Gym_Hall"
local SHELF_PREFIX = "Pit_Floor_"
local V3 = Vector3.new

----------------------------------------------------------------------
-- Constants
----------------------------------------------------------------------
local SEEDS = { Stones = 8301, Spit = 8302, Overhang = 8303 }
local SEED_FALLBACK = 8399
local PACE_EVERY = 60

-- Parts per pit; the old pass had 555 in all.
local BUDGETS = { Stones = 205, Spit = 197, Overhang = 152 }
local BUDGET_FALLBACK = 150

local HARD_TOP = -12 -- nothing rises above this
local TIP_CAP = -30.05 -- no pencil bounding box above this (the kill volume's top is -30)

-- Standing pencils
local PENCIL_PARTS = 7 -- shaft 1, cone 4, point 2
local PENCIL_W = { 4, 6.2 }
local PENCIL_H = { 8, 9.6 }
local PENCIL_H_LEDGE = { 9, 9.9 }
local PENCIL_SINK = 0.5
local PENCIL_LEAN = { 1, 8 } -- degrees
local CONE_PER_WIDTH = 0.95 -- cone height over shaft width
local CONE_MAX_SHARE = 0.55 -- cone's largest share of the pencil
local CONE_INSET = 0.96 -- cone base over shaft width, so the shaft's rim shows
local CONE_EMBED = 0.04
local POINT_SHARE = 0.26 -- share of the cone's height that is graphite
local POINT_COVER_W = 1.18 -- the graphite tent over the pale tip's width
local POINT_COVER_H = 1.1
local SHAFT_ROLES = { { "GymWainscot", 0.45 }, { "GymVinyl", 0.4 }, { "GymMatDark", 0.15 } }
local TONE = 0.03
local CANDIDATES = 40 -- tries per pencil; the roomiest wins
local UNDER_LEDGE_BONUS = 1.35
local INNER_U = 24 -- pencils nearer the inner end than this are hidden under the island
local INNER_PENALTY = 0.65
local PENCIL_FROM = 13 -- the inner piers take the space before this
local PENCIL_EDGE_T = 10.5 -- centres stay this far inside the sides
local PENCIL_EDGE_U = 10.5 -- and the far end
local LEDGE_MARGIN = 2
local LEDGE_PREFIXES = { "Ledge_", "Gate_OverhangSlab" }

-- Fallen pencils, lying flat
local FALLEN = 2
local FALLEN_LEN = { 13, 18 }
local FALLEN_W = { 2.6, 3.2 }
local FALLEN_CONE = 1.5 -- cone length over width
local FALLEN_EMBED = 0.08
local FERRULE_LEN = 1.3

-- Broken slab edge: chunks along the two sides and the far end
local EDGE_FROM = 13
local EDGE_LEN = { 14, 23 }
local EDGE_STEP = 0.92
local EDGE_THICK = { 4, 6.5 }
local EDGE_TOP = { -22, -14 } -- apex
local EDGE_CAP_H = { 2.5, 5.5 }
local EDGE_CAP_CHANCE = 0.6
local EDGE_CAP_EMBED = 0.3
local EDGE_BELOW = 8
local EDGE_OUT = 0.5
local EDGE_LEAN = { 1.5, 4 }
local EDGE_YAW = 6
local EDGE_ROLL = 3.5
local EDGE_DARK_EVERY = 3

-- Steel joist ends poking out of one chunk on each edge
local JOIST_LEN = 9
local JOIST_PROUD = 4.5
local JOIST_DEPTH = 3
local JOIST_FLANGE_W = 2.4
local JOIST_PLATE = 0.55
local JOIST_WEB = 0.7
local JOIST_UNDER_TOP = 3.5 -- its axis this far under the chunk's block top
local JOIST_DROOP = { 4, 11 }

-- Inner end: piers up into the hall's underside (t as a fraction of the shelf width)
local PIERS = { -0.37, -0.125, 0.125, 0.37 }
local PIER_U = 5
local PIER_DEPTH = { 8.5, 10.5 }
local PIER_W = { 0.21, 0.235 }
local PIER_EMBED = 0.8 -- into the lowest underside surface above it
local PIER_TOP_MAX = -12.2
local PIER_SAMPLES = 5
local PIER_SINK = 3

-- Lower broken chunks stepping down from the piers: { t fraction, u, apex }
local STEPS = { { -0.24, 14.5, -23.5 }, { 0.22, 13.5, -26.5 }, { 0.01, 18, -31.5 } }
local STEP_W = 0.2
local STEP_DEPTH = 7
local STEP_CAP_H = 2.5

-- Under the shelf: two concrete tiers and two steel beams
local UNDER_EMBED = 0.4
local UNDER_1 = { width = 0.86, depth = 0.8, thick = 6 }
local UNDER_2 = { width = 0.55, depth = 0.5, thick = 8 }
local UNDER_BEAMS = { 0.3, 0.72 }
local UNDER_BEAM = 2.2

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

local function flat(v: Vector3): Vector3
	return V3(v.X, 0, v.Z).Unit
end

local function flatDist(p: Vector3): number
	return V3(p.X - center.X, 0, p.Z - center.Z).Magnitude
end

local function halfExtent(part: BasePart, axis: string): number
	local cf, s = part.CFrame, part.Size
	return (
		math.abs((cf.RightVector :: any)[axis]) * s.X
		+ math.abs((cf.UpVector :: any)[axis]) * s.Y
		+ math.abs((cf.LookVector :: any)[axis]) * s.Z
	) / 2
end

local function topOf(part: BasePart): number
	return part.Position.Y + halfExtent(part, "Y") - floorTop
end

-- Lowest surface of the hall's underside tiers on the vertical line through (x, z),
-- as a height over the floor; nil where no tier is overhead.
local function undersideAt(tiers: { BasePart }, x: number, z: number): number?
	local lowest: number?
	local from = V3(x, floorTop, z)
	for _, p in tiers do
		local o = p.CFrame:PointToObjectSpace(from)
		local dir = p.CFrame:VectorToObjectSpace(Vector3.yAxis)
		local tmin, tmax, hit = -1000, 1000, true
		for _, axis in { "X", "Y", "Z" } do
			local h = (p.Size :: any)[axis] / 2
			local oa, da = (o :: any)[axis], (dir :: any)[axis]
			if math.abs(da) < 1e-6 then
				if math.abs(oa) > h then
					hit = false
					break
				end
			else
				local t1, t2 = (-h - oa) / da, (h - oa) / da
				if t1 > t2 then
					t1, t2 = t2, t1
				end
				tmin, tmax = math.max(tmin, t1), math.min(tmax, t2)
				if tmin > tmax then
					hit = false
					break
				end
			end
		end
		if hit and (not lowest or tmin < lowest) then
			lowest = tmin
		end
	end
	return lowest
end

-- Whether two boxes intersect (separating axes).
local function overlaps(acf: CFrame, asize: Vector3, bcf: CFrame, bsize: Vector3): boolean
	local a = { acf.XVector, acf.YVector, acf.ZVector }
	local b = { bcf.XVector, bcf.YVector, bcf.ZVector }
	local axes = { a[1], a[2], a[3], b[1], b[2], b[3] }
	for _, u in a do
		for _, v in b do
			local n = u:Cross(v)
			if n.Magnitude > 1e-4 then
				table.insert(axes, n.Unit)
			end
		end
	end
	local d = bcf.Position - acf.Position
	for _, n in axes do
		local ra = (math.abs(a[1]:Dot(n)) * asize.X + math.abs(a[2]:Dot(n)) * asize.Y + math.abs(a[3]:Dot(n)) * asize.Z) / 2
		local rb = (math.abs(b[1]:Dot(n)) * bsize.X + math.abs(b[2]:Dot(n)) * bsize.Y + math.abs(b[3]:Dot(n)) * bsize.Z) / 2
		if math.abs(d:Dot(n)) >= ra + rb then
			return false
		end
	end
	return true
end

type LedgeBox = { x: number, z: number, hx: number, hz: number }
-- A thing on the shelf a pencil must keep off: a segment (t, u) with a radius.
type Keep = { a: Vector2, b: Vector2, r: number }

local function distToKeep(p: Vector2, k: Keep): number
	local ab = k.b - k.a
	local len2 = ab:Dot(ab)
	local s = if len2 > 0 then math.clamp((p - k.a):Dot(ab) / len2, 0, 1) else 0
	return (p - (k.a + ab * s)).Magnitude - k.r
end

----------------------------------------------------------------------
-- One pit
----------------------------------------------------------------------
local function buildPit(
	parent: Folder,
	shelf: BasePart,
	seed: number,
	ledges: { LedgeBox },
	tiers: { BasePart },
	volumes: { BasePart }
): string
	local exit = shelf.Name:sub(#SHELF_PREFIX + 1)
	local folder = Instance.new("Folder")
	folder.Name = "Pit_" .. exit
	folder.Parent = parent
	local budget = BUDGETS[exit] or BUDGET_FALLBACK

	local rng = Random.new(seed)
	local function rr(a: number, b: number): number
		return rng:NextNumber(math.min(a, b), math.max(a, b))
	end

	-- The shelf's frame. u runs outward along the radial, t across.
	local W, L = shelf.Size.X, shelf.Size.Z
	local look = flat(shelf.CFrame.LookVector)
	local endA = shelf.Position + look * (L / 2)
	local endB = shelf.Position - look * (L / 2)
	local radial = if flatDist(endA) > flatDist(endB) then look else -look
	local up = Vector3.yAxis
	local tangent = flat(up:Cross(radial))
	local shelfTopH = shelf.Position.Y + shelf.Size.Y / 2 - floorTop
	local shelfBottomH = shelfTopH - shelf.Size.Y

	local function P(t: number, u: number, h: number): Vector3
		return V3(shelf.Position.X, floorTop + h, shelf.Position.Z) + tangent * t + radial * (u - L / 2)
	end
	local function frame(pos: Vector3): CFrame
		return CFrame.fromMatrix(pos, tangent, up)
	end

	local count = 0
	local highest, highestTip = -math.huge, -math.huge
	local made: { BasePart } = {}

	local function prim(role: string, name: string, size: Vector3, cf: CFrame, shape: string?, color: Color3?): BasePart
		local part = ART.prim(folder, {
			role = role,
			name = name,
			size = size,
			cf = cf,
			shape = shape,
			color = color or ART.shade(role, rr(-TONE, TONE)),
		})
		count += 1
		table.insert(made, part)
		pace()
		return part
	end

	-- A square pyramid standing on `base` (its up vector is the way it points):
	-- four corner wedges, each with its apex (local +X, -Z) on the axis.
	local function pyramid(role: string, name: string, base: CFrame, w: number, h: number, color: Color3)
		for k = 0, 3 do
			local cf = base * CFrame.Angles(0, k * math.pi / 2, 0) * CFrame.new(-w / 4, h / 2, w / 4)
			prim(role, name .. "_" .. (k + 1), V3(w / 2, h, w / 2), cf, "CornerWedge", color)
		end
	end

	------------------------------------------------------------------
	-- Under the shelf
	------------------------------------------------------------------
	local function underside()
		local top1 = shelfBottomH + UNDER_EMBED
		local bottom1 = top1 - UNDER_1.thick
		prim("GymConcrete", "Under_Tier1", V3(W * UNDER_1.width, UNDER_1.thick, L * UNDER_1.depth), frame(P(0, L / 2, (top1 + bottom1) / 2)))
		local top2 = bottom1 + UNDER_EMBED
		prim("GymConcreteDark", "Under_Tier2", V3(W * UNDER_2.width, UNDER_2.thick, L * UNDER_2.depth), frame(P(0, L / 2, top2 - UNDER_2.thick / 2)))
		for i, f in UNDER_BEAMS do
			prim("GymSteel", "Under_Beam_" .. i, V3(W * 0.97, UNDER_BEAM, UNDER_BEAM), frame(P(0, L * f, bottom1 - UNDER_BEAM / 2 + UNDER_EMBED)))
		end
	end

	------------------------------------------------------------------
	-- Inner end: broken piers up to the island's underside
	------------------------------------------------------------------
	local keeps: { Keep } = {}
	local gaps = {}
	local function piers()
		for i, f in PIERS do
			local width = W * rr(PIER_W[1], PIER_W[2])
			local depth = rr(PIER_DEPTH[1], PIER_DEPTH[2])
			local t, u = f * W, math.max(PIER_U, depth / 2 + 0.3)
			local lowest: number?
			for a = 0, PIER_SAMPLES - 1 do
				for b = 0, PIER_SAMPLES - 1 do
					local st = t + (a / (PIER_SAMPLES - 1) - 0.5) * width
					local su = u + (b / (PIER_SAMPLES - 1) - 0.5) * depth
					local p = P(st, su, 0)
					local h = undersideAt(tiers, p.X, p.Z)
					if h and (not lowest or h < lowest) then
						lowest = h
					end
				end
			end
			local top = if lowest then math.min(lowest + PIER_EMBED, PIER_TOP_MAX) else PIER_TOP_MAX
			local botH = shelfTopH - PIER_SINK
			local role = if i % 2 == 0 then "GymConcreteDark" else "GymConcrete"
			-- No yaw on top of the shelf's own: the footprint is what was measured.
			prim(role, "Pier_" .. i, V3(width, top - botH, depth), frame(P(t, u, (top + botH) / 2)))
			table.insert(gaps, if lowest then string.format("%+.1f", lowest - top) else "open")
		end
	end

	local function steps()
		for i, s in STEPS do
			local t, u, apex = s[1] * W, s[2], s[3]
			local width = STEP_W * W
			local blockTop = apex - STEP_CAP_H
			local botH = shelfTopH - PIER_SINK
			local role = if i % 2 == 0 then "GymConcrete" else "GymConcreteDark"
			local yaw = math.rad(rr(-EDGE_YAW, EDGE_YAW))
			local cf = frame(P(t, u, (blockTop + botH) / 2)) * CFrame.Angles(0, yaw, 0)
			prim(role, "Step_" .. i, V3(width, blockTop - botH, STEP_DEPTH), cf)
			local capCf = frame(P(t, u, blockTop + STEP_CAP_H / 2 - EDGE_CAP_EMBED)) * CFrame.Angles(0, yaw, 0)
			prim(role, "Step_" .. i .. "_Cap", V3(width - 0.2, STEP_CAP_H, STEP_DEPTH - 0.2), capCf, "Wedge")
			table.insert(keeps, {
				a = Vector2.new(t - width / 2, u),
				b = Vector2.new(t + width / 2, u),
				r = STEP_DEPTH / 2,
			})
		end
	end

	------------------------------------------------------------------
	-- Broken slab edge and joist ends
	------------------------------------------------------------------
	local function joistEnd(name: string, at: Vector3, inward: Vector3, thick: number, h: number)
		-- local Z points into the pit; a positive turn about X tips the end down
		local back = at + inward * (thick / 2 + JOIST_PROUD - JOIST_LEN / 2)
		local cf = CFrame.fromMatrix(V3(back.X, floorTop + h, back.Z), up:Cross(inward), up)
			* CFrame.Angles(math.rad(rr(JOIST_DROOP[1], JOIST_DROOP[2])), 0, 0)
		local color = ART.shade("GymSteel", rr(-TONE, TONE))
		prim("GymSteel", name .. "_Web", V3(JOIST_WEB, JOIST_DEPTH - JOIST_PLATE, JOIST_LEN), cf, nil, color)
		for _, side in { -1, 1 } do
			prim(
				"GymSteel",
				name .. (if side > 0 then "_Top" else "_Bottom"),
				V3(JOIST_FLANGE_W, JOIST_PLATE, JOIST_LEN - 0.1),
				cf * CFrame.new(0, side * (JOIST_DEPTH - JOIST_PLATE) / 2, 0),
				nil,
				color
			)
		end
	end

	local function edge()
		local edges = {
			{ name = "L", tA = -W / 2, uA = EDGE_FROM, tB = -W / 2, uB = L, inward = tangent },
			{ name = "R", tA = W / 2, uA = EDGE_FROM, tB = W / 2, uB = L, inward = -tangent },
			{ name = "Far", tA = -W / 2, uA = L, tB = W / 2, uB = L, inward = -radial },
		}
		local n = 0
		for _, e in edges do
			local length = math.sqrt((e.tB - e.tA) ^ 2 + (e.uB - e.uA) ^ 2)
			local cursor, i = 0, 0
			local chunks = {}
			while cursor < length - 2 do
				local len = math.min(rr(EDGE_LEN[1], EDGE_LEN[2]), length)
				local mid = math.max(len / 2, math.min(cursor + len / 2, length - len / 2))
				local s = mid / length
				local t, u = e.tA + (e.tB - e.tA) * s, e.uA + (e.uB - e.uA) * s
				local thick = rr(EDGE_THICK[1], EDGE_THICK[2])
				local apex = rr(EDGE_TOP[1], EDGE_TOP[2])
				local capped = rng:NextNumber() < EDGE_CAP_CHANCE
				local capH = if capped then rr(EDGE_CAP_H[1], EDGE_CAP_H[2]) else 0
				local blockTop = apex - capH
				local botH = shelfTopH - EDGE_BELOW
				local height = blockTop - botH
				local lean = math.rad(rr(EDGE_LEAN[1], EDGE_LEAN[2]))
				local inset = thick / 2 + (height / 2) * math.sin(lean) - EDGE_OUT
				local pos = P(t, u, (blockTop + botH) / 2) + e.inward * inset
				local along = up:Cross(e.inward)
				local upright = CFrame.fromMatrix(pos, along, up)
				local cf = upright
					* CFrame.Angles(0, math.rad(rr(-EDGE_YAW, EDGE_YAW)), 0)
					* CFrame.Angles(lean, 0, math.rad(rr(-EDGE_ROLL, EDGE_ROLL)))
				n += 1
				i += 1
				local role = if n % EDGE_DARK_EVERY == 0 then "GymConcreteDark" else "GymConcrete"
				local block = prim(role, string.format("Edge_%s_%d", e.name, i), V3(len, height, thick), cf)
				if capped then
					-- a slanted broken top, built upright then turned with the block
					local sign = if rng:NextNumber() < 0.5 then -1 else 1
					local capUpright = CFrame.new(pos.X, floorTop + blockTop + capH / 2 - EDGE_CAP_EMBED, pos.Z)
						* upright.Rotation
						* CFrame.Angles(0, sign * math.pi / 2, 0)
					local cap = prim(role, block.Name .. "_Cap", V3(thick - 0.15, capH, len - 0.3), capUpright, "Wedge", block.Color)
					cap.CFrame = cf * upright:Inverse() * cap.CFrame
					local over = topOf(cap) - HARD_TOP
					if over > 0 then
						cap.CFrame = cap.CFrame - V3(0, over, 0)
					end
				end
				table.insert(chunks, { t = t, u = u, thick = thick, blockTop = blockTop })
				cursor += len * EDGE_STEP
			end
			local c = chunks[math.ceil(#chunks / 2)]
			joistEnd("Joist_" .. e.name, P(c.t, c.u, 0), e.inward, c.thick, c.blockTop - JOIST_UNDER_TOP)
		end
	end

	------------------------------------------------------------------
	-- Pencils
	------------------------------------------------------------------
	local function underLedge(t: number, u: number): boolean
		local w = P(t, u, 0)
		for _, b in ledges do
			if math.abs(w.X - b.x) < b.hx + LEDGE_MARGIN and math.abs(w.Z - b.z) < b.hz + LEDGE_MARGIN then
				return true
			end
		end
		return false
	end

	-- The roomiest of CANDIDATES spots for something of radius `r`.
	local function findSpot(r: number): Vector2
		local best, bestScore = nil :: Vector2?, -math.huge
		for _ = 1, CANDIDATES do
			local p = Vector2.new(rr(-W / 2 + PENCIL_EDGE_T, W / 2 - PENCIL_EDGE_T), rr(PENCIL_FROM, L - PENCIL_EDGE_U))
			local room = math.huge
			for _, k in keeps do
				room = math.min(room, distToKeep(p, k) - r)
			end
			-- The sides count too, at half weight, so the field reaches them.
			local score = room
			if score > 0 then
				if underLedge(p.X, p.Y) then
					score *= UNDER_LEDGE_BONUS
				end
				if p.Y < INNER_U then
					score *= INNER_PENALTY
				end
			end
			if score > bestScore then
				best, bestScore = p, score
			end
		end
		return best :: Vector2
	end

	local function shaftRole(): string
		local roll, acc = rng:NextNumber(), 0
		for _, entry in SHAFT_ROLES do
			acc += entry[2] :: number
			if roll <= acc then
				return entry[1] :: string
			end
		end
		return SHAFT_ROLES[1][1] :: string
	end

	-- A lying pencil: shaft, ferrule, pale cone, graphite point.
	local function fallen(index: number)
		local w = rr(FALLEN_W[1], FALLEN_W[2])
		local len = rr(FALLEN_LEN[1], FALLEN_LEN[2])
		local coneLen = w * FALLEN_CONE
		local half = len / 2
		local mid, dir
		-- across-ish, so it reads as lying from the ledges
		local best = -math.huge
		for _ = 1, CANDIDATES do
			local a = rr(0, math.pi * 2)
			local d = Vector2.new(math.cos(a), math.sin(a))
			local p = Vector2.new(rr(-W / 2 + PENCIL_EDGE_T, W / 2 - PENCIL_EDGE_T), rr(INNER_U, L - PENCIL_EDGE_U))
			local room = math.huge
			for s = -1, 1, 0.25 do
				local q = p + d * (half * s)
				for _, k in keeps do
					room = math.min(room, distToKeep(q, k))
				end
				room = math.min(room, W / 2 - 7 - math.abs(q.X), L - 7 - q.Y, q.Y - PENCIL_FROM)
			end
			if room > best then
				best, mid, dir = room, p, d
			end
		end
		table.insert(keeps, { a = mid - dir * half, b = mid + dir * half, r = w / 2 })

		local d3 = tangent * dir.X + radial * dir.Y
		local side = d3:Cross(up).Unit
		local c = P(mid.X, mid.Y, shelfTopH + w / 2 - FALLEN_EMBED)
		-- the pencil's axis is the frame's up vector
		local function axisCf(along: number): CFrame
			return CFrame.fromMatrix(c + d3 * along, side, d3)
		end
		local role = shaftRole()
		local shaftLen = len - coneLen
		local name = "Fallen_" .. index
		prim(role, name .. "_Shaft", V3(w, shaftLen, w), axisCf(-half + shaftLen / 2))
		prim("GymSteelLight", name .. "_Ferrule", V3(w + 0.14, FERRULE_LEN, w + 0.14), axisCf(-half + FERRULE_LEN / 2 + 0.6))
		local baseAlong = -half + shaftLen - CONE_EMBED
		local cw = w * CONE_INSET
		pyramid("Fang", name .. "_Cone", axisCf(baseAlong), cw, coneLen, ART.shade("Fang", rr(-TONE, TONE)))
		local tipH = coneLen * POINT_SHARE
		local b = cw * POINT_SHARE * POINT_COVER_W
		local tipBase = axisCf(baseAlong + coneLen - tipH)
		local color = ART.PAL.GymSteel[2]
		for i, s in { -1, 1 } do
			local cf = tipBase * CFrame.new(0, tipH * POINT_COVER_H / 2, s * b / 4) * CFrame.Angles(0, if s < 0 then 0 else math.pi, 0)
			prim("GymSteel", name .. "_Point_" .. i, V3(b, tipH * POINT_COVER_H, b / 2), cf, "Wedge", color)
		end
	end

	local function standing(index: number)
		local w = rr(PENCIL_W[1], PENCIL_W[2])
		local spot = findSpot(w / 2)
		table.insert(keeps, { a = spot, b = spot, r = w / 2 })
		local range = if underLedge(spot.X, spot.Y) then PENCIL_H_LEDGE else PENCIL_H
		local h = rr(range[1], range[2])
		local coneH = math.min(w * CONE_PER_WIDTH, h * CONE_MAX_SHARE)
		local shaftH = h - coneH
		local foot = CFrame.new(P(spot.X, spot.Y, shelfTopH - PENCIL_SINK))
		local azimuth = rr(0, math.pi * 2)
		local axis = foot
			* CFrame.Angles(0, azimuth, 0)
			* CFrame.Angles(math.rad(rr(PENCIL_LEAN[1], PENCIL_LEAN[2])), 0, 0)
			* CFrame.Angles(0, rr(0, math.pi / 2) - azimuth, 0)
		local name = "Pencil_" .. index
		local first = #made + 1
		prim(shaftRole(), name .. "_Shaft", V3(w, shaftH, w), axis * CFrame.new(0, shaftH / 2, 0))
		local cw = w * CONE_INSET
		pyramid("Fang", name .. "_Cone", axis * CFrame.new(0, shaftH - CONE_EMBED, 0), cw, coneH, ART.shade("Fang", rr(-TONE, TONE)))
		local tipH = coneH * POINT_SHARE
		local b = cw * POINT_SHARE * POINT_COVER_W
		local tipBase = axis * CFrame.new(0, shaftH - CONE_EMBED + coneH - tipH, 0)
		local color = ART.PAL.GymSteel[2]
		for i, s in { -1, 1 } do
			local cf = tipBase * CFrame.new(0, tipH * POINT_COVER_H / 2, s * b / 4) * CFrame.Angles(0, if s < 0 then 0 else math.pi, 0)
			prim("GymSteel", name .. "_Point_" .. i, V3(b, tipH * POINT_COVER_H, b / 2), cf, "Wedge", color)
		end

		-- the whole pencil comes down together if any box pokes above the cap
		local top = -math.huge
		for i = first, #made do
			top = math.max(top, topOf(made[i]))
		end
		if top > TIP_CAP then
			for i = first, #made do
				made[i].CFrame = made[i].CFrame - V3(0, top - TIP_CAP, 0)
			end
			top = TIP_CAP
		end
		highestTip = math.max(highestTip, top)
	end

	underside()
	piers()
	steps()
	edge()
	for i = 1, FALLEN do
		fallen(i)
	end
	local standingCount = math.floor((budget - count) / PENCIL_PARTS)
	for i = 1, standingCount do
		standing(i)
	end

	local inVolume = 0
	for _, part in made do
		highest = math.max(highest, topOf(part))
		for _, v in volumes do
			if overlaps(part.CFrame, part.Size, v.CFrame, v.Size) then
				inVolume += 1
				break
			end
		end
	end

	return string.format(
		"%s: %d parts (%d standing pencils, %d fallen), highest pencil tip %+.2f, highest part %+.2f, parts in Zone_/Key_ %d, pier gaps to underside [%s] (negative = embedded)",
		exit,
		count,
		standingCount,
		FALLEN,
		highestTip,
		highest,
		inVolume,
		table.concat(gaps, " ")
	)
end

----------------------------------------------------------------------
-- Run
----------------------------------------------------------------------
local lines = {}
local total = 0
local report = ART.dress(PASS, function(folder)
	ART.undress(OLD_PASS)

	local shelves = ART.greybox("Pit_Floor")
	assert(#shelves > 0, "no Pit_Floor parts: run greybox/hazards.luau first")

	local root = workspace:FindFirstChild(ART.DRESS_ROOT_NAME)
	local hall = root and root:FindFirstChild(HALL_PASS)
	assert(hall, "run gym/dress/hall.luau first: the piers meet its underside")
	local tiers: { BasePart } = {}
	-- Descendants: the hall pass wraps its underside in a Model (2026-12-24).
	for _, d in hall:GetDescendants() do
		if d:IsA("BasePart") and d.Name:match("^Under_%d+_%d+$") then
			table.insert(tiers, d)
		end
	end
	assert(#tiers > 0, "no Under_ tiers in " .. HALL_PASS)

	local ledges: { LedgeBox } = {}
	for _, prefix in LEDGE_PREFIXES do
		for _, p in ART.greybox(prefix) do
			table.insert(ledges, { x = p.Position.X, z = p.Position.Z, hx = halfExtent(p, "X"), hz = halfExtent(p, "Z") })
		end
	end
	local volumes: { BasePart } = {}
	for _, prefix in { "Zone_", "Key_" } do
		for _, p in ART.greybox(prefix) do
			table.insert(volumes, p)
		end
	end

	for i, shelf in shelves do
		ART.skin(PASS, shelf, "GymConcreteDark")
		local exit = shelf.Name:sub(#SHELF_PREFIX + 1)
		table.insert(lines, buildPit(folder, shelf, SEEDS[exit] or (SEED_FALLBACK + i), ledges, tiers, volumes))
		task.wait()
	end
	for _, d in folder:GetDescendants() do
		if d:IsA("BasePart") then
			total += 1
		end
	end
end)

return report .. "\n" .. table.concat(lines, "\n") .. "\ntotal parts " .. total
