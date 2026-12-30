--!strict

----------------------------------------------------------------------
-- TestRunner
----------------------------------------------------------------------
-- Runs individual tests or suites and reports pass/fail/skip via log output.
-- Driven during a playtest by TestAutoRunner on the server and by
-- TestClientRunner on a client.
--
-- Each test module returns a table:
--   {
--     name = "human-readable description",
--     setup = function(ctx) ... end,   -- prepare state (optional)
--     run = function(ctx) ... end,     -- perform the action (may yield)
--     verify = function(ctx) -> (bool | "SKIP", string?)  -- (pass, message)
--     teardown = function(ctx) ... end, -- cleanup (optional, always runs)
--     timeoutSec = 60, -- optional, overrides TestConstants.TEST_TIMEOUT_SEC
--   }
--
-- `verify` returning TestConstants.SKIP and a reason reports the test as
-- skipped: neither a pass nor a failure.
--
-- Teardown runs even when setup threw or the test timed out, so it must cope
-- with a ctx that setup never finished filling.
--
-- The context (ctx) is a shared table passed through all phases so tests
-- can stash intermediate state. By default it contains:
--   ctx.player     — the local player on a client, the first player on the server
--   ctx.startTime  — os.clock() when the test started
----------------------------------------------------------------------

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Logger = require(ReplicatedStorage.Shared.Core.Logger)
local TestConstants = require(script.Parent.TestConstants)

local log = Logger.new("TestRunner")

local TestRunner = {}

export type Status = "PASS" | "FAIL" | "SKIP"

export type TestResult = {
	name: string,
	status: Status,
	message: string?,
	elapsed: number,
}

export type Totals = {
	total: number,
	passed: number,
	failed: number,
	skipped: number,
}

export type SuiteResult = Totals & {
	suiteName: string,
	results: { TestResult },
}

-- Calls `body` on its own thread and waits for it, at most `timeoutSec`.
-- Returns why it did not finish cleanly, or nil.
local function runBounded(body: () -> ...any, timeoutSec: number): string?
	local state: { finished: boolean, problem: string? } = { finished = false, problem = nil }
	local thread = task.spawn(function()
		local ok, err = pcall(body)
		if not ok then
			state.problem = tostring(err)
		end
		state.finished = true
	end)

	local deadline = os.clock() + timeoutSec
	while not state.finished and os.clock() < deadline do
		task.wait()
	end
	if not state.finished then
		-- Not every wait can be cancelled; what is left then runs on unheard.
		pcall(task.cancel, thread)
		return string.format("timed out after %.1fs", timeoutSec)
	end
	return state.problem
end

-- Pre-test isolation: ensure the player is alive and at full HP before setup
-- runs, so accumulated damage from a previous test can't poison this one.
-- Server only: a client's write to Health does not replicate.
local function healPlayer(player: Player)
	local character = player.Character or player.CharacterAdded:Wait()
	local humanoid = character:FindFirstChildOfClass("Humanoid")
	if humanoid and humanoid.Health > 0 then
		humanoid.Health = humanoid.MaxHealth
	end
end

