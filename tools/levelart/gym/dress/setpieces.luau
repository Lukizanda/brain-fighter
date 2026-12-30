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
local SCATTER_SEED = 4127 -- its own stream, so earlier steps cannot move the scatter
local PIECE_REACH = 1.8 -- kit parts this close (flat) to a piece's first part belong to it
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

-- A plain (unfittable) box is drawn as a pile of thin plinth blocks.
local SKID_HEIGHT, PAD_HEIGHT, GAP_LINE = 0.8, 0.6, 0.3
local TIER_TARGET, TIER_MAX = 4.6, 6 -- tier height aimed for; 6 tiers is 9 parts
local CORE_INSET, SIDE_INSET = 0.5, 0.3
local THREE_TIERS_OVER = 26 -- a tall stack takes two cladding tiers, three above this height
local TIER_INSET, TIER_SHIFT = 1, 0.4 -- the middle (or top) block sits in and off centre
local STACK_CELL = 1 -- grid a rock's box is searched on for its clear part
local STACK_MIN = 4 -- no stack where less than this is left clear
local STACK_AIR = 0.3
local STACK_SUPPORT = 0.5 -- share of a raised stack's underside that must rest on something
local SHUTTER_CLEAR = 1.5
-- The store's shell with its trim, in its own floor-centred space.
local STORE_MIN, STORE_MAX = Vector3.new(-20.7, 0, -18.8), Vector3.new(20.7, 18, 18.7)

-- Clipping. Matches gym/clip_check.luau: a pair deeper than this is a clip.
local CLIP_DEPTH = 0.25
local FLOOR_INLAY = 0.3 -- art no taller than this over the floor is paint, not an obstacle

-- Coverage of the rocks' collision faces.
local REACH_HEIGHT = 11 -- a jumping player touches up to about here
local COVER_DIST = 1
local PLAYER_RADIUS = 1.5
local WALK_AREA = 55 -- half width of the walkable-space search round the store
local PANEL_THICK = 0.4

