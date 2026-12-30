--!strict

----------------------------------------------------------------------
-- TestConstants
----------------------------------------------------------------------
-- What the runner, the two autorunners and the test modules have to agree on.
----------------------------------------------------------------------

local TestConstants = {
	-- The Workspace attribute that asks for a run: a suite name, or ALL_SUITES.
	RUN_ATTRIBUTE = "RunTests",
	ALL_SUITES = "all",

	-- What a test's `verify` returns in place of true or false, with the
	-- reason as its second result, when it could not check anything here.
	SKIP = "SKIP" :: "SKIP",

	-- The longest a test's setup, run and verify may take together, and then
	-- its teardown. A module whose own waits add up to more sets `timeoutSec`.
	TEST_TIMEOUT_SEC = 30,

	-- Workspace attributes the results are read back from.
	RESULT_ATTRIBUTE_PREFIX = "TestResult_",
	SUMMARY_ATTRIBUTE = "TestRunSummary",

	-- The engine's limit on an attribute name; SetAttribute throws past it.
	ATTRIBUTE_NAME_MAX_LENGTH = 100,

	-- The longest the server waits for a client to finish every client suite it
	-- was asked for. Covers a client still loading and one test that uses up
	-- TEST_TIMEOUT_SEC twice (body, then teardown).
	CLIENT_REPORT_TIMEOUT_SEC = 90,
}

return TestConstants
