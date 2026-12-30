-- Dress pass: the gym cover artist's. Puts the Kit_GymCover assets on the review
-- island's breakable cover, permanent cores and regenerating gates. The greybox parts
-- stay where and what they are (collision, raycasts, tags); see ../../README.md and
-- ../README.md. Run gym/kits/cover.luau first.
local ART = require(game.ServerStorage.LevelArtPrelude:Clone())

local PASS = "Gym_Cover"
local KIT = "Kit_GymCover"
local SEED = 4417

-- Showcase assets a class of greybox part may be given. Sizes are read from each
-- asset (its GreyboxSize attribute), never copied here.
local LOW = { "Cover_Low_A", "Cover_Low_B", "Cover_Low_C", "Cover_Low_D", "Cover_Low_E", "Cover_Low_F" }
local TALL = { "Cover_Tall_A", "Cover_Tall_B" }
local SPIRE = { "Spire_A", "Spire_B", "Spire_C" }
local CORE = { "Core_A", "Core_B", "Core_C" }
local GATE_RIDGE = "Gate_Ridge"
local GATE_CAVE = "Gate_CavePlug"

-- Gate greybox parts by name. Their names are unique on the island; the part
-- must also be 4 thick (a ridge gate) or 3 thick (the plug), checked below.
local RIDGE_GATES = { Gate_Spit = true, Gate_Stones = true, Gate_Overhang = true }
local CAVE_GATE = "Gate_CaveRidge"

-- A pick is penalised this much per time that asset was already used, so twenty
-- walls do not collapse onto the single closest variant. In log-scale fit units
-- (see fitCost): 0.15 is about one 16% stretch on one axis.
local REUSE_PENALTY = 0.15
local TIE_NOISE = 0.01
-- A breakable's decoration reaches up to 1 stud outside the box, so growing it by
-- more than ~10% on any axis would push it past the envelope.
local ADOPT_MAX = 1.1

-- The envelope: 1 stud on the sides (3 for a child of tall cover or a spire that
-- starts UPPER_Y over the floor or higher); tops +0.5 low cover, +2 the others.
local SIDE_ALLOW = 1
local UPPER_Y = 12
local UPPER_SIDE_ALLOW = 3
local TOP_ALLOW = { low = 0.5, tall = 2, spire = 2, gate = 2 }
local EPS = 0.1
local GLYPH_HALF = 0.35 -- the glyph square is 0.7 of the smaller face dimension
-- The key squares (gym/README.md): half width, bottom and top over the gate's foot.
local KEY_SQUARE = {
	[GATE_RIDGE] = { half = 7, y0 = 2, y1 = 16 },
	[GATE_CAVE] = { half = 5, y0 = 2, y1 = 12 },
}

-- Clipping. Greybox boxes overlap in places and cannot move, so bodies merge like
-- things piled together; everything that sticks out of them is cut back.
local CUT_DEPTH = 0.15 -- cut a part that reaches deeper than this (the clip check reports 0.25)
local OVERLAP_DEPTH = 0.25 -- greybox boxes this deep in each other count as piled
local MIN_KEEP = 0.4 -- a cut part shorter than this is removed
local MIN_CHILDREN = 4
local FLUSH = 0.02 -- faces closer than this flicker
local PROUD = 0.05
local PLAIN_CORE = "Core_A"
local PLAIN_PARTS = { BlockL = true, BlockM = true, BlockR = true }
-- A ridge gate between two wall bays: its frame is squeezed into the opening.
local FRAME_REACH = 0.2 -- into the neighbouring ridge box
local CHANNEL_DEPTH = 4 -- the shutter's guide channels, front to back
local COURT_SINK = 0.05 -- how far under the floor top a child or core part may still reach
local UPRIGHT = 0.99 -- |Y| of an axis that counts as vertical (some walls lean a few degrees)
local JAMB_W = 0.98
-- Push bars need this much door between the key square and the jamb; a narrower
-- gate gets a kick plate along the foot of each leaf instead.
local BAR_STRIP = 1.2
local KICK_Y0 = 0.1 -- over the gate's foot
local KICK_Y1 = 1.5
local KICK_PROUD = 0.25 -- out of each door face
local LEAF_GAP = 0.25 -- between the two kick plates: the width of the centre joint they meet
-- What a stripped core's blocks still wear.
local SKID_H = 0.7
local GAP_LINE_H = 0.25
local TOP_PAD_H = 0.35
local TOP_PAD_PROUD = 0.15