-- Roof. Trusses run along world X, at these Z offsets from the island centre.
local ROOF_LINES = { -110, -66, -22, 22, 66, 110 }
local SPAN = 120
local TRUSS_TOP = 65.2 -- top of a post shaft, under its cap (the kit's TOP_Y + 1.2)
local POST_MIN_RIDGE = 12 -- a post needs a wall bay under it, not a bench row or low wall
local HANGER_FOOT = 48.2 -- foot of the bracket that ends a line with no post
-- Slim steel columns under the hall's three middle lines, behind the benches.
local COLUMN_LINES = { [-66] = true, [-22] = true, [22] = true }
local COLUMN_WIDTH, PLATE_WIDTH, PLATE_HEIGHT = 1.2, 2, 0.3
local COLUMN_OUT, COLUMN_IN, COLUMN_STEP = 2.4, -1, 0.2 -- from the line's end, positive outward
local POST_INSET = 1 -- post centre this far in from the line's end
local POST_SINK = 0.2 -- a post's foot bites this far into the wall cap under it
local POST_SHIFTS = { 0, 0.5, 1, 1.5, 2, 2.5, 3, -0.5, -1 } -- along the line, positive inward
local LAMP_SHIFTS = { 1, -1, 2, -2, 3, -3, 4, -4, 5, -5, 6, -6, 8, -8 }
local END_SNAP = 8 -- a ridge segment this close to the collider ring carries the line end
local SEGMENT_SLACK = 0.6 -- a post this far past a segment's end still stands on it
local POST_VOLUME_CLEAR = 4
local POST_GATE_CLEAR = 20
local POST_LANDMARK_CLEAR = 3 -- from any visible part of a gym landmark

local rad = math.rad
local rng = Random.new(SEED)
local log = {}

local function showcase(name: string): Model
	local folder = ART.root():FindFirstChild(KIT)
	local model = folder and folder:FindFirstChild(name)
	assert(model, "run gym/kits/setpieces.luau first: no " .. name)
	return model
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

-- Penetration depth of two boxes (separating axes), 0 if apart. As clip_check.
local function depth(acf: CFrame, asize: Vector3, bcf: CFrame, bsize: Vector3): number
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
	local least = math.huge
	for _, n in axes do
		local ra = (math.abs(a[1]:Dot(n)) * asize.X + math.abs(a[2]:Dot(n)) * asize.Y + math.abs(a[3]:Dot(n)) * asize.Z) / 2
		local rb = (math.abs(b[1]:Dot(n)) * bsize.X + math.abs(b[2]:Dot(n)) * bsize.Y + math.abs(b[3]:Dot(n)) * bsize.Z) / 2
		local o = ra + rb - math.abs(d:Dot(n))
		if o <= 0 then
			return 0
		end
		least = math.min(least, o)
	end
	return least
end

type Box = { cf: CFrame, size: Vector3 }

local function touches(list: { Box }, cf: CFrame, size: Vector3, limit: number): boolean
	local reach = size.Magnitude / 2
	for _, b in list do
		if (b.cf.Position - cf.Position).Magnitude < reach + b.size.Magnitude / 2 and depth(cf, size, b.cf, b.size) > limit then
			return true
		end
	end
	return false
end

-- Every visible art part that is not paint on the floor: the other passes' art,
-- the dressed walls, and whatever this pass has built so far.
local solid: { Box } = {}

local function addSolid(inst: Instance)
	local floorY = ART.islandCenter().Y
	local list = inst:GetDescendants()
	table.insert(list, inst)
	for _, d in list do
		if d:IsA("BasePart") and d.Transparency < 1 and d.Material ~= Enum.Material.Concrete then
			local cf, h = d.CFrame, d.Size / 2
			local top = d.Position.Y + math.abs(cf.XVector.Y) * h.X + math.abs(cf.YVector.Y) * h.Y + math.abs(cf.ZVector.Y) * h.Z
			if top > floorY + FLOOR_INLAY then
				table.insert(solid, { cf = cf, size = d.Size })
			end
		end
	end
end

local function collectSolid()
	table.clear(solid)
	local root = workspace:FindFirstChild(ART.DRESS_ROOT_NAME)
	for _, pass in root:GetChildren() do
		if pass.Name ~= PASS then
			addSolid(pass)
		end
	end
	for _, wall in ART.island():GetChildren() do
		local owner = wall:GetAttribute("ArtPass")
		if wall:IsA("BasePart") and owner and owner ~= PASS and wall.Transparency < 1 and not wall.Name:match("^Floor") and not wall.Name:match("^Pit_Floor") then
			addSolid(wall)
		end
	end
end

-- Whether any part of a built unit passes into solid art.
local function clips(parts: { Instance }): boolean
	for _, d in parts do
		if d:IsA("BasePart") and d.Transparency < 1 and touches(solid, d.CFrame, d.Size, CLIP_DEPTH) then
			return true
		end
	end
	return false
end

local function unitModel(parent: Instance, name: string): Model
	local m = Instance.new("Model")
	m.Name = name
	m.Parent = parent
	return m
end

----------------------------------------------------------------------
-- Cave
----------------------------------------------------------------------
-- The rock's box stood upright on the floor: its frame (at floor level, turned
-- like the rock) and size.
local function upright(rock: BasePart): (CFrame, Vector3)
	local floorY = ART.islandCenter().Y
	local look = flat(rock.CFrame.LookVector).Unit
	local at = Vector3.new(rock.Position.X, floorY, rock.Position.Z)
	local top = rock.Position.Y + rock.Size.Y / 2
	return CFrame.lookAt(at, at + look), Vector3.new(rock.Size.X, top - floorY, rock.Size.Z)
end

-- The largest part of the box that stays clear of `hard` (with air) and of
-- `volume` (without) and rests on the floor or on something. Returns its cf and
-- size, or nil.
local function clearPart(frame: CFrame, full: Vector3, hard: { Box }, volume: { Box }): (CFrame?, Vector3?)
	local nx, ny, nz = math.ceil(full.X / STACK_CELL), math.ceil(full.Y / STACK_CELL), math.ceil(full.Z / STACK_CELL)
	local cell = Vector3.new(full.X / nx, full.Y / ny, full.Z / nz)
	-- sum[y][x][z]: occupied cells in layer y up to (x, z).
	local sum = {}
	for y = 1, ny do
		sum[y] = { [0] = table.create(nz, 0) }
		sum[y][0][0] = 0
		for x = 1, nx do
			sum[y][x] = { [0] = 0 }
			local run = 0
			for z = 1, nz do
				local cf = frame * CFrame.new(-full.X / 2 + (x - 0.5) * cell.X, (y - 0.5) * cell.Y, -full.Z / 2 + (z - 0.5) * cell.Z)
				if touches(hard, cf, cell + Vector3.one * (2 * STACK_AIR), 0) or touches(volume, cf, cell, 0) then
					run += 1
				end
				sum[y][x][z] = sum[y][x - 1][z] + run
			end
		end
		task.wait()
	end

	local function occupied(y, x0, x1, z0, z1): number
		local s = sum[y]
		return s[x1][z1] - s[x0 - 1][z1] - s[x1][z0 - 1] + s[x0 - 1][z0 - 1]
	end

	local best, bestVolume = nil, 0
	local minX, minZ, minY = math.ceil(STACK_MIN / cell.X), math.ceil(STACK_MIN / cell.Z), math.ceil(STACK_MIN / cell.Y)
	for x0 = 1, nx do
		for x1 = x0 + minX - 1, nx do
			for z0 = 1, nz do
				for z1 = z0 + minZ - 1, nz do
					local area = (x1 - x0 + 1) * (z1 - z0 + 1)
					local y = 1
					while y <= ny do
						if occupied(y, x0, x1, z0, z1) > 0 then
							y += 1
							continue
						end
						local top = y
						while top < ny and occupied(top + 1, x0, x1, z0, z1) == 0 do
							top += 1
						end
						local rests = y == 1 or occupied(y - 1, x0, x1, z0, z1) >= area * STACK_SUPPORT
						local value = area * (top - y + 1)
						if rests and top - y + 1 >= minY and value > bestVolume then
							bestVolume = value
							best = { x0, x1, y, top, z0, z1 }
						end
						y = top + 1
					end
				end
			end
		end
	end
	if not best then
		return nil, nil
	end
	local x0, x1, y0, y1, z0, z1 = table.unpack(best)
	local bottom = (y0 - 1) * cell.Y
	if y0 > 1 then
		bottom -= STACK_AIR -- sit on the support, do not hover over it
	end
	local size = Vector3.new((x1 - x0 + 1) * cell.X, y1 * cell.Y - bottom, (z1 - z0 + 1) * cell.Z)
	local centre = Vector3.new(-full.X / 2 + (x0 - 1 + x1) * cell.X / 2, bottom + size.Y / 2, -full.Z / 2 + (z0 - 1 + z1) * cell.Z / 2)
	return frame * CFrame.new(centre), size
