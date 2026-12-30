--!strict

----------------------------------------------------------------------
-- TestAutoRunner
----------------------------------------------------------------------
-- At playtest start, checks workspace:GetAttribute("RunTests").
-- If set to a suite name (e.g. "NPC"), requires every ModuleScript under
-- ServerStorage.Tests.Suites.<name> and runs them as a suite. A name under
-- ReplicatedStorage.ClientTests.Suites (e.g. "Hud") runs on a client instead
-- (TestClientRunner, collected by ClientSuites).
-- If set to "all", runs every suite folder of both. Studio only: the attribute
-- is saved in the place, and a live server must never run a suite.
--
-- A module that fails to load counts as a failed test (SuiteLoader), and so
-- does a client that never reports (ClientSuites).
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

local STARTUP_DELAY_SECONDS = 3 -- let world + NPCs initialize
local PLAYER_WAIT_TIMEOUT = 10

local TestConstants = require(ReplicatedStorage.TestHarness.TestConstants)

local suiteAttr = Workspace:GetAttribute(TestConstants.RUN_ATTRIBUTE)
if type(suiteAttr) ~= "string" or suiteAttr == "" then
	return
end

local ClientSuites = require(ServerStorage.Tests.ClientSuites)
local Logger = require(ReplicatedStorage.Shared.Core.Logger)
local SuiteLoader = require(ReplicatedStorage.TestHarness.SuiteLoader)
local TestRunner = require(ReplicatedStorage.TestHarness.TestRunner)

local log = Logger.new("TestAutoRunner")

local suitesRoot = ServerStorage.Tests:FindFirstChild("Suites")
local clientSuitesRoot = ReplicatedStorage.ClientTests:FindFirstChild("Suites")
if not suitesRoot or not clientSuitesRoot then
	log:error("[AUTORUN ERROR] Suites folder not found")
	return
end

-- Write per-test results to workspace attributes so external probes
-- (MCP execute_luau, CI scripts) can read pass/fail without parsing
-- console output (which truncates the tail in long playtests).
local function publish(suiteName: string, results: { TestRunner.TestResult })
	for _, testResult in results do
		local key, value = TestRunner.attributeOf(suiteName, testResult)
		Workspace:SetAttribute(key, value)
	end
end

local function runSuiteFolder(suiteName: string, folder: Instance): { TestRunner.TestResult }
	local tests = SuiteLoader.collect(folder)
	if #tests == 0 then
		log:warn(string.format("[AUTORUN WARN] Suite %s has no tests", suiteName))
		return {}
	end
	return TestRunner.runSuite(suiteName, tests).results
end

task.spawn(function()
	-- Wait for a player so player-dependent tests have ctx.player
	local waitStart = os.clock()
	while #Players:GetPlayers() == 0 and os.clock() - waitStart < PLAYER_WAIT_TIMEOUT do
		task.wait(0.25)
	end

	task.wait(STARTUP_DELAY_SECONDS)

	log:info(string.format("[AUTORUN START] suite=%s", suiteAttr))

	local folders = SuiteLoader.select(suitesRoot, suiteAttr)
	local clientFolders = SuiteLoader.select(clientSuitesRoot, suiteAttr)
	if #folders == 0 and #clientFolders == 0 then
		log:error(string.format("[AUTORUN ERROR] Suite folder not found: %s", suiteAttr))
		log:info("[AUTORUN DONE]")
		return
	end

	local results: { TestRunner.TestResult } = {}
	local function add(suiteName: string, suiteResults: { TestRunner.TestResult })
		publish(suiteName, suiteResults)
		table.move(suiteResults, 1, #suiteResults, #results + 1, results)
	end

	-- Client suites first and on their own: the server suites move the player
	-- and rewrite the attributes the client suites read.
	for _, report in ClientSuites.run(Players:GetPlayers()[1], clientFolders) do
		add(report.suiteName, report.results)
	end
	for _, folder in folders do
		add(folder.Name, runSuiteFolder(folder.Name, folder))
	end

	local summary = TestRunner.summaryOf(TestRunner.tally(results))
	log:info("[AUTORUN DONE] " .. summary)
	Workspace:SetAttribute(TestConstants.SUMMARY_ATTRIBUTE, summary)
end)
