--!strict

----------------------------------------------------------------------
-- TestAutoRunner
----------------------------------------------------------------------
-- At playtest start, checks workspace:GetAttribute("RunTests").
-- If set to a suite name (e.g. "NPC"), requires every ModuleScript under
-- ServerStorage.Tests.Suites.<name> and runs them as a suite.
-- If set to "all", runs every suite folder. Studio only: the attribute is
-- saved in the place, and a live server must never run a suite.
--
-- A module that fails to load counts as a failed test (SuiteLoader).
--
-- The attribute is set by the test-runner agent via edit-time execute_luau
-- before calling start_playtest. Results are logged with [TEST PASS] /
-- [TEST FAIL] / [TEST SKIP] / [SUITE DONE] / [AUTORUN DONE] markers for MCP parsing.
----------------------------------------------------------------------

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local ServerStorage = game:GetService("ServerStorage")
local Workspace = game:GetService("Workspace")

if not RunService:IsStudio() then
	return
end

local ATTRIBUTE_NAME = "RunTests"
local STARTUP_DELAY_SECONDS = 3 -- let world + NPCs initialize
local PLAYER_WAIT_TIMEOUT = 10

local suiteAttr = Workspace:GetAttribute(ATTRIBUTE_NAME)
if type(suiteAttr) ~= "string" or suiteAttr == "" then
	return
end

local Logger = require(ReplicatedStorage.Shared.Core.Logger)
local SuiteLoader = require(ServerStorage.Tests.SuiteLoader)
local TestConstants = require(ServerStorage.Tests.TestConstants)
local TestRunner = require(ServerStorage.Tests.TestRunner)

local log = Logger.new("TestAutoRunner")

local suitesRoot = ServerStorage.Tests:FindFirstChild("Suites")
if not suitesRoot then
	log:error("[AUTORUN ERROR] Suites folder not found")
	return
end

local function runSuiteFolder(suiteName: string, folder: Instance): { TestRunner.TestResult }
	local tests = SuiteLoader.collect(folder)
	if #tests == 0 then
		log:warn(string.format("[AUTORUN WARN] Suite %s has no tests", suiteName))
		return {}
	end
	local result = TestRunner.runSuite(suiteName, tests)
	-- Write per-test results to workspace attributes so external probes
	-- (MCP execute_luau, CI scripts) can read pass/fail without parsing
	-- console output (which truncates the tail in long playtests).
	for _, testResult in result.results do
		local key, value = TestRunner.attributeOf(suiteName, testResult)
		Workspace:SetAttribute(key, value)
	end
	return result.results
end

task.spawn(function()
	-- Wait for a player so player-dependent tests have ctx.player
	local waitStart = os.clock()
	while #Players:GetPlayers() == 0 and os.clock() - waitStart < PLAYER_WAIT_TIMEOUT do
		task.wait(0.25)
	end

	task.wait(STARTUP_DELAY_SECONDS)

	log:info(string.format("[AUTORUN START] suite=%s", suiteAttr))

	local results: { TestRunner.TestResult } = {}

	if suiteAttr == "all" then
		for _, folder in suitesRoot:GetChildren() do
			if folder:IsA("Folder") then
				local suiteResults = runSuiteFolder(folder.Name, folder)
				table.move(suiteResults, 1, #suiteResults, #results + 1, results)
			end
		end
	else
		local folder = suitesRoot:FindFirstChild(suiteAttr)
		if not folder then
			log:error(string.format("[AUTORUN ERROR] Suite folder not found: %s", suiteAttr))
			log:info("[AUTORUN DONE]")
			return
		end
		results = runSuiteFolder(suiteAttr, folder)
	end

	local summary = TestRunner.summaryOf(TestRunner.tally(results))
	log:info("[AUTORUN DONE] " .. summary)
	Workspace:SetAttribute(TestConstants.SUMMARY_ATTRIBUTE, summary)
end)