end

-- One stack filling the box `cf` / `size`: piled cladding blocks, or a plain
-- block where the box is too small for one. Returns the number of blocks.
local function stack(model: Model, rock: BasePart, cf: CFrame, size: Vector3): number
	local unit = showcase("Cave_Cladding").PrimaryPart.Size
	local tiers = 1
	if size.Y / unit.Y > ART.FIT_MAX then
		tiers = if size.Y > THREE_TIERS_OVER then 3 else 2
	end
	local block = Vector3.new(size.X, size.Y / tiers, size.Z)
	local function fits(v: Vector3): boolean
		local scale = v / unit
		return math.min(scale.X, scale.Y, scale.Z) >= ART.FIT_MIN and math.max(scale.X, scale.Y, scale.Z) <= ART.FIT_MAX
	end

	if fits(block) then
		for i = 1, tiers do
			local inset = if i == 2 and fits(block - Vector3.new(TIER_INSET, 0, TIER_INSET)) then TIER_INSET else 0
			local shift = if inset > 0 then TIER_SHIFT else 0
			ART.place(PASS, KIT, "Cave_Cladding", rock, {
				at = cf * CFrame.new(shift, -size.Y / 2 + (i - 0.5) * block.Y, -shift),
				size = block - Vector3.new(inset, 0, inset),
				turn = if i % 2 == 0 then 90 else 0,
			}).Parent = model
		end
		return tiers
	end

	-- Skid, a recessed steel core showing as the gap lines, tiers, a top pad.
	local height = size.Y - SKID_HEIGHT - PAD_HEIGHT
	local count = math.clamp(math.floor((height + GAP_LINE) / (TIER_TARGET + GAP_LINE) + 0.5), 1, TIER_MAX)
	local tier = (height - GAP_LINE * (count - 1)) / count
	local bottom = -size.Y / 2
	local function slab(role: string, name: string, x: number, y0: number, y1: number, z: number, color: Color3?)
		ART.prim(model, {
			role = role,
			name = name,
			size = Vector3.new(x, y1 - y0, z),
			cf = cf * CFrame.new(0, bottom + (y0 + y1) / 2, 0),
			color = color,
		})
	end
	slab("GymSteel", "PlainSkid", size.X, 0, SKID_HEIGHT, size.Z)
	if count > 1 then
		slab("GymSteel", "PlainCore", size.X - 2 * CORE_INSET, SKID_HEIGHT, size.Y - PAD_HEIGHT - tier / 2, size.Z - 2 * CORE_INSET)
	end
	local shade = ART.shade("GymVinyl", rng:NextNumber(-0.03, 0.03))
	for i = 1, count do
		local y = SKID_HEIGHT + (i - 1) * (tier + GAP_LINE)
		local inX = if i % 2 == 0 then 2 * SIDE_INSET else 0
		local inZ = if i % 2 == 0 then 0 else 2 * SIDE_INSET
		slab("GymVinyl", "PlainTier", size.X - inX, y, y + tier, size.Z - inZ, shade)
	end
	slab("GymVinylLight", "PlainPad", size.X - 2 * CORE_INSET, size.Y - PAD_HEIGHT, size.Y, size.Z - 2 * CORE_INSET)
	return 0
