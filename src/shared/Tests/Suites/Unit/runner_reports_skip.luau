--!strict

----------------------------------------------------------------------
-- runner_reports_skip — a skipped test is not a passed one
----------------------------------------------------------------------

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local TestConstants = require(ReplicatedStorage.Shared.Tests.TestConstants)
local TestRunner = require(ReplicatedStorage.Shared.Tests.TestRunner)

local EXPECTED_SUMMARY = "0/1 passed, 0 failed, 1 skipped"

return {
	name = "runner_reports_skip",

	verify = function(_ctx: any): (boolean, string?)
		local result = TestRunner.evaluate({
			name = "skips",
			verify = function(): (string, string)
				return TestConstants.SKIP, "nothing here"
			end,
		})
		local summary = TestRunner.summaryOf(TestRunner.tally({ result }))
		if summary ~= EXPECTED_SUMMARY then
			return false, string.format("summary is %q, expected %q", summary, EXPECTED_SUMMARY)
		end
		local key, value = TestRunner.attributeOf("Fake", result)
		if key ~= "TestResult_Fake_skips" or value ~= "SKIP: nothing here" then
			return false, string.format("published as %s = %q", key, value)
		end
		return true, nil
	end,
}
