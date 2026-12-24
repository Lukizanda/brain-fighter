--!strict

----------------------------------------------------------------------
-- ArenaGrid
----------------------------------------------------------------------
-- Which grid cells are taken, quarantined or free, where each cell is, and
-- how many there may be. Pure: no instances, and the caller passes the time,
-- so a test needs neither.
--
-- Cells are numbered from 0. Columns alternate around the origin's X
-- (0, +1, -1, +2, -2, +3 strides) and rows grow toward -Z. The lowest free
-- cell is always taken, which keeps normal play near cell 0.
----------------------------------------------------------------------

export type Config = {
	origin: Vector3,
	stride: number,
	columns: number,
	-- Number of cells that exist. Quarantined cells count against it.
	cap: number,
	quarantineSec: number,
}

export type CellState = "Free" | "Live" | "Quarantined"

local ArenaGrid = {}
ArenaGrid.__index = ArenaGrid

export type ArenaGrid = typeof(setmetatable(
	{} :: {
		_config: Config,
		_live: { [number]: boolean },
		-- Cell -> the time it becomes free again.
		_quarantine: { [number]: number },
	},
	ArenaGrid
))

function ArenaGrid.new(config: Config): ArenaGrid
	return setmetatable({
		_config = config,
		_live = {},
		_quarantine = {},
	}, ArenaGrid)
end

function ArenaGrid.stateOf(self: ArenaGrid, cell: number, now: number): CellState
	if self._live[cell] then
		return "Live"
	end
	local freeAt = self._quarantine[cell]
	if freeAt ~= nil and now < freeAt then
		return "Quarantined"
	end
	return "Free"
end

-- Takes the lowest free cell. nil at the cap.
function ArenaGrid.allocate(self: ArenaGrid, now: number): number?
	for cell = 0, self._config.cap - 1 do
		if self:stateOf(cell, now) == "Free" then
			self._quarantine[cell] = nil
			self._live[cell] = true
			return cell
		end
	end
	return nil
end

-- Gives a live cell back; it stays quarantined before it can be taken again.
function ArenaGrid.release(self: ArenaGrid, cell: number, now: number)
	if not self._live[cell] then
		return
	end
	self._live[cell] = nil
	self._quarantine[cell] = now + self._config.quarantineSec
end

function ArenaGrid.positionOf(self: ArenaGrid, cell: number): Vector3
	local columns = self._config.columns
	local column = cell % columns
	local row = cell // columns
	-- 0, +1, -1, +2, -2, ...
	local offset = if column % 2 == 1 then (column + 1) // 2 else -(column // 2)
	return self._config.origin + Vector3.new(offset * self._config.stride, 0, -row * self._config.stride)
end

return ArenaGrid
