--!strict

----------------------------------------------------------------------
-- runner_reports_load_failure — a broken test file is a failed test
----------------------------------------------------------------------
-- Collects Helpers/deliberatelyBrokenSuite the way the autorunner collects a
-- suite: one file that throws, one with no `.name`, one that passes. All three
-- must be in the totals, the broken two as failures with a result attribute.
----------------------------------------------------------------------

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerStorage = game:GetService("ServerStorage")

local SuiteLoader = require(ReplicatedStorage.TestHarness.SuiteLoader)
local TestRunner = require(ReplicatedStorage.TestHarness.TestRunner)

local SUITE = "Broken"
local EXPECTED_SUMMARY = "1/3 passed, 2 failed, 0 skipped"
local EXPECTED_STARTS: { [string]: string } = {
	TestResult_Broken_fails_to_load = "FAIL: failed to load: ",
	TestResult_Broken_has_no_name = "FAIL: not a test module",
	TestResult_Broken_passes = "PASS",
}

return {
	name = "runner_reports_load_failure",

	verify = function(_ctx: any): (boolean, string?)
		local folder = ServerStorage.Tests.Helpers:FindFirstChild("deliberatelyBrokenSuite")
		if not folder then
			return false, "the fixture folder is missing"
		end

		local results: { TestRunner.TestResult } = {}
		local values: { [string]: string } = {}
		for _, testModule in SuiteLoader.collect(folder) do
			local result = TestRunner.evaluate(testModule)
			table.insert(results, result)
			local key, value = TestRunner.attributeOf(SUITE, result)
			values[key] = value
		end

		local summary = TestRunner.summaryOf(TestRunner.tally(results))
		if summary ~= EXPECTED_SUMMARY then
			return false, string.format("summary is %q, expected %q", summary, EXPECTED_SUMMARY)
		end
		for key, start in EXPECTED_STARTS do
			local value = values[key]
			if not value or string.sub(value, 1, #start) ~= start then
				return false, string.format("%s is %s, expected it to start %q", key, tostring(value), start)
			end
		end
		return true, nil
	end,
}
