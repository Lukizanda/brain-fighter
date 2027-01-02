--!strict

----------------------------------------------------------------------
-- MemoryHashMap — a memory store hash map that lives in this server
----------------------------------------------------------------------
-- What the teammates use in Studio, and what tests run against. It has the
-- parts of MemoryStoreHashMap that TeamMates calls, in the same shape. Entries
-- do not expire; `expiries` keeps what was asked for.
----------------------------------------------------------------------

local MemoryHashMap = {}
MemoryHashMap.__index = MemoryHashMap

export type MemoryHashMap = typeof(setmetatable(
	{} :: { values: { [string]: any }, expiries: { [string]: number } },
	MemoryHashMap
))

local named: { [string]: MemoryHashMap } = {}

function MemoryHashMap.new(): MemoryHashMap
	return setmetatable({ values = {}, expiries = {} }, MemoryHashMap)
end

-- The same map for the same name, as MemoryStoreService does it.
function MemoryHashMap.named(name: string): MemoryHashMap
	local map = named[name]
	if not map then
		map = MemoryHashMap.new()
		named[name] = map
	end
	return map
end

function MemoryHashMap.GetAsync(self: MemoryHashMap, key: string): any
	return self.values[key]
end

function MemoryHashMap.UpdateAsync(self: MemoryHashMap, key: string, transform: (old: any) -> any, expirySec: number): any
	local value = transform(self.values[key])
	if value == nil then
		return nil -- nothing is written, as in the real one
	end
	self.values[key] = value
	self.expiries[key] = expirySec
	return value
end

function MemoryHashMap.RemoveAsync(self: MemoryHashMap, key: string)
	self.values[key] = nil
	self.expiries[key] = nil
end

return MemoryHashMap