end

local function cladding(folder: Folder, store: Model)
	-- What no stack may enter: the wall behind, the store, the other art.
	local hard: { Box } = table.clone(solid)
	for _, seg in ART.greybox("Ridge_Segment") do
		table.insert(hard, { cf = seg.CFrame, size = seg.Size })
	end
	local ref = store.PrimaryPart
	local floorFrame = ref.CFrame * CFrame.new(0, -ref.Size.Y / 2, 0)
	table.insert(hard, { cf = floorFrame * CFrame.new((STORE_MIN + STORE_MAX) / 2), size = STORE_MAX - STORE_MIN })
	for _, d in store:GetChildren() do
		if d:IsA("BasePart") and d ~= ref and d.Position.Y > floorFrame.Y + STORE_MAX.Y then
			table.insert(hard, { cf = d.CFrame, size = d.Size })
		end
	end
	local gate = ART.greybox("Gate_CaveRidge")[1]
	table.insert(hard, { cf = gate.CFrame, size = gate.Size + Vector3.one * (2 * (SHUTTER_CLEAR - STACK_AIR)) })
	local volume: { Box } = {}
	for _, v in volumes() do
		table.insert(volume, { cf = v.CFrame, size = v.Size })
	end

	local rocks = ART.greybox("Cave_Ridge_Rock")
	table.sort(rocks, function(a, b)
		local va, vb = a.Size.X * a.Size.Y * a.Size.Z, b.Size.X * b.Size.Y * b.Size.Z
		if va ~= vb then
			return va > vb
		end
		return a.Position.X < b.Position.X
	end)
	local used = { [0] = 0, [1] = 0, [2] = 0, [3] = 0 }
	local covered = 0
	for i, rock in rocks do
		local frame, full = upright(rock)
		local cf, size = clearPart(frame, full, hard, volume)
		if cf and size then
			local model = unitModel(folder, "CaveStack_" .. i)
			used[stack(model, rock, cf, size)] += 1
			table.insert(hard, { cf = cf, size = size })
			addSolid(model)
		else
			covered += 1
		end
		ART.hide(PASS, rock)
		task.wait()
	end
	table.insert(
		log,
		string.format(
			"cave stacks: %d of one block, %d of two, %d of three, %d plain; %d rocks with no clear room (inside the wall or store)",
			used[1], used[2], used[3], used[0], covered
		)
	)
end

----------------------------------------------------------------------
-- Rock collision faces a player can touch must have art within COVER_DIST;
-- bare patches get a flat vinyl panel.
----------------------------------------------------------------------
local function inside(part: BasePart, p: Vector3, grow: number): boolean
	local l = part.CFrame:PointToObjectSpace(p)
	local h = part.Size / 2
	return math.abs(l.X) < h.X + grow and math.abs(l.Y) < h.Y + grow and math.abs(l.Z) < h.Z + grow
end

local function collidable(): { BasePart }
	local found = {}
	for _, d in ART.island():GetDescendants() do
		if d:IsA("BasePart") and d.CanCollide and not d.Name:match("^Floor") then
			table.insert(found, d)
		end
	end
	return found
end

