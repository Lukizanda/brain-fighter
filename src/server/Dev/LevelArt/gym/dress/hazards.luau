-- Gym dress pass: hazards. The three fall pits under the school-gym boss island as
-- pits of giant sharpened pencils, points up (gym/README.md): pale and sharp still
-- means lethal. Takes the place of dress/hazards.luau (bone fangs in a jaw of crags).
-- The greybox shelf (top at -40) is hidden and the pencils stand on an art floor far
-- below it, so their heights can differ; the shelf still collides and the kill volume
-- on it kills at -30, above which no pencil reaches. Broken slab edge with steel joist
-- ends round the sides and far end, broken piers up to the hall's underside inboard.
-- Needs greybox/hazards.luau and gym/dress/hall.luau to have run first. Pencils are
-- kept clear of every other pass's art in the pits, so run it after those.
-- Run: return require(game.ServerStorage.LevelArtRun:Clone())("gym/dress/hazards.luau")
-- Check: gym/clip_check.luau (it skips Concrete, so this file checks that itself).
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

local HARD_TOP = -12 -- nothing rises above this
local TIP_CAP = -30.05 -- no pencil bounding box above this (the kill volume's top is -30)
local FLOOR_H = -57.5 -- top of the art floor the pencils stand on
local FLOOR_THICK = 3

-- Standing pencils: shaft 1, collar 1, cone 4, graphite point 4
local PENCILS = { Stones = 40, Spit = 40, Overhang = 30 }
local PENCILS_FALLBACK = 30
local PENCIL_W = { 2.8, 4.2 }
local SHAFT_MIN = 6
local SHAFT_MAX = 22
local SHAFT_EDGE = 8 -- shaft length far from the focus, before jitter
local SHAFT_JITTER = 3.5
local PENCIL_SINK = 0.4
local PENCIL_LEAN = { 0.5, 6 } -- degrees
local CONE_PER_WIDTH = 1.25 -- cone height over shaft width
local CONE_INSET = 0.94 -- cone base over shaft width, so the collar's rim shows
local CONE_EMBED = 0.04
local COLLAR_H = 0.9
local COLLAR_PROUD = 0.4
local POINT_SHARE = 0.38 -- share of the cone's height that is graphite
local POINT_COVER = 1.14 -- the graphite pyramid over the pale tip
local SHAFT_ROLES = { "GymWainscot", "GymVinyl" }
local TONE = 0.03
local GAP = 0.3 -- kept between a pencil and anything else
local CLUMP_SIZE = 5 -- pencils per clump, on average
local CLUMP_APART = 13 -- clump centres, at least
local CLUMP_RADIUS = 6
local CLUMP_GROW = 0.04 -- the radius widens by this per failed try
local TRIES = 400
local PENCIL_FROM = 13 -- the inner piers take the space before this
local PENCIL_EDGE_T = 8 -- centres stay this far inside the sides
local PENCIL_EDGE_U = 8 -- and the far end
local LEDGE_PREFIXES = { "Ledge_", "Gate_OverhangSlab" }

-- One fallen pencil a pit, lying flat
local FALLEN = 1
local FALLEN_LEN = { 13, 18 }
local FALLEN_W = { 2.6, 3.2 }
local FALLEN_CONE = 1.5 -- cone length over width
local FALLEN_EMBED = 0.08

-- Broken slab edge: chunks along the two sides and the far end
local EDGE_FROM = 13
local EDGE_LEN = { 13, 21 }
local EDGE_STEP = 0.92
local EDGE_NOTCH_CHANCE = 0.45 -- a break between two chunks, to see in through
local EDGE_NOTCH = { 3, 7 }
local EDGE_THICK = { 4, 6.5 }
-- Mostly low stubs, so the pencils show from outside; a few tall shards stay.
local EDGE_TALL = { -32, -20 } -- apex of a standing shard
local EDGE_STUB = { -51, -43 } -- apex of a stub
local EDGE_TALL_CHANCE = 0.3 -- along the sides
local EDGE_TALL_CHANCE_FAR = 0.12
local EDGE_TALL_LEN = 0.6 -- a shard is narrower than a stub
local EDGE_CAP_H = { 2.5, 5.5 }
local EDGE_CAP_CHANCE = 0.6
local EDGE_CAP_EMBED = 0.3
local EDGE_BELOW = 2 -- chunks start this far under the art floor
local EDGE_OUT = 0.5
local EDGE_LEAN = { 0.8, 2.2 }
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
local PIER_SINK = 1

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

type Box = { cf: CFrame, size: Vector3 }

----------------------------------------------------------------------
-- One pit
----------------------------------------------------------------------
local function buildPit(
	parent: Folder,
	shelf: BasePart,
	seed: number,
	ledges: { BasePart },
	tiers: { BasePart },
	others: { BasePart },
	volumes: { BasePart }
): string
	local exit = shelf.Name:sub(#SHELF_PREFIX + 1)
	local pencils = PENCILS[exit] or PENCILS_FALLBACK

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
	local pencilParts: { BasePart } = {}
	-- What a pencil must keep out of: this pit's concrete and steel, other pencils.
	local solid: { Box } = {}

	-- Every unit is a Model directly under the pass folder: the clip checker's rule.
	local group: Model
	local function unit(name: string): Model
		group = Instance.new("Model")
		group.Name = name
		group.Parent = parent
		return group
	end

	local function prim(role: string, name: string, size: Vector3, cf: CFrame, shape: string?, color: Color3?): BasePart
		local part = ART.prim(group, {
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
		unit("Under_" .. exit)
		prim("GymConcreteDark", "Floor_Slab", V3(W, FLOOR_THICK, L), frame(P(0, L / 2, FLOOR_H - FLOOR_THICK / 2)))
		local top1 = FLOOR_H - FLOOR_THICK + UNDER_EMBED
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
	local gaps = {}
	local function piers()
		unit("Piers_" .. exit)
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
			local botH = FLOOR_H - PIER_SINK
			local role = if i % 2 == 0 then "GymConcreteDark" else "GymConcrete"
			-- No yaw on top of the shelf's own: the footprint is what was measured.
			prim(role, "Pier_" .. i, V3(width, top - botH, depth), frame(P(t, u, (top + botH) / 2)))
			table.insert(gaps, if lowest then string.format("%+.1f", lowest - top) else "open")
		end
	end

	local function steps()
		unit("Steps_" .. exit)
		for i, s in STEPS do
			local t, u, apex = s[1] * W, s[2], s[3]
			local width = STEP_W * W
			local blockTop = apex - STEP_CAP_H
			local botH = FLOOR_H - PIER_SINK
			local role = if i % 2 == 0 then "GymConcrete" else "GymConcreteDark"
			local yaw = math.rad(rr(-EDGE_YAW, EDGE_YAW))
			local cf = frame(P(t, u, (blockTop + botH) / 2)) * CFrame.Angles(0, yaw, 0)
			prim(role, "Step_" .. i, V3(width, blockTop - botH, STEP_DEPTH), cf)
			local capCf = frame(P(t, u, blockTop + STEP_CAP_H / 2 - EDGE_CAP_EMBED)) * CFrame.Angles(0, yaw, 0)
			prim(role, "Step_" .. i .. "_Cap", V3(width - 0.2, STEP_CAP_H, STEP_DEPTH - 0.2), capCf, "Wedge")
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
			unit("Edge_" .. exit .. "_" .. e.name)
			local tallChance = if e.name == "Far" then EDGE_TALL_CHANCE_FAR else EDGE_TALL_CHANCE
			local length = math.sqrt((e.tB - e.tA) ^ 2 + (e.uB - e.uA) ^ 2)
			local cursor, i = 0, 0
			local chunks = {}
			while cursor < length - 2 do
				-- the middle chunk of a side stands, to carry the joist end
				local tall = rng:NextNumber() < tallChance or (#chunks == 2 and e.name ~= "Far")
				local len = math.min(rr(EDGE_LEN[1], EDGE_LEN[2]) * (if tall then EDGE_TALL_LEN else 1), length)
				local mid = math.max(len / 2, math.min(cursor + len / 2, length - len / 2))
				local s = mid / length
				local t, u = e.tA + (e.tB - e.tA) * s, e.uA + (e.uB - e.uA) * s
				local thick = rr(EDGE_THICK[1], EDGE_THICK[2])
				local apex = if tall then rr(EDGE_TALL[1], EDGE_TALL[2]) else rr(EDGE_STUB[1], EDGE_STUB[2])
				local capped = rng:NextNumber() < EDGE_CAP_CHANCE
				local capH = if capped then rr(EDGE_CAP_H[1], EDGE_CAP_H[2]) else 0
				local blockTop = apex - capH
				local botH = FLOOR_H - EDGE_BELOW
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
				cursor += if rng:NextNumber() < EDGE_NOTCH_CHANCE then len + rr(EDGE_NOTCH[1], EDGE_NOTCH[2]) else len * EDGE_STEP
			end
			-- out of the tallest chunk on this edge
			local c = chunks[1]
			for _, other in chunks do
				if other.blockTop > c.blockTop then
					c = other
				end
			end
			joistEnd("Joist_" .. e.name, P(c.t, c.u, 0), e.inward, c.thick, c.blockTop - JOIST_UNDER_TOP)
		end
	end

	------------------------------------------------------------------
	-- Pencils
	------------------------------------------------------------------
	local function hits(box: Box): boolean
		local size = box.size + V3(GAP, GAP, GAP)
		local reach = size.Magnitude / 2
		for _, s in solid do
			if (s.cf.Position - box.cf.Position).Magnitude < reach + s.size.Magnitude / 2 and overlaps(box.cf, size, s.cf, s.size) then
				return true
			end
		end
		return false
	end

	local function clear(boxes: { Box }): boolean
		for _, box in boxes do
			if hits(box) then
				return false
			end
		end
		return true
	end

	-- Cone and point, standing on `base` (its up vector is the way they point).
	local function sharpened(name: string, base: CFrame, w: number, h: number)
		local color = ART.shade("Fang", rr(-TONE, TONE))
		local first = #made + 1
		pyramid("Fang", name .. "_Cone", base, w, h, color)
		local tipH = h * POINT_SHARE
		pyramid(
			"GymSteel",
			name .. "_Point",
			base * CFrame.new(0, h - tipH, 0),
			w * POINT_SHARE * POINT_COVER,
			tipH * POINT_COVER,
			ART.PAL.GymSteel[2]
		)
		for i = first, #made do
			made[i].CastShadow = false
		end
	end

	-- Where the pencils are tallest: under the ledges that hang over this shelf,
	-- or the shelf's middle if none does.
	local function focusPoint(): Vector2
		local sum, n = Vector2.zero, 0
		for _, ledge in ledges do
			local d = ledge.Position - shelf.Position
			local t, u = d:Dot(tangent), d:Dot(radial) + L / 2
			if math.abs(t) < W / 2 and u > PENCIL_FROM and u < L then
				sum += Vector2.new(t, u)
				n += 1
			end
		end
		local middle = Vector2.new(0, (PENCIL_FROM + L) / 2)
		if n == 0 then
			return middle
		end
		-- halfway between the ledges' middle and the shelf's
		return (sum / n + middle) / 2
	end

	local tMin, tMax = -W / 2 + PENCIL_EDGE_T, W / 2 - PENCIL_EDGE_T
	local uMin, uMax = PENCIL_FROM, L - PENCIL_EDGE_U

	local function clumpCentres(focus: Vector2): { Vector2 }
		local centres = { Vector2.new(math.clamp(focus.X, tMin, tMax), math.clamp(focus.Y, uMin, uMax)) }
		local wanted = math.ceil(pencils / CLUMP_SIZE)
		while #centres < wanted do
			-- the candidate farthest from the clumps already there
			local best, bestRoom = centres[1], -math.huge
			for _ = 1, TRIES do
				local p = Vector2.new(rr(tMin, tMax), rr(uMin, uMax))
				local room = math.huge
				for _, c in centres do
					room = math.min(room, (p - c).Magnitude)
				end
				if room > bestRoom then
					best, bestRoom = p, room
				end
				if room >= CLUMP_APART then
					break
				end
			end
			table.insert(centres, best)
		end
		return centres
	end

	local function standing(index: number, centre: Vector2, focus: Vector2, far: number): boolean
		local w = rr(PENCIL_W[1], PENCIL_W[2])
		local coneH = w * CONE_PER_WIDTH
		local cw = w * CONE_INSET
		for try = 1, TRIES do
			local reach = CLUMP_RADIUS * (1 + try * CLUMP_GROW)
			local a, r = rr(0, math.pi * 2), math.sqrt(rr(0, 1)) * reach
			local p = centre + Vector2.new(math.cos(a), math.sin(a)) * r
			if p.X < tMin or p.X > tMax or p.Y < uMin or p.Y > uMax then
				continue
			end
			local near = 1 - math.clamp((p - focus).Magnitude / far, 0, 1)
			local shaftH = math.clamp(SHAFT_EDGE + (SHAFT_MAX - SHAFT_EDGE) * near ^ 1.5 + rr(-SHAFT_JITTER, SHAFT_JITTER), SHAFT_MIN, SHAFT_MAX)
			local azimuth = rr(0, math.pi * 2)
			local axis = CFrame.new(P(p.X, p.Y, FLOOR_H - PENCIL_SINK))
				* CFrame.Angles(0, azimuth, 0)
				* CFrame.Angles(math.rad(rr(PENCIL_LEAN[1], PENCIL_LEAN[2])), 0, 0)
				* CFrame.Angles(0, rr(0, math.pi / 2) - azimuth, 0)
			local boxes: { Box } = {
				{ cf = axis * CFrame.new(0, shaftH / 2, 0), size = V3(w, shaftH, w) },
				{ cf = axis * CFrame.new(0, shaftH, 0), size = V3(w + COLLAR_PROUD, COLLAR_H, w + COLLAR_PROUD) },
				{ cf = axis * CFrame.new(0, shaftH + COLLAR_H / 2 + coneH / 2, 0), size = V3(cw, coneH, cw) },
			}
			if not clear(boxes) then
				continue
			end
			local role = SHAFT_ROLES[rng:NextInteger(1, #SHAFT_ROLES)]
			local name = "Pencil_" .. exit .. "_" .. index
			local model = unit(name)
			local first = #made + 1
			prim(role, "Shaft", boxes[1].size, boxes[1].cf)
			local collar = prim("FangDark", "Collar", boxes[2].size, boxes[2].cf)
			collar.CastShadow = false
			sharpened(name, axis * CFrame.new(0, shaftH + COLLAR_H / 2 - CONE_EMBED, 0), cw, coneH)

			-- the whole pencil comes down together if any box pokes above the cap
			local top = -math.huge
			for i = first, #made do
				top = math.max(top, topOf(made[i]))
			end
			if top > TIP_CAP then
				model:PivotTo(model:GetPivot() - V3(0, top - TIP_CAP, 0))
				top = TIP_CAP
			end
			highestTip = math.max(highestTip, top)
			for i = first, #made do
				table.insert(pencilParts, made[i])
			end
			for _, box in boxes do
				table.insert(solid, box)
			end
			return true
		end
		return false
	end

	-- A lying pencil: shaft, collar, cone, point.
	local function fallen(index: number)
		local w = rr(FALLEN_W[1], FALLEN_W[2])
		local len = rr(FALLEN_LEN[1], FALLEN_LEN[2])
		local coneLen = w * FALLEN_CONE
		local half = len / 2
		for _ = 1, TRIES do
			local a = rr(0, math.pi * 2)
			local d3 = tangent * math.cos(a) + radial * math.sin(a)
			local t, u = rr(tMin, tMax), rr(uMin, uMax)
			local c = P(t, u, FLOOR_H + w / 2 - FALLEN_EMBED)
			local inside = true
			for _, s in { -1, 1 } do
				local e = Vector2.new(t + math.cos(a) * half * s, u + math.sin(a) * half * s)
				inside = inside and e.X > tMin and e.X < tMax and e.Y > uMin and e.Y < uMax
			end
			local side = d3:Cross(up).Unit
			-- the pencil's axis is the frame's up vector
			local function axisCf(along: number): CFrame
				return CFrame.fromMatrix(c + d3 * along, side, d3)
			end
			local box = { cf = axisCf(0), size = V3(w + COLLAR_PROUD, len, w) }
			if not inside or hits(box) then
				continue
			end
			local name = "Pencil_" .. exit .. "_" .. index
			unit(name)
			local first = #made + 1
			local shaftLen = len - coneLen
			local role = SHAFT_ROLES[rng:NextInteger(1, #SHAFT_ROLES)]
			prim(role, "Shaft", V3(w, shaftLen, w), axisCf(-half + shaftLen / 2))
			prim("FangDark", "Collar", V3(w + COLLAR_PROUD, COLLAR_H, w + COLLAR_PROUD), axisCf(-half + shaftLen))
			sharpened(name, axisCf(-half + shaftLen + COLLAR_H / 2 - CONE_EMBED), w * CONE_INSET, coneLen - COLLAR_H / 2)
			for i = first, #made do
				table.insert(pencilParts, made[i])
			end
			table.insert(solid, box)
			return
		end
		error(exit .. ": no room for a fallen pencil")
	end

	underside()
	piers()
	steps()
	edge()
	-- Not the floor and what hangs under it: the pencils stand in the floor.
	local under = parent:FindFirstChild("Under_" .. exit) :: Model
	for _, part in made do
		if part:IsDescendantOf(under) then
			continue
		end
		table.insert(solid, { cf = part.CFrame, size = part.Size })
	end
	-- Other passes' art that reaches into the pit (the hall's pipes and steel).
	local reach = Vector2.new(W, L).Magnitude / 2 + 20
	for _, part in others do
		local d = part.Position - shelf.Position
		if V3(d.X, 0, d.Z).Magnitude < reach + part.Size.Magnitude / 2 and topOf(part) > FLOOR_H - 4 then
			table.insert(solid, { cf = part.CFrame, size = part.Size })
		end
	end
	local fixed = table.clone(solid)

	local focus = focusPoint()
	local far = 0
	for _, t in { tMin, tMax } do
		for _, u in { uMin, uMax } do
			far = math.max(far, (Vector2.new(t, u) - focus).Magnitude)
		end
	end
	local centres = clumpCentres(focus)
	local built = 0
	for i = 1, pencils do
		if standing(i, centres[(i - 1) % #centres + 1], focus, far) then
			built += 1
		end
	end
	for i = 1, FALLEN do
		fallen(pencils + i)
	end

	-- The clip checker skips Concrete, so test the pencils against the fixed things here.
	local clips = 0
	for _, part in pencilParts do
		for _, s in fixed do
			if overlaps(part.CFrame, part.Size, s.cf, s.size) then
				clips += 1
				break
			end
		end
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
		"%s: %d parts (%d standing pencils, %d fallen), highest pencil tip %+.2f, highest part %+.2f, parts in Zone_/Key_ %d, pencil parts in concrete or other art %d, pier gaps to underside [%s] (negative = embedded)",
		exit,
		count,
		built,
		FALLEN,
		highestTip,
		highest,
		inVolume,
		clips,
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

	local ledges: { BasePart } = {}
	for _, prefix in LEDGE_PREFIXES do
		for _, p in ART.greybox(prefix) do
			table.insert(ledges, p)
		end
	end
	local others: { BasePart } = {}
	for _, d in root:GetDescendants() do
		if d:IsA("BasePart") and d.Transparency < 1 and not d:IsDescendantOf(folder) then
			table.insert(others, d)
		end
	end
	local volumes: { BasePart } = {}
	for _, prefix in { "Zone_", "Key_" } do
		for _, p in ART.greybox(prefix) do
			table.insert(volumes, p)
		end
	end

	for i, shelf in shelves do
		ART.hide(PASS, shelf)
		local exit = shelf.Name:sub(#SHELF_PREFIX + 1)
		table.insert(lines, buildPit(folder, shelf, SEEDS[exit] or (SEED_FALLBACK + i), ledges, tiers, others, volumes))
		task.wait()
	end
	for _, d in folder:GetDescendants() do
		if d:IsA("BasePart") then
			total += 1
		end
	end
end)

return report .. "\n" .. table.concat(lines, "\n") .. "\ntotal parts " .. total