local rng = Random.new(SEED)
local log: { string } = {}
local issues: { string } = {}
local uses: { [string]: number } = {}
local stretchRange = { min = math.huge, max = -math.huge }

local function showcase(name: string): Model
	local folder = ART.root():FindFirstChild(KIT)
	local model = folder and folder:FindFirstChild(name)
	assert(model, "no showcase asset " .. name .. " (run gym/kits/cover.luau first)")
	return model
end

-- Corner box of a part of `size` at `rel`, in the wall's space.
local function cornerBox(rel: CFrame, size: Vector3): (Vector3, Vector3)
	local h = size / 2
	local r, u, l = rel.XVector, rel.YVector, rel.ZVector
	local e = Vector3.new(
		math.abs(r.X) * h.X + math.abs(u.X) * h.Y + math.abs(l.X) * h.Z,
		math.abs(r.Y) * h.X + math.abs(u.Y) * h.Y + math.abs(l.Y) * h.Z,
		math.abs(r.Z) * h.X + math.abs(u.Z) * h.Y + math.abs(l.Z) * h.Z
	)
	return rel.Position - e, rel.Position + e
end

-- What one child at `rel` / `size` does wrong on `wall`, if anything.
local function judge(wall: BasePart, kind: string, asset: string, rel: CFrame, size: Vector3, round: boolean?): { string }
	local found = {}
	local box = wall.Size
	local half = box / 2
	local lo, hi = cornerBox(rel, size)

	local sideAllow = SIDE_ALLOW
	if kind == "tall" or kind == "spire" then
		if wall.Position.Y + lo.Y - ART.islandCenter().Y >= UPPER_Y - EPS then
			sideAllow = UPPER_SIDE_ALLOW
		end
	end
	local side = math.max(-lo.X - half.X, hi.X - half.X, -lo.Z - half.Z, hi.Z - half.Z)
	if side > sideAllow + EPS then
		table.insert(found, string.format("reaches %.2f out (limit %g)", side, sideAllow))
	end
	if hi.Y - half.Y > TOP_ALLOW[kind] + EPS then
		table.insert(found, string.format("rises %.2f over the top", hi.Y - half.Y))
	end

	local faceAxisZ = box.X >= box.Z -- broad faces face +-Z
	local key = KEY_SQUARE[asset]
	local sq = GLYPH_HALF * math.min(if faceAxisZ then box.X else box.Z, box.Y)
	local across = if key then key.half else sq
	local bottom = if key then key.y0 - half.Y else -sq
	local top = if key then key.y1 - half.Y else sq
	-- only a child that sticks out of a broad face can cover the square
	local plane = if faceAxisZ then half.Z else half.X
	local faceLo = if faceAxisZ then lo.Z else lo.X
	local faceHi = if faceAxisZ then hi.Z else hi.X
	if faceHi > plane + 0.02 or faceLo < -plane - 0.02 then
		local a0 = if faceAxisZ then lo.X else lo.Z
		local a1 = if faceAxisZ then hi.X else hi.Z
		-- a standing cylinder only shows the arc in front of the face, which is
		-- narrower than its box
		if round and math.abs(rel.XVector.Y) > UPRIGHT then
			local r = size.Y / 2
			local x = if faceAxisZ then rel.Position.X else rel.Position.Z
			local z = math.abs(if faceAxisZ then rel.Position.Z else rel.Position.X)
			local behind = math.max(0, plane - z)
			local chord = math.sqrt(math.max(0, r * r - behind * behind))
			a0, a1 = x - chord, x + chord
		end
		if a0 < across - 0.01 and a1 > -across + 0.01 and lo.Y < top - 0.01 and hi.Y > bottom + 0.01 then
			table.insert(found, "covers the glyph square")
		end
	end
	return found
end

local function isRound(part: BasePart): boolean
	return part:IsA("Part") and part.Shape == Enum.PartType.Cylinder
end

-- True if `asset`, stretched over `wall` as ART.adopt would, keeps every rule.
local function fitsClean(wall: BasePart, kind: string, asset: string): boolean
	local body = showcase(asset):FindFirstChild("Body") :: BasePart
	local scale = wall.Size / body.Size
	for _, child in body:GetChildren() do
		if child:IsA("BasePart") then
			local rel = body.CFrame:ToObjectSpace(child.CFrame)
			local size = child.Size
				* Vector3.new((rel.XVector * scale).Magnitude, (rel.YVector * scale).Magnitude, (rel.ZVector * scale).Magnitude)
			if #judge(wall, kind, asset, CFrame.new(rel.Position * scale) * rel.Rotation, size, isRound(child)) > 0 then
				return false
			end
		end
	end
	return true
