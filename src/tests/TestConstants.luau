--!strict

----------------------------------------------------------------------
-- TestConstants
----------------------------------------------------------------------
-- What the runner, the autorunner and the test modules have to agree on.
----------------------------------------------------------------------

local TestConstants = {
	-- What a test's `verify` returns in place of true or false, with the
	-- reason as its second result, when it could not check anything here.
	SKIP = "SKIP" :: "SKIP",

	-- The longest a test's setup, run and verify may take together, and then
	-- its teardown. A module whose own waits add up to more sets `timeoutSec`.
	TEST_TIMEOUT_SEC = 30,

	-- Workspace attributes the results are read back from.
	RESULT_ATTRIBUTE_PREFIX = "TestResult_",
	SUMMARY_ATTRIBUTE = "TestRunSummary",
}

return TestConstants