-- Runs one test module and returns its result without logging the outcome.
function TestRunner.evaluate(testModule: any): TestResult
	if type(testModule) ~= "table" or not testModule.name then
		return { name = "<unknown>", status = "FAIL", message = "Invalid test module (must have .name)", elapsed = 0 }
	end
	-- SuiteLoader's stand-in for a file that gave no test.
	if testModule.loadError then
		return { name = testModule.name, status = "FAIL", message = testModule.loadError, elapsed = 0 }
	end

	local startTime = os.clock()
	local timeoutSec: number = testModule.timeoutSec or TestConstants.TEST_TIMEOUT_SEC
	local ctx: { [string]: any } = {
		player = if RunService:IsServer() then Players:GetPlayers()[1] else Players.LocalPlayer,
		startTime = startTime,
	}

	local outcome: { phase: string, status: Status, message: string? } =
		{ phase = "player", status = "FAIL", message = nil }
	local problem = runBounded(function()
		if ctx.player and RunService:IsServer() then
			healPlayer(ctx.player)
		end
		if testModule.setup then
			outcome.phase = "setup"
			testModule.setup(ctx)
		end
		if testModule.run then
			outcome.phase = "run"
			testModule.run(ctx)
		end
		if testModule.verify then
			outcome.phase = "verify"
			local verdict, message = testModule.verify(ctx)
			outcome.message = message
			if verdict == TestConstants.SKIP then
				outcome.status = "SKIP"
			elseif verdict == true then
				outcome.status = "PASS"
			end
		else
			outcome.status = "PASS" -- no verify = always pass (only useful for run-only tests)
		end
	end, timeoutSec)

	-- Copied before teardown: a timed-out body may still be running.
	local result: TestResult = {
		name = testModule.name,
		status = if problem then "FAIL" else outcome.status,
		message = if problem then string.format("%s error: %s", outcome.phase, problem) else outcome.message,
		elapsed = 0,
	}

	if testModule.teardown then
		local teardownProblem = runBounded(function()
			testModule.teardown(ctx)
		end, timeoutSec)
		if teardownProblem then
			log:warn(string.format("%s — teardown error: %s", testModule.name, teardownProblem))
		end
	end

	result.elapsed = os.clock() - startTime
	return result
end

-- Run a single test module. Returns the TestResult.
-- Logs "[TEST PASS]", "[TEST FAIL]" or "[TEST SKIP]" so external tools (MCP)
-- can parse results.
function TestRunner.run(testModule: any): TestResult
	log:info("[TEST RUN] " .. tostring(type(testModule) == "table" and testModule.name or testModule))
	local result = TestRunner.evaluate(testModule)
	local logLine = string.format("[TEST %s] %s (%.2fs)%s",
		result.status,
		result.name,
		result.elapsed,
		if result.message then " — " .. result.message else "")
	if result.status == "FAIL" then
		log:warn(logLine)
	else
		log:info(logLine)
	end
	return result
end

function TestRunner.tally(results: { TestResult }): Totals
	local totals: Totals = { total = #results, passed = 0, failed = 0, skipped = 0 }
	for _, result in results do
		if result.status == "PASS" then
			totals.passed += 1
		elseif result.status == "SKIP" then
			totals.skipped += 1
		else
			totals.failed += 1
		end
	end
	return totals
end

-- "N/M passed, F failed, K skipped". A skip is in M but not in N.
function TestRunner.summaryOf(totals: Totals): string
	return string.format("%d/%d passed, %d failed, %d skipped",
		totals.passed, totals.total, totals.failed, totals.skipped)
end

-- Where and what a result is published as on the Workspace. Attribute names
-- allow only [A-Za-z0-9_], so test names need sanitising.
function TestRunner.attributeOf(suiteName: string, result: TestResult): (string, string)
	local name = string.gsub(result.name, "[^%w]", "_")
	name = string.gsub(name, "_+", "_")
	name = string.gsub(name, "^_", "")
	name = string.gsub(name, "_$", "")
	local value = if result.status == "PASS" then "PASS" else result.status .. ": " .. (result.message or "")
	return TestConstants.RESULT_ATTRIBUTE_PREFIX .. suiteName .. "_" .. name, value
end

-- Run a suite (list of test modules).
function TestRunner.runSuite(suiteName: string, testModules: { any }): SuiteResult
	log:info(string.format("[SUITE START] %s (%d tests)", suiteName, #testModules))

	local results: { TestResult } = {}
	for _, testModule in testModules do
		table.insert(results, TestRunner.run(testModule))
	end

	local totals = TestRunner.tally(results)
	log:info(string.format("[SUITE DONE] %s — %s", suiteName, TestRunner.summaryOf(totals)))

	return {
		suiteName = suiteName,
		results = results,
		total = totals.total,
		passed = totals.passed,
		failed = totals.failed,
		skipped = totals.skipped,
	}
end

return TestRunner