end

-- How far an asset has to be stretched to fit a box: the sum of |ln scale| over
-- the three axes. nil if any axis would leave the allowed window.
local function fitCost(asset: Vector3, box: Vector3, maxStretch: number): number?
	local s = box / asset
	for _, f in { s.X, s.Y, s.Z } do
		if f < ART.FIT_MIN or f > maxStretch then
			return nil
		end
	end
	return math.abs(math.log(s.X)) + math.abs(math.log(s.Y)) + math.abs(math.log(s.Z))
end

local function noteStretch(asset: string, box: Vector3): string
	local s = box / (showcase(asset):GetAttribute("GreyboxSize") :: Vector3)
	stretchRange.min = math.min(stretchRange.min, s.X, s.Y, s.Z)
	stretchRange.max = math.max(stretchRange.max, s.X, s.Y, s.Z)
	return string.format("stretch %.2f %.2f %.2f", s.X, s.Y, s.Z)
end

-- Closest-fitting variant that `accept` allows, with the reuse penalty.
local function pick(variants: { string }, box: Vector3, maxStretch: number, accept: ((string) -> boolean)?): string
	local best, bestScore
	for _, name in variants do
		local cost = fitCost(showcase(name):GetAttribute("GreyboxSize") :: Vector3, box, maxStretch)
		if cost and (not accept or accept(name)) then
			local score = cost + REUSE_PENALTY * (uses[name] or 0) + rng:NextNumber(0, TIE_NOISE)
			if not bestScore or score < bestScore then
				best, bestScore = name, score
			end
		end
	end
	assert(best, string.format("no variant fits a %s box cleanly inside the fit window", tostring(box)))
	uses[best] = (uses[best] or 0) + 1
	return best
end

-- Check what was really parented under the wall.
local function envelope(wall: BasePart, kind: string, asset: string)
	for _, child in wall:GetChildren() do
		if child:IsA("BasePart") then
			for _, problem in judge(wall, kind, asset, wall.CFrame:ToObjectSpace(child.CFrame), child.Size, isRound(child)) do
				table.insert(issues, string.format("%s %s/%s %s", wall.Name, asset, child.Name, problem))
			end
		end
	end
end

local function adopt(part: BasePart, kind: string, asset: string, flip: boolean)
	ART.adopt(PASS, KIT, asset, part, flip)
	envelope(part, kind, asset)
	table.insert(
		log,
		string.format(
			"%s %s -> %s%s, %s",
			part.Name,
			tostring(part.Size),
			asset,
			if flip then " (flip)" else "",
			noteStretch(asset, part.Size)
		)
	)
end

----------------------------------------------------------------------
-- Clipping
----------------------------------------------------------------------
type Box = { cf: CFrame, size: Vector3 }
local cuts = { trimmed = 0, removed = 0, nudged = 0 }
local plainCores: { [BasePart]: boolean } = {} -- greybox core -> dressed plain
local coreClones: { { part: BasePart, clone: Model } } = {}

local function boxOf(p: BasePart): Box
	return { cf = p.CFrame, size = p.Size }
end

-- Penetration depth of two oriented boxes (separating axes), 0 if apart.
local function depth(a: Box, b: Box): number
	local t = b.cf.Position - a.cf.Position
	local ax = { a.cf.XVector, a.cf.YVector, a.cf.ZVector }
	local bx = { b.cf.XVector, b.cf.YVector, b.cf.ZVector }
	local ah, bh = a.size / 2, b.size / 2
	local least = math.huge
	local axes = { ax[1], ax[2], ax[3], bx[1], bx[2], bx[3] }
	for i = 1, 3 do
		for j = 1, 3 do
			table.insert(axes, ax[i]:Cross(bx[j]))
		end
	end
	for _, axis in axes do
		local m = axis.Magnitude
		if m < 1e-4 then
			continue
		end
		axis /= m
		local ra = math.abs(ax[1]:Dot(axis)) * ah.X + math.abs(ax[2]:Dot(axis)) * ah.Y + math.abs(ax[3]:Dot(axis)) * ah.Z
		local rb = math.abs(bx[1]:Dot(axis)) * bh.X + math.abs(bx[2]:Dot(axis)) * bh.Y + math.abs(bx[3]:Dot(axis)) * bh.Z
		local o = ra + rb - math.abs(t:Dot(axis))
		if o <= 0 then
			return 0
		end
		least = math.min(least, o)
	end
	return least
