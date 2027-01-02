--!strict

----------------------------------------------------------------------
-- MemoryOrderedStore — an ordered data store that forgets
----------------------------------------------------------------------
-- What the boards use in Studio, and the store tests run against. It has the
-- parts of OrderedDataStore that Leaderboards calls, in the same shape.
----------------------------------------------------------------------

local MemoryOrderedStore = {}
MemoryOrderedStore.__index = MemoryOrderedStore

export type Item = { key: string, value: number }

export type MemoryOrderedStore = typeof(setmetatable({} :: { values: { [string]: number } }, MemoryOrderedStore))

local named: { [string]: MemoryOrderedStore } = {}

function MemoryOrderedStore.new(): MemoryOrderedStore
	return setmetatable({ values = {} }, MemoryOrderedStore)
end

-- The same store for the same name, as DataStoreService does it.
function MemoryOrderedStore.named(name: string): MemoryOrderedStore
	local store = named[name]
	if not store then
		store = MemoryOrderedStore.new()
		named[name] = store
	end
	return store
end

function MemoryOrderedStore.UpdateAsync(
	self: MemoryOrderedStore,
	key: string,
	transform: (old: number?) -> number?
): number?
	local value = transform(self.values[key])
	if value == nil then
		return nil -- nothing is written, as in the real one
	end
	assert(value % 1 == 0, "ordered data stores hold integers only")
	self.values[key] = value
	return value
end

function MemoryOrderedStore.RemoveAsync(self: MemoryOrderedStore, key: string)
	self.values[key] = nil
end

-- One page; the boards never ask for a second.
function MemoryOrderedStore.GetSortedAsync(
	self: MemoryOrderedStore,
	ascending: boolean,
	pageSize: number,
	minValue: number?,
	maxValue: number?
): { GetCurrentPage: (self: any) -> { Item } }
	local items: { Item } = {}
	for key, value in self.values do
		if (minValue == nil or value >= minValue) and (maxValue == nil or value <= maxValue) then
			table.insert(items, { key = key, value = value })
		end
	end
	table.sort(items, function(a: Item, b: Item): boolean
		if a.value == b.value then
			return a.key < b.key
		end
		return (a.value < b.value) == ascending
	end)
	local page = table.move(items, 1, math.min(pageSize, #items), 1, {})
	return {
		GetCurrentPage = function(_: any): { Item }
			return page
		end,
	}
end

return MemoryOrderedStore
