--!strict

----------------------------------------------------------------------
-- passes — the working neighbour of two broken files
----------------------------------------------------------------------
-- Fixture for Suites/Unit/runner_reports_load_failure.
----------------------------------------------------------------------

return {
	name = "passes",

	verify = function(): (boolean, string?)
		return true, nil
	end,
}