end

local function hits(box: Box, obstacles: { Box }): boolean
	for _, o in obstacles do
		if depth(box, o) > CUT_DEPTH then
			return true
		end
	end
	return false
end

-- Shorten `part` from one end until it clears every obstacle, keeping as much of it
-- as possible; remove it if no end works. Only axes that keep the shape are used,
-- and never the underside (nothing is left floating).
local function cut(part: BasePart, obstacles: { Box })
	if not hits(boxOf(part), obstacles) then
		return
	end
	local axes = {}
	if part:IsA("WedgePart") or (part:IsA("Part") and part.Shape == Enum.PartType.Cylinder) then
		axes = { Vector3.xAxis }
	elseif part:IsA("Part") and part.Shape == Enum.PartType.Block then
		axes = { Vector3.xAxis, Vector3.yAxis, Vector3.zAxis }
	end
	local best: Box?, bestRatio = nil, 0
	for _, axis in axes do
		local full = (part.Size * axis).Magnitude
		local world = part.CFrame:VectorToWorldSpace(axis)
		for _, fromEnd in { 1, -1 } do
			if math.abs(world.Y) > 0.5 and world.Y * fromEnd < 0 then
				continue
			end
			local function shortened(length: number): Box
				return {
					cf = part.CFrame * CFrame.new(axis * (-fromEnd * (full - length) / 2)),
					size = part.Size - axis * (full - length),
				}
			end
			local lo, hi = 0, full
			for _ = 1, 14 do
				local mid = (lo + hi) / 2
				if hits(shortened(mid), obstacles) then
					hi = mid
				else
					lo = mid
				end
			end
			if lo >= MIN_KEEP and lo / full > bestRatio then
				best, bestRatio = shortened(lo), lo / full
			end
		end
	end
	if best then
		part.Size = best.size
		part.CFrame = best.cf
		cuts.trimmed += 1
	else
		part:Destroy()
		cuts.removed += 1
	end
end

local function childrenOf(wall: BasePart): { BasePart }
	local found = {}
	for _, c in wall:GetChildren() do
		if c:IsA("BasePart") then
			table.insert(found, c)
		end
	end
	table.sort(found, function(a, b)
		return a.Name < b.Name
	end)
	return found
end

-- A part wholly inside its own wall cannot be seen.
local function buried(wall: BasePart, part: BasePart): boolean
	local lo, hi = cornerBox(wall.CFrame:ToObjectSpace(part.CFrame), part.Size)
	local half = wall.Size / 2
	return hi.X <= half.X and lo.X >= -half.X and hi.Y <= half.Y and lo.Y >= -half.Y and hi.Z <= half.Z and lo.Z >= -half.Z
end

local function dressedWalls(): { BasePart }
	local walls = {}
	for _, prefix in { "Cover_", "Gate_" } do
		for _, part in ART.greybox(prefix) do
			if part:GetAttribute("ArtPass") == PASS then
				table.insert(walls, part)
			end
		end
	end
	return walls
end

