--!strict

----------------------------------------------------------------------
-- runner_always_tears_down — after a failed setup and after a hang
----------------------------------------------------------------------
-- Both must fail the test, name the phase and still run teardown. The hang
-- is given a short `timeoutSec`; the runner must come back from it.
----------------------------------------------------------------------

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local TestRunner = require(ReplicatedStorage.Shared.Tests.TestRunner)

local HANG_TIMEOUT_SEC = 0.3

type Case = { label: string, module: any, expected: string }

local cases: { Case } = {
	{
		label = "setup throws",
		module = {
			setup = function()
				error("deliberate", 0)
			end,
		},
		expected = "setup error: deliberate",
	},
	{
		label = "run hangs",
		module = {
			timeoutSec = HANG_TIMEOUT_SEC,
			run = function()
				coroutine.yield()
			end,
		},
		expected = "run error: timed out",
	},
}

return {
	name = "runner_always_tears_down",

	run = function(ctx: any)
		ctx.problems = {} :: { string }
		for _, case in cases do
			local tornDown = false
			local module = table.clone(case.module)
			module.name = case.label
			module.teardown = function()
				tornDown = true
			end

			local result = TestRunner.evaluate(module)
			local message = result.message or ""
			if result.status ~= "FAIL" or string.sub(message, 1, #case.expected) ~= case.expected then
				table.insert(ctx.problems, string.format("%s: %s %q", case.label, result.status, message))
			end
			if not tornDown then
				table.insert(ctx.problems, case.label .. ": no teardown")
			end
		end
	end,

	verify = function(ctx: any): (boolean, string?)
		return #ctx.problems == 0, if #ctx.problems > 0 then table.concat(ctx.problems, "; ") else nil
	end,
}
