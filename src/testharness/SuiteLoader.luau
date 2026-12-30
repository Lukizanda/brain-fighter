--!strict

----------------------------------------------------------------------
-- SuiteLoader
----------------------------------------------------------------------
-- Which suite folders a run asks for, and the tests in one. A ModuleScript that fails to load, or gives
-- something that is not a test, comes back as an entry with a `loadError`,
-- which TestRunner reports as a failure under the file's name: a broken test
-- file must turn the run red, not shrink it.
----------------------------------------------------------------------

local TestConstants = require(script.Parent.TestConstants)

local SuiteLoader = {}

-- The folders under `suitesRoot` that `requested` names: all of them for
-- TestConstants.ALL_SUITES, else the one with that name, else none.
function SuiteLoader.select(suitesRoot: Instance, requested: string): { Folder }
	local folders: { Folder } = {}
	for _, child in suitesRoot:GetChildren() do
		if child:IsA("Folder") and (requested == TestConstants.ALL_SUITES or child.Name == requested) then
			table.insert(folders, child)
		end
	end
	return folders
end

-- The files `collect` makes a test of, without requiring them.
function SuiteLoader.modulesOf(folder: Instance): { ModuleScript }
	local modules: { ModuleScript } = {}
	for _, child in folder:GetChildren() do
		if child:IsA("ModuleScript") then
			table.insert(modules, child)
		end
	end
	return modules
end

function SuiteLoader.collect(folder: Instance): { any }
	local tests: { any } = {}
	for _, child in SuiteLoader.modulesOf(folder) do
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