-- Faces of `part` as { axis, offset along it, the box's extents }, in `wall`'s space.
local function extents(wall: BasePart, part: BasePart): (Vector3, Vector3, boolean)
	local rel = wall.CFrame:ToObjectSpace(part.CFrame)
	local lo, hi = cornerBox(rel, part.Size)
	local x, y = rel.XVector, rel.YVector
	local square = math.max(math.abs(x.X), math.abs(x.Y), math.abs(x.Z)) > 0.999
		and math.max(math.abs(y.X), math.abs(y.Y), math.abs(y.Z)) > 0.999
	return lo, hi, square
end

-- Push any face that lies in the same plane as a face of the Body or of an earlier
-- child (same direction, overlapping) PROUD studs out. A placed core passes its
-- GreyboxRef as `wall` and its own `parts`; there is no Body to compare with.
local function unflicker(wall: BasePart, parts: { BasePart }?)
	local half = wall.Size / 2
	local done: { { Vector3 } } = if parts then {} else { { -half, half } }
	local AXES = { "X", "Y", "Z" }
	for _, part in parts or childrenOf(wall) do
		if part:IsA("Part") and part.Shape == Enum.PartType.Block then
			for _ = 1, 10 do
				local lo, hi, square = extents(wall, part)
				if not square then
					break
				end
				local move: Vector3? = nil
				for _, other in done do
					for i, n in AXES do
						local u, v = AXES[i % 3 + 1], AXES[(i + 1) % 3 + 1]
						local overlap = math.min((hi :: any)[u], (other[2] :: any)[u]) - math.max((lo :: any)[u], (other[1] :: any)[u]) > 0.01
							and math.min((hi :: any)[v], (other[2] :: any)[v]) - math.max((lo :: any)[v], (other[1] :: any)[v]) > 0.01
						if overlap then
							local dir = Vector3.new(if n == "X" then 1 else 0, if n == "Y" then 1 else 0, if n == "Z" then 1 else 0)
							if math.abs((hi :: any)[n] - (other[2] :: any)[n]) <= FLUSH then
								move = dir
							elseif math.abs((lo :: any)[n] - (other[1] :: any)[n]) <= FLUSH then
								move = -dir
							end
						end
						if move then
							break
						end
					end
					if move then
						break
					end
				end
				if not move then
					break
				end
				local localDir = part.CFrame:VectorToObjectSpace(wall.CFrame:VectorToWorldSpace(move))
				local grow = Vector3.new(math.abs(localDir.X), math.abs(localDir.Y), math.abs(localDir.Z)) * PROUD
				part.Size += grow
				part.CFrame += wall.CFrame:VectorToWorldSpace(move) * (PROUD / 2)
				cuts.nudged += 1
			end
		end
		local lo, hi, square = extents(wall, part)
		if square then
			table.insert(done, { lo, hi })
		end
	end
end

-- What is sunk under the court's boards is cut off, so only the bodies stand in them.
local function standOnCourt(part: BasePart)
	local foot = ART.islandCenter().Y - COURT_SINK
	for _, axis in { Vector3.xAxis, Vector3.yAxis, Vector3.zAxis } do
		local world = part.CFrame:VectorToWorldSpace(axis)
		if math.abs(world.Y) < UPRIGHT then
			continue
		end
		if part:IsA("Part") and part.Shape == Enum.PartType.Cylinder and axis ~= Vector3.xAxis then
			return
		end
		local length = (part.Size * axis).Magnitude
		local cf, h = part.CFrame, part.Size / 2
		local lowest = cf.Position.Y
			- math.abs(cf.XVector.Y) * h.X
			- math.abs(cf.YVector.Y) * h.Y
			- math.abs(cf.ZVector.Y) * h.Z
		local below = (foot - lowest) / math.abs(world.Y)
		if below > 0 and below < length then
			part.Size -= axis * below
			part.CFrame += world * (math.sign(world.Y) * below / 2)
		end
		return
	end
end

local function settle()
	local walls = dressedWalls()
	local ridge = {}
	for _, p in ART.greybox("Ridge_Segment") do
		table.insert(ridge, boxOf(p))
	end
	-- cores first: whatever is not a plain block is cut off the ridge
	local coreBoxes, coreParts = {}, {}
	for _, c in coreClones do
		table.insert(coreBoxes, boxOf(c.part))
		for _, d in c.clone:GetDescendants() do
			if d:IsA("BasePart") and d ~= c.clone.PrimaryPart then
				if not plainCores[c.part] then
					cut(d, ridge)
				end
				if d.Parent then
					table.insert(coreParts, boxOf(d))
				end
			end
		end
	end
	-- wall children against ridge, cores and the other walls' bodies. The gates are
	-- not cut: squeezeGate and fitShutter have already fitted them to their openings.
	local piles = {}
	for _, wall in walls do
		if not wall.Name:match("^Gate_") then
			table.insert(piles, wall)
		end
	end
	for _, wall in piles do
		local obstacles = {}
		for _, list in { ridge, coreBoxes, coreParts } do
			for _, b in list do
				table.insert(obstacles, b)
			end
		end
		for _, other in walls do
			if other ~= wall then
				table.insert(obstacles, boxOf(other))
			end
		end
		for _, child in childrenOf(wall) do
			cut(child, obstacles)
		end
	end
	-- then against the other walls' children
	for _, wall in piles do
		for _, child in childrenOf(wall) do
			local obstacles = {}
			for _, other in walls do
				if other ~= wall and (other.Position - wall.Position).Magnitude < 60 then
					for _, c in childrenOf(other) do
						table.insert(obstacles, boxOf(c))
					end
				end
			end
			cut(child, obstacles)
		end
	end
	for _, c in coreClones do
		for _, d in c.clone:GetDescendants() do
			if d:IsA("BasePart") and d ~= c.clone.PrimaryPart then
				standOnCourt(d)
			end
		end
	end
	for _, wall in walls do
		for _, child in childrenOf(wall) do
			standOnCourt(child)
			if not wall.Name:match("^Gate_") and buried(wall, child) then
				child:Destroy()
				cuts.removed += 1
			end
		end
		unflicker(wall)
		local left = #childrenOf(wall)
		if left < MIN_CHILDREN then
			table.insert(issues, string.format("%s keeps only %d children", wall.Name, left))
		end
	end
end

-- Fit a ridge gate's frame, seams and bars into the opening between the wall bays.
local function squeezeGate(part: BasePart)
	local half = part.Size / 2
	-- how far each side is open, from the gate's centre line to the nearer ridge box
	local open = { [-1] = half.Z, [1] = half.Z }
	for _, seg in ART.greybox("Ridge_Segment") do
		local lo, hi = cornerBox(part.CFrame:ToObjectSpace(seg.CFrame), seg.Size)
		if lo.X < half.X and hi.X > -half.X and lo.Y < half.Y and hi.Y > -half.Y then
			if lo.Z > 0 then
				open[1] = math.min(open[1], lo.Z)
			elseif hi.Z < 0 then
				open[-1] = math.min(open[-1], -hi.Z)
			end
		end
	end
	local out = { [-1] = open[-1] + FRAME_REACH, [1] = open[1] + FRAME_REACH }
	local function setZ(child: BasePart, z0: number, z1: number)
		local rel = part.CFrame:ToObjectSpace(child.CFrame)
		child.Size = Vector3.new(child.Size.X, child.Size.Y, z1 - z0)
		child.CFrame = part.CFrame * CFrame.new(rel.X, rel.Y, (z0 + z1) / 2)
	end
	-- the door left showing between the key square and the narrower jamb
	local key = KEY_SQUARE[GATE_RIDGE].half
	local inner = math.min(out[-1], out[1]) - JAMB_W
	local bars = inner - key >= BAR_STRIP
	for _, child in childrenOf(part) do
		local rel = part.CFrame:ToObjectSpace(child.CFrame)
		local side = if rel.Z < 0 then -1 else 1
		local wide = child.Size.Z > part.Size.Z / 2
		local bar = child.Material == ART.PAL.GymSteel[1]
		if bar then
			if bars then
				child.CFrame = part.CFrame * CFrame.new(rel.X, 0, side * (key + inner) / 2)
			else
				local z0, z1 = LEAF_GAP / 2, inner - LEAF_GAP / 2
				child.Size = Vector3.new(part.Size.X + 2 * KICK_PROUD, KICK_Y1 - KICK_Y0, z1 - z0)
				child.CFrame = part.CFrame
					* CFrame.new(0, -half.Y + (KICK_Y0 + KICK_Y1) / 2, side * (z0 + z1) / 2)
			end
		elseif wide then
			-- head, lintel, top seam
			if child.Name:match("^Seam_") then
				setZ(child, -(out[-1] - JAMB_W / 2), out[1] - JAMB_W / 2)
			else
				setZ(child, -out[-1], out[1])
			end
		elseif math.abs(rel.Z) > key then
			local centre = side * (out[side] - JAMB_W / 2)
			local w = if child.Name:match("^Seam_") then child.Size.Z else JAMB_W
			setZ(child, centre - w / 2, centre + w / 2)
		end
	end
	table.insert(
		log,
		string.format("%s strip beside the key square %.2f: %s", part.Name, inner - key, if bars then "push bars" else "kick plates")
	)
	table.insert(log, string.format("%s frame squeezed: open %.2f / %.2f of %.2f", part.Name, open[-1], open[1], half.Z))
end

local function dressCovers()
	local kinds = { low = 0, tall = 0, spire = 0 }
	for _, part in ART.greybox("Cover_") do
		local kind = part:GetAttribute("CoverHeight")
		local variants = if kind == "low" then LOW elseif kind == "tall" then TALL elseif kind == "spire" then SPIRE else nil
		assert(variants, part.Name .. " has no usable CoverHeight")
		kinds[kind] += 1
		local asset = pick(variants, part.Size, ADOPT_MAX, function(name)
			return fitsClean(part, kind, name)
		end)
		adopt(part, kind, asset, rng:NextNumber() < 0.5)
	end
	return kinds
end

-- True if the core's box is piled into a breakable wall's box.
local function piled(core: BasePart): boolean
	for _, wall in ART.greybox("Cover_") do
		if depth(boxOf(core), boxOf(wall)) > OVERLAP_DEPTH then
			return true
		end
	end
	return false
end

-- Strip a placed core to its vinyl blocks, standing on the floor.
local function plain(part: BasePart, clone: Model)
	local foot = -part.Size.Y / 2
	for _, d in clone:GetDescendants() do
		if d:IsA("BasePart") and d ~= clone.PrimaryPart then
			if PLAIN_PARTS[d.Name] then
				local rel = part.CFrame:ToObjectSpace(d.CFrame)
				local top = rel.Y + d.Size.Y / 2
				d.Size = Vector3.new(d.Size.X, top - foot, d.Size.Z)
				d.CFrame = part.CFrame * CFrame.new(rel.X, (top + foot) / 2, rel.Z) * rel.Rotation
			else
				d:Destroy()
			end
		end
	end
end

local function dressCores()
	local n = 0
	for _, part in ART.greybox("Core_") do
		n += 1
		local isPiled = piled(part)
		local asset = pick(if isPiled then { PLAIN_CORE } else CORE, part.Size, ART.FIT_MAX)
		-- the asset's front (-Z: the cage's three balls) looks at the island centre
		local toward = ART.towardCenter(part)
		local turn = if toward.Z < 0 then 0 else 180
		local clone = ART.place(PASS, KIT, asset, part, { name = string.format("%s_%02d", part.Name, n), turn = turn })
		if isPiled then
			plain(part, clone)
			plainCores[part] = true
		end
		table.insert(coreClones, { part = part, clone = clone })
		table.insert(
			log,
			string.format(
				"%s %s -> %s%s turn %d, %s",
				part.Name,
				tostring(part.Size),
				asset,
				if isPiled then " (plain, piled)" else "",
				turn,
				noteStretch(asset, part.Size)
			)
		)
	end
	return n
