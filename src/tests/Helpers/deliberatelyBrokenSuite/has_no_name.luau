--!strict

----------------------------------------------------------------------
-- has_no_name — BROKEN ON PURPOSE
----------------------------------------------------------------------
-- Fixture for Suites/Unit/runner_reports_load_failure: loads, but is not a
-- test module.
----------------------------------------------------------------------

return {
	verify = function(): (boolean, string?)
		return true, nil
	end,
}