-- Ground cells a player can walk to from the court, round the store.
local function walkable(parts: { BasePart }, around: Vector3): (Vector3) -> boolean
	local center = ART.islandCenter()
	local x0, z0 = math.floor(around.X - WALK_AREA), math.floor(around.Z - WALK_AREA)
	local n = 2 * WALK_AREA
	local near = {}
	for _, p in parts do
		if (flat(p.Position) - flat(around)).Magnitude < WALK_AREA * 1.5 + p.Size.Magnitude / 2 then
			table.insert(near, { cf = p.CFrame, size = p.Size })
		end
	end
	local cellSize = Vector3.new(2 * PLAYER_RADIUS, 4, 2 * PLAYER_RADIUS)
	local state = {} -- key -> true reached, false blocked
	local queue = {}
	local function visit(i: number, k: number)
		if i < 0 or k < 0 or i >= n or k >= n then
			return
		end
		local key = i * n + k
		if state[key] ~= nil then
			return
		end
		local cf = CFrame.new(x0 + i + 0.5, center.Y + 3, z0 + k + 0.5)
		state[key] = not touches(near, cf, cellSize, 0)
		if state[key] then
			table.insert(queue, { i, k })
		end
	end
	-- Start from the point of the area nearest the middle of the court.
	visit(math.clamp(math.floor(center.X) - x0, 0, n - 1), math.clamp(math.floor(center.Z) - z0, 0, n - 1))
	assert(#queue > 0, "the walk search starts inside something")
	local head = 1
	while head <= #queue do
		local i, k = queue[head][1], queue[head][2]
		head += 1
		visit(i + 1, k)
		visit(i - 1, k)
		visit(i, k + 1)
		visit(i, k - 1)
	end
	return function(p: Vector3): boolean
		local i, k = math.floor(p.X) - x0, math.floor(p.Z) - z0
		return i >= 0 and k >= 0 and i < n and k < n and state[i * n + k] == true
	end
end

local function covered(p: Vector3): boolean
	for _, b in solid do
		local l = b.cf:PointToObjectSpace(p)
		local h = b.size / 2
		local c = Vector3.new(math.clamp(l.X, -h.X, h.X), math.clamp(l.Y, -h.Y, h.Y), math.clamp(l.Z, -h.Z, h.Z))
		if (l - c).Magnitude <= COVER_DIST then
			return true
		end
	end
	return false
end

local function panels(folder: Folder)
	local floorY = ART.islandCenter().Y
	local parts = collidable()
	local reached = walkable(parts, ART.greybox("Cave_Ridge_Roof")[1].Position)
	local sampled, bare, built = 0, 0, 0
	for r, rock in ART.greybox("Cave_Ridge_Rock") do
		local h = rock.Size / 2
		for f, axis in { Vector3.xAxis, -Vector3.xAxis, Vector3.zAxis, -Vector3.zAxis } do
			local side = axis:Cross(Vector3.yAxis)
			local width = 2 * math.abs(side:Dot(h))
			local nu, nv = math.ceil(width), math.ceil(rock.Size.Y)
			local du, dv = width / nu, rock.Size.Y / nv
			local function point(u: number, v: number): Vector3
				return rock.CFrame:PointToWorldSpace(axis * h + side * (-width / 2 + u * du) + Vector3.new(0, -h.Y + v * dv, 0))
			end
			local normal = rock.CFrame:VectorToWorldSpace(axis)
			local open = {} -- open[u][v]
			local count = 0
			for u = 1, nu do
				open[u] = {}
				for v = 1, nv do
					local p = point(u - 0.5, v - 0.5)
					local height = p.Y - floorY
					if height > 0.5 and height < REACH_HEIGHT and reached(p + flat(normal).Unit * (PLAYER_RADIUS + 0.5)) then
						local hidden = false
						for _, other in parts do
							if other ~= rock and inside(other, p, 0.05) then
								hidden = true
								break
							end
						end
						if not hidden then
							sampled += 1
							if not covered(p) then
								open[u][v] = true
								count += 1
							end
						end
					end
				end
			end
			if count == 0 then
				continue
			end
			bare += count
			local model = unitModel(folder, string.format("CavePanel_%d_%d", r, f))
			-- Greedy rectangles over the bare cells.
			for u = 1, nu do
				for v = 1, nv do
					if not open[u][v] then
						continue
					end
					local v1 = v
					while v1 < nv and open[u][v1 + 1] do
						v1 += 1
					end
					local u1 = u
					local function column(c: number): boolean
						for k = v, v1 do
							if not open[c][k] then
								return false
							end
						end
						return true
					end
					while u1 < nu and column(u1 + 1) do
						u1 += 1
					end
					for c = u, u1 do
						for k = v, v1 do
							open[c][k] = nil
						end
					end
					local middle = point((u - 1 + u1) / 2, (v - 1 + v1) / 2) - normal * (PANEL_THICK / 2)
					local size = Vector3.new((u1 - u + 1) * du, (v1 - v + 1) * dv, PANEL_THICK)
					ART.prim(model, {
						role = "GymVinyl",
						name = "Panel",
						size = size,
						cf = CFrame.fromMatrix(middle, rock.CFrame:VectorToWorldSpace(side), rock.CFrame.UpVector),
					})
					built += 1
				end
			end
			table.insert(log, string.format("bare face: rock %s face %d, %d of its samples", tostring(rock.Size), f, count))
		end
		task.wait()
	end
	table.insert(log, string.format("coverage: %d reachable face samples, %d bare, padded with %d panels", sampled, bare, built))
end

----------------------------------------------------------------------
-- Floor scatter: cones and dumbbells cloned from Dressing_Floor. Its painted
-- lines are left out, the court has its own. Scatter may stand up to 2.5 over the
-- floor (was 1.5; raised so a cone can be a cone): cover starts well above that.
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
				if (flat(rel.Position) - q.at).Magnitude < PIECE_REACH then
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

	local cones, bells = pieces("Cone"), pieces("Bell")
	local scatterRng = Random.new(SCATTER_SEED)
	local accepted: { Vector3 } = {}
	local rejected = 0
	for _ = 1, SCATTER_TRIES do
		if #accepted >= SCATTER_CLUSTERS then
			break
		end
		local r = scatterRng:NextNumber(SCATTER_MIN_RADIUS, SCATTER_MAX_RADIUS)
		local a = scatterRng:NextNumber(0, math.pi * 2)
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
		if not ok then
			continue
		end
		local hit = workspace:Raycast(Vector3.new(p.X, center.Y + 30, p.Z), Vector3.new(0, -60, 0), params)
		if not (hit and hit.Instance.Name == "Floor_Wedge" and math.abs(hit.Position.Y - center.Y) <= FLOOR_TOLERANCE) then
			continue
		end
		local at = Vector3.new(p.X, hit.Position.Y, p.Z)
		local i = #accepted + 1
		local list = if i % 3 == 0 then bells else cones
		local count = if i % 3 == 0 then 1 else scatterRng:NextInteger(1, 2)
		local first = scatterRng:NextInteger(1, #list)
		local cluster = unitModel(folder, "Scatter_" .. i)
		for n = 1, count do
			local foot = CFrame.new(at + Vector3.new((n - 1) * 2.4, SCATTER_LIFT, scatterRng:NextNumber(-0.8, 0.8)))
				* CFrame.Angles(0, rad(scatterRng:NextNumber(0, 360)), 0)
			for _, entry in list[first] do
				local part = entry.part:Clone()
				part.CFrame = foot * entry.rel
				part.Parent = cluster
			end
		end
		if clips(cluster:GetChildren()) then
			cluster:Destroy()
			rejected += 1
		else
			addSolid(cluster)
			table.insert(accepted, at)
		end
	end
	table.insert(log, string.format("scatter clusters %d (%d positions rejected for clipping)", #accepted, rejected))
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
				local model = drop(folder, "Floodlight", CFrame.lookAt(at, at - out), "Floodlight_" .. count)
				-- Stand clear of the wall cap, then brace the base back to the wall.
				local moved = 0
				while clips(model:GetDescendants()) and moved < 8 do
					moved += 0.25
					model:PivotTo(model:GetPivot() + out * 0.25)
				end
				local base = model:GetPivot()
				local struts = {}
				for _, side in { -1.8, 1.8 } do
					local from = CFrame.new((base * CFrame.new(side, 0, -2.2)).Position.X, at.Y - 4.55, (base * CFrame.new(side, 0, -2.2)).Position.Z)
					local length = 0
					while length < 10 and not touches(solid, CFrame.new(from.Position - out * (length + 0.2)), Vector3.one * 0.4, 0.05) do
						length += 0.1
					end
					if length > 0.1 and length < 10 then
						table.insert(struts, ART.prim(model, {
							role = "GymSteel",
							name = "WallStrut",
							size = Vector3.new(0.5, 0.5, length + 0.2),
							cf = CFrame.lookAt(from.Position - out * ((length + 0.2) / 2), from.Position - out * 10),
						}))
					end
				end
				table.insert(log, string.format("floodlight %d moved out %.2f, %d struts", count, moved, #struts))
				addSolid(model)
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
local function postBlocked(x: number, z: number, foot: number, head: number, width: number?): string?
	local gates = {}
	for _, p in ART.greybox("Gate_") do
		table.insert(gates, p)
	end
	local blockers = volumes()
	local half = width or 1.8 -- the cap's half width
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

-- Whether a post or column (its parts) stands within POST_LANDMARK_CLEAR of a
-- landmark. The landmarks keep their spots, so the ones on the island are read.
local function byLandmark(parts: { BasePart }): boolean
	local root = workspace:FindFirstChild(ART.DRESS_ROOT_NAME)
	local landmarks = root and root:FindFirstChild("Gym_POI")
	if not landmarks then
		return false
	end
	for _, d in landmarks:GetDescendants() do
		if d:IsA("BasePart") and d.Transparency < 1 then
			for _, own in parts do
				if depth(own.CFrame, own.Size + Vector3.one * (2 * POST_LANDMARK_CLEAR), d.CFrame, d.Size) > 0 then
					return true
				end
			end
		end
	end
	return false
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

-- Highest solid art under a post's footprint: the wall cap it stands on.
local function artTop(x: number, z: number, floor: number): number?
	local best
	for _, b in solid do
		local h = b.size / 2
		local cf = b.cf
		local top = cf.Y + math.abs(cf.XVector.Y) * h.X + math.abs(cf.YVector.Y) * h.Y + math.abs(cf.ZVector.Y) * h.Z
		if top < floor + 30 and top > (best or floor + POST_MIN_RIDGE - 4) then
			-- A thin slab just under the top, over the post's footprint.
			if depth(cf, b.size, CFrame.new(x, top - 0.05, z), Vector3.new(2.6, 0.1, 2.6)) > 0 then
				best = top
			end
		end
	end
	return best
end

-- A post and cap at (x, z), or nil where it would pass through the wall art.
local function post(folder: Folder, x: number, z: number, floor: number): (BasePart?, number?)
	local top = artTop(x, z, floor)
	if not top then
		return nil, nil
	end
	local foot = top - POST_SINK
	local source = showcase("Roof_Truss")
	local shaft = (source:FindFirstChild("Post_L") :: BasePart):Clone()
	local cap = (source:FindFirstChild("Post_L_Cap") :: BasePart):Clone()
	local head = floor + TRUSS_TOP
	shaft.Size = Vector3.new(shaft.Size.X, head - foot, shaft.Size.Z)
	shaft.CFrame = CFrame.new(x, (foot + head) / 2, z)
	shaft.Name = "Post"
	cap.CFrame = CFrame.new(x, head + cap.Size.Y / 2, z)
	cap.Name = "Post_Cap"
	if clips({ shaft, cap }) then
		shaft:Destroy()
		cap:Destroy()
		return nil, nil
	end
	shaft.Parent = folder
	cap.Parent = folder
	return shaft, foot
end

-- Slides each pendant lamp of a line along its chord until it is clear.
local function clearLamps(line: Instance)
	local lamps: { [number]: { BasePart } } = {}
	for _, d in line:GetChildren() do
		if d:IsA("BasePart") and d.Name:match("^Lamp") then
			local key = math.floor(d.Position.X + 0.5)
			lamps[key] = lamps[key] or {}
			table.insert(lamps[key], d)
		end
	end
	for x, list in lamps do
		if not clips(list) then
			continue
		end
		local at = 0
		for _, shift in LAMP_SHIFTS do
			for _, d in list do
				d.CFrame += Vector3.new(shift - at, 0, 0)
			end
			at = shift
			if not clips(list) then
				break
			end
		end
		table.insert(log, string.format("lamp at x %d slid %+d along its chord%s", x, at, if clips(list) then " (STILL CLIPS)" else ""))
	end
end

-- Ends a truss line that has no timber post: a short drop over the chord end,
-- from x = `a` to x = `b`.
local function hanger(folder: Folder, a: number, b: number, z: number, floor: number)
	local head = floor + TRUSS_TOP
	local foot = floor + HANGER_FOOT
	local width = math.abs(b - a)
	ART.prim(folder, {
		role = "GymTimber",
		name = "Hanger",
		size = Vector3.new(width, head - foot, 2.8),
		cf = CFrame.new((a + b) / 2, (foot + head) / 2, z),
		shadow = false,
	})
	ART.prim(folder, {
		role = "GymTimberDark",
		name = "Hanger_Cap",
		size = Vector3.new(width + 1, 0.8, 3.6),
		cf = CFrame.new((a + b) / 2, head + 0.4, z),
		shadow = false,
	})
end

-- What a column standing at (x, z) rests on: the highest art under its plate,
-- or the floor.
local function restOn(x: number, z: number, floor: number): number
	local best = floor
	for _, b in solid do
		local h = b.size / 2
		local cf = b.cf
		local top = cf.Y + math.abs(cf.XVector.Y) * h.X + math.abs(cf.YVector.Y) * h.Y + math.abs(cf.ZVector.Y) * h.Z
		if top > best and top < floor + 30 then
			if depth(cf, b.size, CFrame.new(x, top - 0.05, z), Vector3.new(PLATE_WIDTH, 0.1, PLATE_WIDTH)) > 0 then
				best = top
			end
		end
	end
	return best
end

-- A slim steel column near the line's end at `lineX`, as far behind the benches
-- as is clear. Returns its x and foot, or nil and why.
local function column(folder: Folder, lineX: number, outward: number, z: number, floor: number): (number?, number?, string?)
	local head = floor + HANGER_FOOT
	local why = "no clear spot"
	for step = 0, math.floor((COLUMN_OUT - COLUMN_IN) / COLUMN_STEP) do
		local x = lineX + outward * (COLUMN_OUT - step * COLUMN_STEP)
		local foot = restOn(x, z, floor)
		local blocked = postBlocked(x, z, foot, head, PLATE_WIDTH / 2)
		if blocked then
			why = blocked
			continue
		end
		local plate = ART.prim(folder, {
			role = "GymSteelLight",
			name = "Column_Foot",
			size = Vector3.new(PLATE_WIDTH, PLATE_HEIGHT, PLATE_WIDTH),
			cf = CFrame.new(x, foot + PLATE_HEIGHT / 2, z),
			shadow = false,
		})
		local shaft = ART.prim(folder, {
			role = "GymSteel",
			name = "Column",
			size = Vector3.new(COLUMN_WIDTH, head - foot - PLATE_HEIGHT, COLUMN_WIDTH),
			cf = CFrame.new(x, (foot + PLATE_HEIGHT + head) / 2, z),
			shadow = false,
		})
		if not clips({ plate, shaft }) then
			if byLandmark({ plate, shaft }) then
				plate:Destroy()
				shaft:Destroy()
				return nil, nil, "within " .. POST_LANDMARK_CLEAR .. " of a landmark"
			end
			return x, foot, nil
		end
		plate:Destroy()
		shaft:Destroy()
	end
	return nil, nil, why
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

		local line = unitModel(folder, "Truss_" .. i)
		local x = west
		for n = 1, count do
			local len = SPAN * (if n == count then last else 1)
			span(line, CFrame.new(x + len / 2, center.Y, z), len)
			x += len
		end
		clearLamps(line)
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
			local stood, footY, moved = nil, nil, 0
			if not why then
				local inward = if e[1] == "west" then 1 else -1
				for _, shift in POST_SHIFTS do
					local postX = e[2] + inward * shift
					if not postBlocked(postX, z, top :: number, center.Y + TRUSS_TOP) then
						stood, footY = post(line, postX, z, center.Y)
						if stood then
							moved = shift
							break
						end
					end
				end
				if not stood then
					why = "no spot within reach clear of the wall fittings"
				end
			end
			if stood then
				local cap
				for _, d in line:GetChildren() do
					if d.Name == "Post_Cap" and math.abs(d.Position.X - stood.Position.X) < 0.1 then
						cap = d
					end
				end
				if byLandmark({ stood, cap :: BasePart }) then
					stood:Destroy();
					(cap :: BasePart):Destroy()
					stood = nil
					why = "within " .. POST_LANDMARK_CLEAR .. " of a landmark"
				end
			end
			if stood then
				table.insert(
					notes,
					string.format("%s post at x %+.1f z %+.1f, foot +%.1f, shifted %.1f", e[1], stood.Position.X - center.X, offset, (footY :: number) - center.Y, moved)
				)
			else
				local outward = if e[1] == "west" then -1 else 1
				local head0, head1 = e[2] - 1.3, e[2] + 1.3
				local note = e[1] .. " hanger: " .. (why :: string)
				if COLUMN_LINES[offset] then
					local lineX = e[2] + outward * POST_INSET
					local columnX, foot, blocked = column(line, lineX, outward, z, center.Y)
					if columnX then
						local far = columnX + outward * 0.8
						local near = e[2] - outward * 1.3
						head0, head1 = math.min(far, near), math.max(far, near)
						note = string.format(
							"%s column at x %+.1f z %+.1f, foot +%.1f (%s)",
							e[1], columnX - center.X, offset, (foot :: number) - center.Y, why :: string
						)
					else
						note ..= "; no column: " .. (blocked :: string)
					end
				end
				hanger(line, head0, head1, z, center.Y)
				table.insert(notes, note)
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

	collectSolid()
	addSolid(ART.dressFolder(PASS))

	-- Equipment store over the roof's box, the rest of the shell hidden.
	local caveRoof = ART.greybox("Cave_Ridge_Roof")[1]
	local store = ART.place(PASS, KIT, "Cave_Outcrop", caveRoof, {
		at = caveRoof.CFrame * CFrame.new(0, -7, 0), -- roof is 14..18 of an 18 high box
		size = Vector3.new(40, 18, 36),
	})
	for _, prefix in { "Cave_Ridge_Back", "Cave_Ridge_Jamb", "Cave_Ridge_Side" } do
		for _, p in ART.greybox(prefix) do
			ART.hide(PASS, p)
		end
	end
	-- Floodlights before the stacks, so the stacks make room for them.
	addSolid(store)
	floodlights(folder)
	cladding(folder, store)
	panels(folder)
	task.wait()

	-- Ready room, on a copy of the island that still has one.
	local room = ART.readyRoom()
	for _, d in if room then room:GetDescendants() else {} do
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

	scatter(folder)
	task.wait()

	for i, p in PLANES do
		local a = rad(p[2])
		local pos = center + Vector3.new(math.cos(a) * p[3], p[4], math.sin(a) * p[3])
		drop(folder, p[1], CFrame.new(pos) * CFrame.Angles(0, rad(p[5]), 0) * CFrame.Angles(0, 0, rad(p[6])), p[1] .. "_" .. i)
	end

	roof(folder)
end)

local total, roofParts = 0, 0
local folder = ART.dressFolder(PASS)
for _, d in folder:GetDescendants() do
	if d:IsA("BasePart") and d.Name ~= "GreyboxRef" then
		total += 1
		local unit: Instance = d
		while unit.Parent ~= folder do
			unit = unit.Parent :: Instance
		end
		if unit.Name:match("^Truss_") then
			roofParts += 1
		end
	end
end
return result .. "\n" .. table.concat(log, "\n") .. string.format("\nparts: pass %d, roof %d", total, roofParts)