end

-- A stripped block's steel skid, middle gap line and top pad, each cut back wherever
-- it would reach into the mats beside it.
local function dressPlainBlocks()
	local mats = {}
	for _, wall in dressedWalls() do
		table.insert(mats, boxOf(wall))
		for _, child in childrenOf(wall) do
			table.insert(mats, boxOf(child))
		end
	end
	for _, c in coreClones do
		if not plainCores[c.part] then
			continue
		end
		local blocks = {}
		for _, d in c.clone:GetDescendants() do
			if d:IsA("BasePart") and PLAIN_PARTS[d.Name] then
				table.insert(blocks, d)
			end
		end
		for _, block in blocks do
			local size = block.Size
			local function detail(name: string, role: string, y: number, h: number, dx: number, dz: number)
				local piece = ART.prim(c.clone, {
					role = role,
					name = block.Name .. "_" .. name,
					size = Vector3.new(size.X + dx, h, size.Z + dz),
					cf = block.CFrame * CFrame.new(0, y, 0),
				})
				cut(piece, mats)
			end
			-- along X the pieces stay inside the gaps between blocks
			detail("Skid", "GymSteel", -size.Y / 2 + SKID_H / 2 + PROUD, SKID_H, 0.1, 0.2)
			detail("Gap", "GymSteel", SKID_H / 2, GAP_LINE_H, 0.1, 0.1)
			detail("Pad", "GymVinylLight", size.Y / 2 + TOP_PAD_PROUD - TOP_PAD_H / 2, TOP_PAD_H, -0.3, -0.3)
		end
	end
