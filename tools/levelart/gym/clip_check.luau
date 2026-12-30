-- Clip check: finds art on the island that passes through other art.
-- Read-only. Run like any level-art file (Edit datamodel):
--   return require(game.ServerStorage.LevelArtRun:Clone())("gym/clip_check.luau")
--
-- Art does not collide or answer queries, so this is box maths: every visible
-- art part is treated as its oriented box and tested against the parts of other
-- UNITS with a separating-axis test. A unit is one object a player would name:
--   * a Model directly under a pass folder (Workspace.IslandReviewArt.<pass>)
--   * loose parts directly under a pass folder, grouped by name up to the
--     first number in it (Pencil_8_Cone_2 belongs to Pencil_8)
--   * a dressed greybox wall plus its Deco_ / Seam_ children
-- Parts of the same unit are never compared, so wrap every stack, pile or
-- built piece in its own Model or it will be compared part by part.
--
-- Not reported, because they are meant to be buried in each other:
--   * two Concrete parts (the slab, the pits' broken edge)
--   * a Concrete part against anything (plinths and footings sit in walls)
-- Balls, cylinders and wedges are tested as their boxes, so a round or sloped
-- part can be reported when only its box corner is inside: check those by eye.
local ART = require(game.ServerStorage.LevelArtPrelude:Clone())

local MIN_DEPTH = 0.25 -- studs of penetration before a pair is reported
local CELL = 24 -- spatial hash cell, studs
local MAX_SPAN = 6 -- a part spanning more cells than this per axis is skipped (the court's boards)
local MAX_LINES = 120
local YIELD_EVERY = 40 -- cells between task.wait() calls

local root = workspace:FindFirstChild(ART.DRESS_ROOT_NAME)
assert(root, "no dressed art on the island")
local island = ART.island()

type Item = { p: BasePart, c: Vector3, ax: { Vector3 }, h: { number }, ext: Vector3, unit: string }
local items: { Item } = {}

local function add(part: BasePart, unit: string)
	if part.Transparency >= 1 or part.Material == Enum.Material.Concrete then
		return
	end
	local cf, h = part.CFrame, part.Size / 2
	local ax = { cf.XVector, cf.YVector, cf.ZVector }
	local function reach(pick: (Vector3) -> number): number
		return math.abs(pick(ax[1])) * h.X + math.abs(pick(ax[2])) * h.Y + math.abs(pick(ax[3])) * h.Z
	end
	table.insert(items, {
		p = part,
		c = cf.Position,
		ax = ax,
		h = { h.X, h.Y, h.Z },
		ext = Vector3.new(
			reach(function(v) return v.X end),
			reach(function(v) return v.Y end),
			reach(function(v) return v.Z end)
		),
		unit = unit,
	})
end

local function at(position: Vector3): string
	return string.format("@%d,%d", math.floor(position.X), math.floor(position.Z))
end

for _, pass in root:GetChildren() do
	for _, d in pass:GetDescendants() do
		if d:IsA("BasePart") then
			local node: Instance = d
			while node.Parent ~= pass do
				node = node.Parent :: Instance
			end
			if node:IsA("Model") then
				add(d, pass.Name .. "/" .. node.Name .. at(node:GetPivot().Position))
			else
				-- Pencil_8_Cone_2 and Pencil_8_Point_1 are one pencil: group loose
				-- parts by their name up to its first number.
				add(d, pass.Name .. "/loose:" .. (d.Name:match("^(.-_%d+)") or d.Name))
			end
		end
	end
end
for _, wall in island:GetChildren() do
	if
		wall:IsA("BasePart")
		and wall:GetAttribute("ArtPass")
		and wall.Transparency < 1
		and not wall.Name:match("^Floor")
		and not wall.Name:match("^Pit_Floor")
	then
		local unit = "wall/" .. wall.Name .. at(wall.Position)
		add(wall, unit)
		for _, child in wall:GetChildren() do
			if child:IsA("BasePart") then
				add(child, unit)
			end
		end
	end
end

-- Penetration depth of two oriented boxes: the smallest overlap over the 15
-- separating axes, or 0 if any axis separates them.
local function depth(a: Item, b: Item): number
	local t = b.c - a.c
	local least = math.huge
	local function overlaps(axis: Vector3): boolean
		local m = axis.Magnitude
		if m < 1e-4 then
			return true
		end
		axis /= m
		local ra = math.abs(a.ax[1]:Dot(axis)) * a.h[1] + math.abs(a.ax[2]:Dot(axis)) * a.h[2] + math.abs(a.ax[3]:Dot(axis)) * a.h[3]
		local rb = math.abs(b.ax[1]:Dot(axis)) * b.h[1] + math.abs(b.ax[2]:Dot(axis)) * b.h[2] + math.abs(b.ax[3]:Dot(axis)) * b.h[3]
		local o = ra + rb - math.abs(t:Dot(axis))
		if o <= 0 then
			return false
		end
		least = math.min(least, o)
		return true
	end
	for i = 1, 3 do
		if not overlaps(a.ax[i]) or not overlaps(b.ax[i]) then
			return 0
		end
	end
	for i = 1, 3 do
		for j = 1, 3 do
			if not overlaps(a.ax[i]:Cross(b.ax[j])) then
				return 0
			end
		end
	end
	return least
end

local grid: { [number]: { number } } = {}
local skipped = 0
for index, it in items do
	local x0, x1 = math.floor((it.c.X - it.ext.X) / CELL), math.floor((it.c.X + it.ext.X) / CELL)
	local z0, z1 = math.floor((it.c.Z - it.ext.Z) / CELL), math.floor((it.c.Z + it.ext.Z) / CELL)
	if x1 - x0 > MAX_SPAN or z1 - z0 > MAX_SPAN then
		skipped += 1
		continue
	end
	for x = x0, x1 do
		for z = z0, z1 do
			local key = x * 4096 + z
			grid[key] = grid[key] or {}
			table.insert(grid[key], index)
		end
	end
end

type Hit = { count: number, depth: number, where: Vector3?, parts: string? }
local hits: { [string]: Hit } = {}
local seen: { [number]: boolean } = {}
local cells = 0
for _, cell in grid do
	for i = 1, #cell do
		local a = items[cell[i]]
		for j = i + 1, #cell do
			local b = items[cell[j]]
			if a.unit == b.unit then
				continue
			end
			local lo, hi = math.min(cell[i], cell[j]), math.max(cell[i], cell[j])
			local key = lo * 100000 + hi
			if seen[key] then
				continue
			end
			seen[key] = true
			if math.abs(a.c.Y - b.c.Y) > a.ext.Y + b.ext.Y then
				continue
			end
			local d = depth(a, b)
			if d > MIN_DEPTH then
				local name = if a.unit < b.unit then a.unit .. "  X  " .. b.unit else b.unit .. "  X  " .. a.unit
				local hit = hits[name]
				if not hit then
					hit = { count = 0, depth = 0 }
					hits[name] = hit
				end
				hit.count += 1
				if d > hit.depth then
					hit.depth = d
					hit.where = (a.c + b.c) / 2
					hit.parts = a.p.Name .. " / " .. b.p.Name
				end
			end
		end
	end
	cells += 1
	if cells % YIELD_EVERY == 0 then
		task.wait()
	end
end

local list: { { name: string, hit: Hit } } = {}
for name, hit in hits do
	table.insert(list, { name = name, hit = hit })
end
table.sort(list, function(x, y)
	return x.hit.depth > y.hit.depth
end)

local lines = {
	string.format("clip check: %d parts tested, %d too large to test, %d unit pairs clip", #items, skipped, #list),
}
for i = 1, math.min(#list, MAX_LINES) do
	local hit = list[i].hit
	local where = hit.where :: Vector3
	table.insert(
		lines,
		string.format(
			"%.1f deep, %d part pairs | %s | worst: %s at (%.0f, %.0f, %.0f)",
			hit.depth,
			hit.count,
			list[i].name,
			hit.parts,
			where.X,
			where.Y,
			where.Z
		)
	)
end
if #list > MAX_LINES then
	table.insert(lines, string.format("... and %d more", #list - MAX_LINES))
end
return table.concat(lines, "\n")
