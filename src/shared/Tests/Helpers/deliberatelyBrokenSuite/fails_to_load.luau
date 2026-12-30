--!strict

----------------------------------------------------------------------
-- fails_to_load — BROKEN ON PURPOSE
----------------------------------------------------------------------
-- Fixture for Suites/Unit/runner_reports_load_failure. It is outside Suites/,
-- so no run picks it up as a test. Its error in the console is expected.
----------------------------------------------------------------------

error("deliberate load failure (fixture of runner_reports_load_failure)")

return nil