end

local function unflickerCores()
	for _, c in coreClones do
		local ref = c.clone.PrimaryPart :: BasePart
		local parts = {}
		for _, d in c.clone:GetDescendants() do
			if d:IsA("BasePart") and d ~= ref then
				table.insert(parts, d)
			end
		end
		unflicker(ref, parts)
	end
end

-- the cores' envelope on the island, against the greybox part, after any cutting
local function coreEnvelope()
	for _, c in coreClones do
		for _, d in c.clone:GetDescendants() do
			if d:IsA("BasePart") and d ~= c.clone.PrimaryPart then
				local lo, hi = cornerBox(c.part.CFrame:ToObjectSpace(d.CFrame), d.Size)
				local half = c.part.Size / 2
				local side = math.max(-lo.X - half.X, hi.X - half.X, -lo.Z - half.Z, hi.Z - half.Z)
				if side > SIDE_ALLOW + EPS or hi.Y - half.Y > TOP_ALLOW.low + EPS then
					table.insert(issues, string.format("%s %s side %.2f top %.2f", c.part.Name, d.Name, side, hi.Y - half.Y))
				end
			end
		end
	end
end

-- The shutter sits in the store's doorway: its channels and drum stop at the door
-- reveals, and the drum, which would run into the lintel, becomes a flat housing.
local function fitShutter(part: BasePart)
	local roof = ART.greybox("Cave_Ridge_Roof")[1]
	local limit = roof.Position.Y - roof.Size.Y / 2 - part.Position.Y + FRAME_REACH
	local edge = part.Size.X / 2 + FRAME_REACH
	for _, child in childrenOf(part) do
		local x = part.CFrame:ToObjectSpace(child.CFrame).X
		local x0, x1 = math.max(x - child.Size.X / 2, -edge), math.min(x + child.Size.X / 2, edge)
		child.Size = Vector3.new(x1 - x0, child.Size.Y, child.Size.Z)
		child.CFrame += part.CFrame.XVector * ((x0 + x1) / 2 - x)
		-- the channels clear the store's lining behind the doorway
		if child.Name:match("^Deco_") and child.Size.Z > CHANNEL_DEPTH then
			child.Size = Vector3.new(child.Size.X, child.Size.Y, CHANNEL_DEPTH)
		end
		if child:IsA("Part") and child.Shape == Enum.PartType.Cylinder then
			local rel = part.CFrame:ToObjectSpace(child.CFrame)
			local bottom = KEY_SQUARE[GATE_CAVE].y1 - part.Size.Y / 2 + 0.95
			child.Shape = Enum.PartType.Block
			child.Size = Vector3.new(child.Size.X, limit - bottom, 3.8)
			child.CFrame = part.CFrame * CFrame.new(rel.X, (limit + bottom) / 2, 0)
		end
	end
