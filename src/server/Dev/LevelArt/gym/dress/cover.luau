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
local function judge(wall: BasePart, kind: string, asset: string, rel: CFrame, size: Vector3): { string }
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
		if a0 < across - 0.01 and a1 > -across + 0.01 and lo.Y < top - 0.01 and hi.Y > bottom + 0.01 then
			table.insert(found, "covers the glyph square")
		end
	end
	return found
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
			if #judge(wall, kind, asset, CFrame.new(rel.Position * scale) * rel.Rotation, size) > 0 then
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
			for _, problem in judge(wall, kind, asset, wall.CFrame:ToObjectSpace(child.CFrame), child.Size) do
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

local function dressCores()
	local n = 0
	for _, part in ART.greybox("Core_") do
		n += 1
		local asset = pick(CORE, part.Size, ART.FIT_MAX)
		-- the asset's front (-Z: the cage's three balls) looks at the island centre
		local toward = ART.towardCenter(part)
		local turn = if toward.Z < 0 then 0 else 180
		local clone = ART.place(PASS, KIT, asset, part, { name = string.format("%s_%02d", part.Name, n), turn = turn })
		-- the envelope on the island, against the greybox part
		for _, d in clone:GetDescendants() do
			if d:IsA("BasePart") and d ~= clone.PrimaryPart then
				local lo, hi = cornerBox(part.CFrame:ToObjectSpace(d.CFrame), d.Size)
				local half = part.Size / 2
				local side = math.max(-lo.X - half.X, hi.X - half.X, -lo.Z - half.Z, hi.Z - half.Z)
				if side > SIDE_ALLOW + EPS or hi.Y - half.Y > TOP_ALLOW.low + EPS then
					table.insert(issues, string.format("%s %s/%s side %.2f top %.2f", part.Name, asset, d.Name, side, hi.Y - half.Y))
				end
			end
		end
		table.insert(
			log,
			string.format("%s %s -> %s turn %d, %s", part.Name, tostring(part.Size), asset, turn, noteStretch(asset, part.Size))
		)
	end
	return n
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
		end
	end
	return n
end

local report = ART.dress(PASS, function()
	local kinds = dressCovers()
	local cores = dressCores()
	local gates = dressGates()
	table.insert(log, 1, string.format("covers low %d / tall %d / spire %d, cores %d, gates %d", kinds.low, kinds.tall, kinds.spire, cores, gates))
end)

local usage = {}
for name, count in uses do
	table.insert(usage, string.format("%s x%d", name, count))
end
table.sort(usage)

return report
	.. string.format("\nenvelope: %d issues%s", #issues, if #issues > 0 then "\n  " .. table.concat(issues, "\n  ") else "")
	.. string.format("\nstretch range: %.2f to %.2f", stretchRange.min, stretchRange.max)
	.. "\nvariants: "
	.. table.concat(usage, ", ")
	.. "\n"
	.. table.concat(log, "\n")
	.. "\nstill grey:\n"
	.. ART.undressed()
