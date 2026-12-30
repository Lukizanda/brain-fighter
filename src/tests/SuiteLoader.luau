--!strict

----------------------------------------------------------------------
-- SuiteLoader
----------------------------------------------------------------------
-- The tests in a suite folder. A ModuleScript that fails to load, or gives
-- something that is not a test, comes back as an entry with a `loadError`,
-- which TestRunner reports as a failure under the file's name: a broken test
-- file must turn the run red, not shrink it.
----------------------------------------------------------------------

local SuiteLoader = {}

function SuiteLoader.collect(folder: Instance): { any }
	local tests: { any } = {}
	for _, child in folder:GetChildren() do
		if not child:IsA("ModuleScript") then
			continue
		end
		local ok, result = pcall(require, child)
		if ok and type(result) == "table" and result.name then
			table.insert(tests, result)
		else
			table.insert(tests, {
				name = child.Name,
				loadError = if ok
					then "not a test module (no .name)"
					else "failed to load: " .. tostring(result),
			})
		end
	end
	return tests
end

return SuiteLoader
