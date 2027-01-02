--!strict

----------------------------------------------------------------------
-- arena_copy_matches_a_clone — a copy made in pieces misses nothing
----------------------------------------------------------------------
-- The boss island copied by ArenaCopy has the same instances, in the same
-- places, with the same tags and arena id as one cloned whole and moved. And a
-- template whose pieces are welded to each other is not split.
-- A place without the island is skipped.
----------------------------------------------------------------------

local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")

local Arena = require(ReplicatedStorage.Shared.GameMode.Arena)
local TestConstants = require(ReplicatedStorage.TestHarness.TestConstants)
local ArenaCopy = require(ServerScriptService.Server.Arena.ArenaCopy)
local ArenaInstancer = require(ServerScriptService.Server.Arena.ArenaInstancer)
local ArenaTemplate = require(ServerScriptService.Server.Arena.ArenaTemplate)

local TEMPLATE = "BossIsland"
local COPY_ID = "CopyTest"
local OFFSET = Vector3.new(1700, 0, -340)
-- Two pivots this close are the same place.
local SAME_PLACE_STUDS = 0.05

local function signature(instance: Instance, root: Instance): string
	local path = instance.Name
	local parent = instance.Parent
	while parent and parent ~= root do
		path = parent.Name .. "/" .. path
		parent = parent.Parent
	end
	local tags = CollectionService:GetTags(instance)
	table.sort(tags)
	return table.concat({ path, instance.ClassName, table.concat(tags, ","),
		tostring(instance:GetAttribute(Arena.ID_ATTRIBUTE)) }, "|")
end

-- Where each kind of instance stands; zero for what has no place of its own.
local function census(root: Instance): { [string]: { Vector3 } }
	local places: { [string]: { Vector3 } } = {}
	for _, instance in root:GetDescendants() do
		local key = signature(instance, root)
		local list = places[key] or {}
		places[key] = list
		table.insert(list, if instance:IsA("PVInstance") then instance:GetPivot().Position else Vector3.zero)
	end
	return places
end

-- Takes `wanted` out of `places`; false when it is not there.
local function take(places: { Vector3 }, wanted: Vector3): boolean
	for index, place in places do
		if (place - wanted).Magnitude < SAME_PLACE_STUDS then
			table.remove(places, index)
			return true
		end
	end
	return false
end

local function checkWelded(): string?
	local template = Instance.new("Model")
	local a, b = Instance.new("Part"), Instance.new("Part")
	a.Parent, b.Parent = template, template
	if not ArenaCopy.canSplit(template) then
		return "loose parts were not split"
	end
	local weld = Instance.new("WeldConstraint")
	weld.Part0, weld.Part1 = a, b
	weld.Parent = a
	local split = ArenaCopy.canSplit(template)
	template:Destroy()
	return if split then "two pieces welded together were split" else nil
end

return {
	name = "arena_copy_matches_a_clone",

	verify = function(ctx: any): (boolean | "SKIP", string?)
		local problem = checkWelded()
		if problem then
			return false, problem
		end
		local template = ArenaInstancer.findTemplate(TEMPLATE)
		if not template then
			return TestConstants.SKIP, "no boss island in this place"
		end
		local canSplit, culprit = ArenaCopy.canSplit(template)
		if not canSplit then
			return false, "the boss island cannot be split: " .. tostring(culprit)
		end

		local whole = template:Clone()
		ctx.whole = whole
		ArenaTemplate.stamp(whole, COPY_ID)
		whole:PivotTo(whole:GetPivot() + OFFSET)

		-- Outside Workspace, so nothing takes it for an arena.
		local home = Instance.new("Folder")
		ctx.home = home
		local pieces = ArenaCopy.shell(template)
		ArenaCopy.fill(template, pieces, COPY_ID, OFFSET, home, function() end)

		if (pieces:GetPivot().Position - whole:GetPivot().Position).Magnitude > SAME_PLACE_STUDS then
			return false, "the two copies have different pivots"
		end
		for name, value in whole:GetAttributes() do
			if pieces:GetAttribute(name) ~= value then
				return false, "the two copies differ in attribute " .. name
			end
		end
		local expected, actual = census(whole), census(pieces)
		for key, places in expected do
			for _, place in places do
				if not take(actual[key] or {}, place) then
					return false, string.format("no %s at %s", key, tostring(place))
				end
			end
		end
		for key, places in actual do
			if #places > 0 then
				return false, "the copy made in pieces has an extra " .. key
			end
		end
		return true, nil
	end,

	teardown = function(ctx: any)
		if ctx.whole then
			ctx.whole:Destroy()
		end
		if ctx.home then
			ctx.home:Destroy()
		end
	end,
}