end

local function dressGates()
	local n = 0
	for _, part in ART.greybox("Gate_") do
		local asset, faceAxis
		if RIDGE_GATES[part.Name] then
			assert(part.Size.X == 4, part.Name .. " is not a 4 thick ridge gate")
			asset, faceAxis = GATE_RIDGE, "X"
		elseif part.Name == CAVE_GATE then
			assert(part.Size.Z == 3, part.Name .. " is not the 3 thick cave plug")
			asset, faceAxis = GATE_CAVE, "Z"
		end
		-- (Gate_OverhangSlab is the hall artist's: it is in neither list)
		if asset then
			n += 1
			local toward = ART.towardCenter(part)
			local flip = (if faceAxis == "X" then toward.X else toward.Z) < 0
			uses[asset] = (uses[asset] or 0) + 1
			adopt(part, "gate", asset, flip)
			if asset == GATE_RIDGE then
				squeezeGate(part)
			else
				fitShutter(part)
			end
		end
	end
	return n
end

local report = ART.dress(PASS, function()
	local kinds = dressCovers()
	local cores = dressCores()
	local gates = dressGates()
	settle()
	dressPlainBlocks()
	unflickerCores()
	-- the walls again, as they stand now
	table.clear(issues)
	for _, wall in dressedWalls() do
		local kind = wall:GetAttribute("CoverHeight") or "gate"
		if wall.Name:match("^Gate_") then
			kind = "gate"
		end
		envelope(wall, kind, if wall.Name == CAVE_GATE then GATE_CAVE elseif kind == "gate" then GATE_RIDGE else "")
		if #childrenOf(wall) < MIN_CHILDREN then
			table.insert(issues, wall.Name .. " keeps too few children")
		end
	end
	coreEnvelope()
	table.insert(log, 1, string.format("covers low %d / tall %d / spire %d, cores %d, gates %d", kinds.low, kinds.tall, kinds.spire, cores, gates))
end)

local usage = {}
for name, count in uses do
	table.insert(usage, string.format("%s x%d", name, count))
end
table.sort(usage)

return report
	.. string.format("\nenvelope: %d issues%s", #issues, if #issues > 0 then "\n  " .. table.concat(issues, "\n  ") else "")
	.. string.format("\nclipping: %d parts trimmed, %d removed, %d faces stood proud", cuts.trimmed, cuts.removed, cuts.nudged)
	.. string.format("\nstretch range: %.2f to %.2f", stretchRange.min, stretchRange.max)
	.. "\nvariants: "
	.. table.concat(usage, ", ")
	.. "\n"
	.. table.concat(log, "\n")
	.. "\nstill grey:\n"
	.. ART.undressed()
