--!strict

----------------------------------------------------------------------
-- arena_grid_allocates_lowest_free — ArenaGrid (pure)
----------------------------------------------------------------------
-- Lowest free cell first, no two cells closer than the stride, the cap, and
-- a released cell quarantined before it is reused.
----------------------------------------------------------------------

local ServerScriptService = game:GetService("ServerScriptService")

local ArenaGrid = require(ServerScriptService.Server.Arena.ArenaGrid)
local ArenaInstancerConstants = require(ServerScriptService.Server.Arena.ArenaInstancerConstants)

local ORIGIN = Vector3.new(-600, 203, -600)
local STRIDE = 500
local COLUMNS = 6
local CAP = 8
local QUARANTINE_SEC = 15
local T0 = 100
-- The I0 spike's bounds for the real grid: 64 cells, all beyond this Z.
local LIVE_CELLS = 64
local NEAREST_ROW_Z = -1600

return {
	name = "arena_grid_allocates_lowest_free",

	verify = function(_ctx: any): (boolean, string?)
		local grid = ArenaGrid.new({
			origin = ORIGIN, stride = STRIDE, columns = COLUMNS, cap = CAP, quarantineSec = QUARANTINE_SEC,
		})

		for expected = 0, CAP - 1 do
			local cell = grid:allocate(T0)
			if cell ~= expected then
				return false, string.format("allocation %d gave cell %s", expected, tostring(cell))
			end
		end
		if grid:allocate(T0) ~= nil then
			return false, "a cell was allocated beyond the cap"
		end

		if grid:positionOf(0) ~= ORIGIN then
			return false, "cell 0 is not at the origin"
		end
		if grid:positionOf(1) ~= ORIGIN + Vector3.new(STRIDE, 0, 0)
			or grid:positionOf(2) ~= ORIGIN - Vector3.new(STRIDE, 0, 0)
		then
			return false, "columns do not alternate around the origin"
		end
		if grid:positionOf(COLUMNS) ~= ORIGIN - Vector3.new(0, 0, STRIDE) then
			return false, "the second row is not one stride toward -Z"
		end
		for a = 0, CAP - 1 do
			for b = a + 1, CAP - 1 do
				if (grid:positionOf(a) - grid:positionOf(b)).Magnitude < STRIDE then
					return false, string.format("cells %d and %d are closer than the stride", a, b)
				end
			end
		end

		local live = ArenaGrid.new({
			origin = ArenaInstancerConstants.GRID_ORIGIN,
			stride = ArenaInstancerConstants.CELL_STRIDE_STUDS,
			columns = ArenaInstancerConstants.GRID_COLUMNS,
			cap = LIVE_CELLS,
			quarantineSec = QUARANTINE_SEC,
		})
		local taken: { [Vector3]: boolean } = {}
		for cell = 0, LIVE_CELLS - 1 do
			local position = live:positionOf(cell)
			if position.Z > NEAREST_ROW_Z or taken[position] then
				return false, string.format("live cell %d is at %s", cell, tostring(position))
			end
			taken[position] = true
		end

		grid:release(5, T0)
		grid:release(2, T0)
		if grid:stateOf(2, T0 + 1) ~= "Quarantined" or grid:allocate(T0 + 1) ~= nil then
			return false, "a released cell was not quarantined"
		end
		local later = T0 + QUARANTINE_SEC
		if grid:stateOf(2, later) ~= "Free" then
			return false, "the quarantine did not end"
		end
		local first, second = grid:allocate(later), grid:allocate(later)
		if first ~= 2 or second ~= 5 then
			return false, string.format("after quarantine got %s then %s, expected 2 then 5",
				tostring(first), tostring(second))
		end
		return true, nil
	end,
}
