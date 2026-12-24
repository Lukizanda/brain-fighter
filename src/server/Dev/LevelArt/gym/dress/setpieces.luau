-- Gym dress pass: set pieces. Centre circle, spectators' gallery, equipment store
-- and its cladding, ready room, floor scatter, paper planes, rim floodlights and
-- the roof. Takes the place of dress/setpieces.luau. Run gym/kits/setpieces.luau
-- first; see ../../README.md.
local ART = require(game.ServerStorage.LevelArtPrelude:Clone())

local PASS = "Gym_SetPieces"
local KIT = "Kit_GymSet"
local SEED = 3611

local DAIS_BOX = Vector3.new(44, 1, 44) -- radius 22 exactly: Ground Slam's reach

-- Floor scatter (the rock pass's rules).
local SCATTER_MIN_RADIUS = 26
local SCATTER_MAX_RADIUS = 135
local SCATTER_CLUSTERS = 24
local SCATTER_CLUSTER_GAP = 20
local SCATTER_LANE_CLEAR = 9
local SCATTER_BLOCKER_MARGIN = 3.5
local SCATTER_TRIES = 6000
local SCATTER_LIFT = 0.05 -- over the floor top, so bases are not flush with the court boards
local FLOOR_TOLERANCE = 0.2

-- Paper planes: { asset, angle (deg from +X toward +Z), radius, height, yaw, bank }.
local PLANES = {
	{ "PaperPlane_A", 25, 250, 44, 35, 14 },
	{ "PaperPlane_A", 215, 260, 48, 160, -11 },
	{ "PaperPlane_B", 125, 230, 34, 250, 18 },
	{ "PaperPlane_B", 335, 235, 38, 305, -16 },
}

-- Floodlights take the rim crystal slots (same selection as the rock pass).
local CRYSTAL_SETS = 4
local CRYSTAL_MIN_SPACING = 90
local CRYSTAL_GATE_CLEAR = 40
local CRYSTAL_MIN_MASS_HEIGHT = 18
local CRYSTAL_MAX_ROLL = 8
local FLOOD_OUT = 1.7 -- box centre this far outside the mass face (head box embeds in it)
local FLOOD_BELOW_TOP = 2 -- box centre under the mass top: the tips end 3 over it

local CLADDING_BASE = 1.2 -- steel base height of a plain (unfittable) cladding box
local TRIM_STEP, TRIM_MAX = 0.25, 8 -- cutting a cladding box back out of a gameplay volume
local THREE_TIERS_OVER = 26 -- a tall rock takes two cladding tiers, three above this height
local TIER_INSET, TIER_SHIFT = 1, 0.4 -- the middle (or top) block sits in and off centre

-- Roof. Trusses run along world X, at these Z offsets from the island centre.
local ROOF_LINES = { -110, -66, -22, 22, 66, 110 }
local SPAN = 120
local TRUSS_TOP = 65.2 -- top of a post shaft, under its cap (the kit's TOP_Y + 1.2)
local POST_MIN_RIDGE = 12 -- a post needs a wall bay under it, not a bench row or low wall
local HANGER_FOOT = 48.2 -- foot of the bracket that ends a line with no post
local POST_INSET = 1 -- post centre this far in from the line's end
local END_SNAP = 8 -- a ridge segment this close to the collider ring carries the line end
local SEGMENT_SLACK = 0.6 -- a post this far past a segment's end still stands on it
local POST_VOLUME_CLEAR = 4
local POST_GATE_CLEAR = 20

local rad = math.rad
local rng = Random.new(SEED)
local log = {}

local function showcase(name: string): Model
	local folder = ART.root():FindFirstChild(KIT)
	local model = folder and folder:FindFirstChild(name)
	assert(model, "run gym/kits/setpieces.luau first: no " .. name)
	return model
end

local function group(parent: Instance, name: string): Folder
	local f = Instance.new("Folder")
	f.Name = name
	f.Parent = parent
	return f
end

-- Clone a showcase asset and put its GreyboxRef centre at `cf`.
local function drop(folder: Folder, assetName: string, cf: CFrame, name: string): Model
	local clone = showcase(assetName):Clone()
	clone.Name = name
	clone:PivotTo(cf)
	clone.Parent = folder
	return clone
end

local function flat(v: Vector3): Vector3
	return Vector3.new(v.X, 0, v.Z)
end

local function gateFlats(): { Vector3 }
	local gates = {}
	for _, prefix in { "Gate_Spit", "Gate_Stones", "Gate_Overhang", "Gate_CaveRidge" } do
		table.insert(gates, flat(ART.greybox(prefix)[1].Position))
	end
	return gates
end

-- Distance from a point to a part's box.
local function distToPart(p: Vector3, part: BasePart): number
	local l = part.CFrame:PointToObjectSpace(p)
	local h = part.Size / 2
	return (l - Vector3.new(math.clamp(l.X, -h.X, h.X), math.clamp(l.Y, -h.Y, h.Y), math.clamp(l.Z, -h.Z, h.Z))).Magnitude
end

local function volumes(): { BasePart }
	local found = {}
	for _, prefix in { "Zone_", "Hold_", "Key_" } do
		for _, p in ART.greybox(prefix) do
			table.insert(found, p)
		end
	end
	return found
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

-- A box cut back on one side face, as little as possible, until it is clear of
-- every Zone_ / Hold_ / Key_ volume. Returns the cf, size and studs cut.
local function clearOfVolumes(cf: CFrame, size: Vector3): (CFrame, Vector3, number)
	local list = volumes()
	local function clear(c: CFrame, s: Vector3): boolean
		for _, v in list do
			if overlaps(c, s, v.CFrame, v.Size) then
				return false
			end
		end
		return true
	end
	if clear(cf, size) then
		return cf, size, 0
	end
	for cut = TRIM_STEP, TRIM_MAX, TRIM_STEP do
		for _, axis in { Vector3.xAxis, -Vector3.xAxis, Vector3.zAxis, -Vector3.zAxis } do
			local s = size - Vector3.new(math.abs(axis.X), 0, math.abs(axis.Z)) * cut
			local c = cf * CFrame.new(-axis * cut / 2)
			if clear(c, s) then
				return c, s, cut
			end
		end
	end
	error("a cave cladding box cannot be cut clear of the gameplay volumes")
end

----------------------------------------------------------------------
-- Cave
----------------------------------------------------------------------
-- One rock: a single cladding block, a pile of two or three up a tall one, or a
-- plain box where the rock is too flat or thin for even one. Returns the number
-- of cladding blocks used.
local function cladRock(folder: Folder, rock: BasePart): number
	local cf, size, cut = clearOfVolumes(rock.CFrame, rock.Size)
	if cut > 0 then
		table.insert(log, string.format("cladding on a %s rock cut back %.2f to clear a volume", tostring(rock.Size), cut))
	end
	local unit = showcase("Cave_Cladding").PrimaryPart.Size
	local tiers = 1
	if size.Y / unit.Y > ART.FIT_MAX then
		tiers = if size.Y > THREE_TIERS_OVER then 3 else 2
	end
	local block = Vector3.new(size.X, size.Y / tiers, size.Z)
	local function fits(s: Vector3): boolean
		local scale = s / unit
		return math.min(scale.X, scale.Y, scale.Z) >= ART.FIT_MIN and math.max(scale.X, scale.Y, scale.Z) <= ART.FIT_MAX
	end

	if fits(block) then
		for i = 1, tiers do
			local inset = if i == 2 and fits(block - Vector3.new(TIER_INSET, 0, TIER_INSET)) then TIER_INSET else 0
			local shift = if inset > 0 then TIER_SHIFT else 0
			-- ART.place names the clone after the part; names repeat, which is fine.
			ART.place(PASS, KIT, "Cave_Cladding", rock, {
				at = cf * CFrame.new(shift, -size.Y / 2 + (i - 0.5) * block.Y, -shift),
				size = block - Vector3.new(inset, 0, inset),
				turn = if i % 2 == 0 then 90 else 0,
			}).Parent = folder
		end
		return tiers
	end

	ART.prim(folder, {
		role = "GymSteel",
		name = "PlainBase",
		size = Vector3.new(size.X, CLADDING_BASE, size.Z),
		cf = cf * CFrame.new(0, -size.Y / 2 + CLADDING_BASE / 2, 0),
	})
	ART.prim(folder, {
		role = "GymVinyl",
		name = "PlainBlock",
		size = Vector3.new(size.X, size.Y - CLADDING_BASE, size.Z),
		cf = cf * CFrame.new(0, CLADDING_BASE / 2, 0),
		color = ART.shade("GymVinyl", rng:NextNumber(-0.03, 0.03)),
	})
	ART.hide(PASS, rock)
	return 0
end

----------------------------------------------------------------------
-- Floor scatter: cones and beanbags cloned from Dressing_Floor. Its painted
-- lines are left out, the court has its own.
----------------------------------------------------------------------
-- The kit's pieces, each a list of parts with their offset from the piece's foot.
local function pieces(prefix: string): { { { part: BasePart, rel: CFrame } } }
	local model = showcase("Dressing_Floor")
	local ref = model.PrimaryPart
	local origin = ref.CFrame * CFrame.new(0, ref.Size.Y / 2, 0)
	local found = {}
	for _, d in model:GetChildren() do
		if d:IsA("BasePart") and d.Name:sub(1, #prefix) == prefix then
			local rel = origin:ToObjectSpace(d.CFrame)
			local piece
			for _, q in found do
				if (flat(rel.Position) - q.at).Magnitude < 1.2 then
					piece = q
					break
				end
			end
			if not piece then
				piece = { at = flat(rel.Position), parts = {} }
				table.insert(found, piece)
			end
			table.insert(piece.parts, { part = d, rel = rel - piece.at })
		end
	end
	local out = {}
	for _, q in found do
		table.insert(out, q.parts)
	end
	return out
end

local function distToSegment(p: Vector3, a: Vector3, b: Vector3): number
	local ab = b - a
	local t = math.clamp((p - a):Dot(ab) / ab:Dot(ab), 0, 1)
	return (p - (a + ab * t)).Magnitude
end

local function nearPart(p: Vector3, part: BasePart, margin: number): boolean
	local l = part.CFrame:PointToObjectSpace(Vector3.new(p.X, part.Position.Y, p.Z))
	return math.abs(l.X) <= part.Size.X / 2 + margin and math.abs(l.Z) <= part.Size.Z / 2 + margin
end

local function scatter(folder: Folder)
	local center = ART.islandCenter()
	local blockers: { BasePart } = {}
	for _, prefix in { "Cover_", "Core_", "Ridge_Segment", "Cave_", "Gate_", "Ledge_", "Overlook_Shelf", "ArrivalPoint", "Zone_", "Hold_", "Key_" } do
		for _, p in ART.greybox(prefix) do
			-- Volumes high in the air (letter zones) do not block the floor.
			if p.Position.Y - p.Size.Y / 2 < center.Y + 3 then
				table.insert(blockers, p)
			end
		end
	end
	local origin = flat(center)
	local lanes = gateFlats()
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Include
	params.FilterDescendantsInstances = { ART.island() }

	local accepted: { Vector3 } = {}
	for _ = 1, SCATTER_TRIES do
		if #accepted >= SCATTER_CLUSTERS then
			break
		end
		local r = rng:NextNumber(SCATTER_MIN_RADIUS, SCATTER_MAX_RADIUS)
		local a = rng:NextNumber(0, math.pi * 2)
		local p = origin + Vector3.new(math.cos(a) * r, 0, math.sin(a) * r)
		local ok = true
		for _, lane in lanes do
			ok = ok and distToSegment(p, origin, lane) >= SCATTER_LANE_CLEAR
		end
		for _, q in accepted do
			ok = ok and (flat(q) - p).Magnitude >= SCATTER_CLUSTER_GAP
		end
		for _, b in blockers do
			ok = ok and not nearPart(p, b, SCATTER_BLOCKER_MARGIN)
		end
		if ok then
			local hit = workspace:Raycast(Vector3.new(p.X, center.Y + 30, p.Z), Vector3.new(0, -60, 0), params)
			if hit and hit.Instance.Name == "Floor_Wedge" and math.abs(hit.Position.Y - center.Y) <= FLOOR_TOLERANCE then
				table.insert(accepted, Vector3.new(p.X, hit.Position.Y, p.Z))
			end
		end
	end

	local cones, bags = pieces("Cone"), pieces("Bag")
	for i, at in accepted do
		local list = if i % 3 == 0 then bags else cones
		local count = if i % 3 == 0 then 1 else rng:NextInteger(1, 2)
		local first = rng:NextInteger(1, #list)
		for n = 1, count do
			local foot = CFrame.new(at + Vector3.new((n - 1) * 2.4, SCATTER_LIFT, rng:NextNumber(-0.8, 0.8)))
				* CFrame.Angles(0, rad(rng:NextNumber(0, 360)), 0)
			for _, entry in list[first] do
				local part = entry.part:Clone()
				part.CFrame = foot * entry.rel
				part.Parent = folder
			end
		end
	end
	table.insert(log, "scatter clusters " .. #accepted)
end

----------------------------------------------------------------------
-- Floodlights: upright behind the wall on a ridge mass, the head peeking over.
----------------------------------------------------------------------
local function floodlights(folder: Folder)
	local center = ART.islandCenter()
	local gates = gateFlats()
	local chosen: { Vector3 } = {}
	local count, placed = 0, 0
	for _, mass in ART.greybox("Ridge_Segment") do
		if count >= CRYSTAL_SETS then
			break
		end
		local _, _, roll = mass.CFrame:ToOrientation()
		local pos = flat(mass.Position)
		local ok = mass.Size.Y >= CRYSTAL_MIN_MASS_HEIGHT and mass.Size.Z >= 19 and math.abs(math.deg(roll)) <= CRYSTAL_MAX_ROLL
		for _, g in gates do
			ok = ok and (g - pos).Magnitude >= CRYSTAL_GATE_CLEAR
		end
		for _, q in chosen do
			ok = ok and (q - pos).Magnitude >= CRYSTAL_MIN_SPACING
		end
		if ok then
			table.insert(chosen, pos)
			count += 1
			-- A landmark that replaces crystals keeps the slot; nothing is built there.
			local taken = false
			for _, spot in ART.POI_SPOTS do
				if spot.replaces == "Crystals" and (flat(spot.at) - pos).Magnitude < ART.POI_REPLACE_RADIUS then
					taken = true
				end
			end
			if not taken then
				local sign = if mass.CFrame.RightVector:Dot(mass.Position - center) >= 0 then 1 else -1
				local out = flat(mass.CFrame.RightVector * sign).Unit
				local shift = rng:NextNumber(-mass.Size.Z / 2 + 8, mass.Size.Z / 2 - 8)
				local edge = mass.CFrame * Vector3.new(sign * mass.Size.X / 2, mass.Size.Y / 2, shift)
				local at = edge + out * FLOOD_OUT - Vector3.new(0, FLOOD_BELOW_TOP, 0)
				-- The asset's lamps face its -Z: look back across the court.
				drop(folder, "Floodlight", CFrame.lookAt(at, at - out), "Floodlight_" .. count)
				placed += 1
			end
		end
	end
	table.insert(log, string.format("floodlight slots %d, built %d", count, placed))
end

----------------------------------------------------------------------
-- Roof
----------------------------------------------------------------------
-- World X where the line z = `z` crosses the mid-plane of each part in `parts`.
local function crossings(parts: { BasePart }, z: number): { number }
	local xs = {}
	for _, p in parts do
		local look = p.CFrame.LookVector
		if math.abs(look.Z) > 0.05 then
			local t = (z - p.Position.Z) / look.Z
			if math.abs(t) <= p.Size.Z / 2 + SEGMENT_SLACK then
				table.insert(xs, p.Position.X + look.X * t)
			end
		end
	end
	return xs
end

-- The end of a truss line on one side (`side` -1 west, 1 east) of the ring.
local function lineEnd(ring: { number }, onRidge: { number }, side: number): number?
	local function furthest(xs: { number }): number?
		local best
		for _, x in xs do
			if (x - ART.islandCenter().X) * side > 0 and (not best or (x - best) * side > 0) then
				best = x
			end
		end
		return best
	end
	local r, s = furthest(ring), furthest(onRidge)
	if s and (not r or math.abs(r - s) <= END_SNAP) then
		return s
	end
	return r
end

-- Top of the ridge segment under a point, or nil.
local function ridgeTop(x: number, z: number): number?
	local top
	for _, s in ART.greybox("Ridge_Segment") do
		local l = s.CFrame:PointToObjectSpace(Vector3.new(x, s.Position.Y, z))
		if math.abs(l.X) <= s.Size.X / 2 and math.abs(l.Z) <= s.Size.Z / 2 + SEGMENT_SLACK then
			local y = s.Position.Y + s.Size.Y / 2
			top = math.max(top or y, y)
		end
	end
	return top
end

-- Why a post from `foot` to `head` may not stand, or nil.
local function postBlocked(x: number, z: number, foot: number, head: number): string?
	local gates = {}
	for _, p in ART.greybox("Gate_") do
		table.insert(gates, p)
	end
	local blockers = volumes()
	local half = 1.8 -- the cap's half width
	local y = foot
	while true do
		for _, dx in { -half, 0, half } do
			for _, dz in { -half, 0, half } do
				local point = Vector3.new(x + dx, y, z + dz)
				for _, v in blockers do
					if distToPart(point, v) < POST_VOLUME_CLEAR then
						return "within " .. POST_VOLUME_CLEAR .. " of " .. v.Name
					end
				end
				for _, g in gates do
					if distToPart(point, g) < POST_GATE_CLEAR then
						return "within " .. POST_GATE_CLEAR .. " of " .. g.Name
					end
				end
			end
		end
		if y >= head then
			return nil
		end
		y = math.min(y + 1, head)
	end
end

-- One span of the showcase truss, `length` long, centred at `cf`. Chords and
-- diagonals follow the length; uprights and lamps only move, keeping their shape.
local function span(folder: Folder, cf: CFrame, length: number)
	local source = showcase("Roof_Truss")
	local ref = source.PrimaryPart
	-- The asset's floor origin (its ref starts at the post feet, not at the floor).
	local origin = CFrame.new(ref.Position.X, ART.FLOOR_Y, ref.Position.Z) * ref.CFrame.Rotation
	local k = length / SPAN
	local stretch = Vector3.new(k, 1, 1)
	for _, d in source:GetChildren() do
		if d:IsA("BasePart") and d ~= ref and d.Name:sub(1, 4) ~= "Post" then
			local rel = origin:ToObjectSpace(d.CFrame)
			local part = d:Clone()
			if d.Name == "Diagonal" then
				local half = rel.XVector * d.Size.X / 2
				local a = (rel.Position - half) * stretch
				local b = (rel.Position + half) * stretch
				local along = (b - a).Unit
				part.Size = Vector3.new((b - a).Magnitude, d.Size.Y, d.Size.Z)
				part.CFrame = cf * CFrame.fromMatrix((a + b) / 2, along, Vector3.zAxis:Cross(along))
			else
				if d.Name == "BottomChord" or d.Name == "TopChord" then
					part.Size = Vector3.new(d.Size.X * k, d.Size.Y, d.Size.Z)
				end
				part.CFrame = cf * (rel.Rotation + rel.Position * stretch)
			end
			part.CastShadow = false
			part.Parent = folder
		end
	end
end

local function post(folder: Folder, x: number, z: number, foot: number, floor: number)
	local source = showcase("Roof_Truss")
	local shaft = (source:FindFirstChild("Post_L") :: BasePart):Clone()
	local cap = (source:FindFirstChild("Post_L_Cap") :: BasePart):Clone()
	local head = floor + TRUSS_TOP
	shaft.Size = Vector3.new(shaft.Size.X, head - foot, shaft.Size.Z)
	shaft.CFrame = CFrame.new(x, (foot + head) / 2, z)
	shaft.Name = "Post"
	cap.CFrame = CFrame.new(x, head + cap.Size.Y / 2, z)
	cap.Name = "Post_Cap"
	shaft.Parent = folder
	cap.Parent = folder
end

-- Ends a truss line that has no post: a short timber drop over the chord ends.
local function hanger(folder: Folder, x: number, z: number, floor: number)
	local head = floor + TRUSS_TOP
	local foot = floor + HANGER_FOOT
	ART.prim(folder, {
		role = "GymTimber",
		name = "Hanger",
		size = Vector3.new(2.6, head - foot, 2.8),
		cf = CFrame.new(x, (foot + head) / 2, z),
		shadow = false,
	})
	ART.prim(folder, {
		role = "GymTimberDark",
		name = "Hanger_Cap",
		size = Vector3.new(3.6, 0.8, 3.6),
		cf = CFrame.new(x, head + 0.4, z),
		shadow = false,
	})
end

local function roof(folder: Folder)
	local center = ART.islandCenter()
	local segments = ART.greybox("Ridge_Segment")
	local colliders = ART.greybox("Ridge_Collider")
	-- The three exit gates close gaps in the ring, so a line can end at one.
	for _, p in ART.greybox("Gate_") do
		if p.Name == "Gate_Spit" or p.Name == "Gate_Stones" or p.Name == "Gate_Overhang" then
			table.insert(colliders, p)
		end
	end
	for i, offset in ROOF_LINES do
		local z = center.Z + offset
		local ring, onRidge = crossings(colliders, z), crossings(segments, z)
		local west, east = lineEnd(ring, onRidge, -1), lineEnd(ring, onRidge, 1)
		assert(west and east, "roof line " .. offset .. " does not cross the ridge ring")
		local length = east - west
		local count = math.max(1, math.floor(length / SPAN + 0.5))
		local last = length / SPAN - (count - 1)
		if last < ART.FIT_MIN then
			count -= 1
			last += 1
		elseif last > ART.FIT_MAX then
			count += 1
			last -= 1
		end
		assert(count >= 1 and last >= ART.FIT_MIN and last <= ART.FIT_MAX, "roof line " .. offset .. " cannot be tiled")

		local line = group(folder, "Truss_" .. i)
		local x = west
		for n = 1, count do
			local len = SPAN * (if n == count then last else 1)
			span(line, CFrame.new(x + len / 2, center.Y, z), len)
			x += len
		end
		local notes = {}
		for _, e in { { "west", west + POST_INSET }, { "east", east - POST_INSET } } do
			local top = ridgeTop(e[2], z)
			local why
			if not top then
				why = "no ridge segment under it"
			elseif top - center.Y < POST_MIN_RIDGE then
				why = string.format("ridge only +%.1f", top - center.Y)
			else
				why = postBlocked(e[2], z, top, center.Y + TRUSS_TOP)
			end
			if why then
				hanger(line, e[2], z, center.Y)
				table.insert(notes, e[1] .. " hanger: " .. why)
			else
				post(line, e[2], z, top :: number, center.Y)
				table.insert(
					notes,
					string.format("%s post at x %+.1f z %+.1f, foot +%.1f", e[1], e[2] - center.X, offset, (top :: number) - center.Y)
				)
			end
		end
		table.insert(
			log,
			string.format(
				"truss z%+d: x %+.1f..%+.1f (%.1f), %d segment(s), last x%.2f; %s",
				offset, west - center.X, east - center.X, length, count, last, table.concat(notes, ", ")
			)
		)
		task.wait()
	end
end

----------------------------------------------------------------------
-- The pass
----------------------------------------------------------------------
local result = ART.dress(PASS, function(folder)
	local center = ART.islandCenter()

	-- Centre circle: the greybox dais is a cylinder on its side, the art lies flat.
	local dais = ART.greybox("Dais_Boss")[1]
	ART.place(PASS, KIT, "Dais_Boss", dais, { at = CFrame.new(dais.Position), size = DAIS_BOX })

	-- Gallery; the arrival plinth is hidden, the asset draws it.
	ART.place(PASS, KIT, "Overlook_Shelf", ART.greybox("Overlook_Shelf")[1])
	ART.hide(PASS, ART.greybox("ArrivalPoint")[1])
	task.wait()

	-- Equipment store over the roof's box, the rest of the shell hidden.
	local caveRoof = ART.greybox("Cave_Ridge_Roof")[1]
	ART.place(PASS, KIT, "Cave_Outcrop", caveRoof, {
		at = caveRoof.CFrame * CFrame.new(0, -7, 0), -- roof is 14..18 of an 18 high box
		size = Vector3.new(40, 18, 36),
	})
	for _, prefix in { "Cave_Ridge_Back", "Cave_Ridge_Jamb", "Cave_Ridge_Side" } do
		for _, p in ART.greybox(prefix) do
			ART.hide(PASS, p)
		end
	end
	local rocks = group(folder, "CaveCladding")
	local used = { [0] = 0, 0, 0, 0 } -- rocks by number of blocks; 0 = plain box
	for _, rock in ART.greybox("Cave_Ridge_Rock") do
		used[cladRock(rocks, rock)] += 1
	end
	table.insert(log, string.format("cave rocks: %d with one block, %d with two, %d with three, %d plain boxes", used[1], used[2], used[3], used[0]))
	task.wait()

	-- Ready room.
	local room = ART.readyRoom()
	assert(room, "the ready room is missing")
	for _, d in room:GetDescendants() do
		if d:IsA("BasePart") then
			if d.Name == "Floor" then
				ART.skin(PASS, d, "GymFloor")
			elseif d.Name == "Rail" then
				ART.skin(PASS, d, "GymTimber")
			elseif d.Name == "EntryPad" then
				ART.place(PASS, KIT, "Pad_Entry", d, { turn = 270 }) -- chevrons point -X, toward the island
			elseif d.Name == "LobbyReturnPad" then
				ART.place(PASS, KIT, "Pad_Return", d)
			elseif d.Name == "SpawnPad" then
				ART.place(PASS, KIT, "Pad_Spawn", d)
			end
		end
	end
	task.wait()

	scatter(group(folder, "FloorScatter"))
	task.wait()

	local planes = group(folder, "PaperPlanes")
	for i, p in PLANES do
		local a = rad(p[2])
		local pos = center + Vector3.new(math.cos(a) * p[3], p[4], math.sin(a) * p[3])
		drop(planes, p[1], CFrame.new(pos) * CFrame.Angles(0, rad(p[5]), 0) * CFrame.Angles(0, 0, rad(p[6])), p[1] .. "_" .. i)
	end

	floodlights(group(folder, "Floodlights"))
	task.wait()

	roof(group(folder, "Roof"))
end)

local total, roofParts = 0, 0
local folder = ART.dressFolder(PASS)
for _, d in folder:GetDescendants() do
	if d:IsA("BasePart") and d.Name ~= "GreyboxRef" then
		total += 1
		if d:IsDescendantOf(folder:FindFirstChild("Roof")) then
			roofParts += 1
		end
	end
end
return result .. "\n" .. table.concat(log, "\n") .. string.format("\nparts: pass %d, roof %d", total, roofParts)
