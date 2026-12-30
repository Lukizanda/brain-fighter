--!strict

----------------------------------------------------------------------
-- TestClientRunner
----------------------------------------------------------------------
-- The client half of TestAutoRunner: runs the suites under
-- ReplicatedStorage.ClientTests.Suites that workspace.RunTests asks for, and
-- reports each result to the server, which publishes them. Studio only.
--
-- It starts when the server says so, not at boot: the server runs its own
-- suites after this one, and they move the player and its PlayerState.
----------------------------------------------------------------------

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

if not RunService:IsStudio() then
	return
end
if not game:IsLoaded() then
	game.Loaded:Wait()
end

local ClientReport = require(ReplicatedStorage.TestHarness.ClientReport)
local Logger = require(ReplicatedStorage.Shared.Core.Logger)
local SuiteLoader = require(ReplicatedStorage.TestHarness.SuiteLoader)
local TestConstants = require(ReplicatedStorage.TestHarness.TestConstants)
local TestRunner = require(ReplicatedStorage.TestHarness.TestRunner)

local requested = Workspace:GetAttribute(TestConstants.RUN_ATTRIBUTE)
if type(requested) ~= "string" or requested == "" then
	return
end

local log = Logger.new("TestClientRunner")
local remote = ReplicatedStorage.TestHarness.Remotes.ClientTestResults :: RemoteEvent

local function report(payload: ClientReport.Report)
	remote:FireServer(payload)
end

-- A start signal sent before this line is queued by the engine until it runs.
remote.OnClientEvent:Once(function()
	log:info(string.format("[CLIENT RUN] suite=%s", requested))
	for _, folder in SuiteLoader.select(ReplicatedStorage.ClientTests.Suites, requested) do
		local suite = TestRunner.runSuite(folder.Name, SuiteLoader.collect(folder))
		for _, result in suite.results do
			report({ suite = folder.Name, result = result })
		end
		report({ suite = folder.Name, result = nil })
	end
end)
