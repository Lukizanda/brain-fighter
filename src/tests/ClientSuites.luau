--!strict

----------------------------------------------------------------------
-- ClientSuites
----------------------------------------------------------------------
-- The server's half of a client run: tells one client to start, collects what
-- TestClientRunner reports and gives it back per suite.
--
-- A client that says nothing, stops half way or loses a report is a failure,
-- never a smaller total: the server counts each suite's files itself and adds
-- a failed `client_reported_every_test` when the reports do not match.
--
-- Only suites the server asked for are accepted, and only from that client,
-- so a client cannot write a result under a server suite's name.
----------------------------------------------------------------------

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local ClientReport = require(ReplicatedStorage.TestHarness.ClientReport)
local Logger = require(ReplicatedStorage.Shared.Core.Logger)
local SuiteLoader = require(ReplicatedStorage.TestHarness.SuiteLoader)
local TestConstants = require(ReplicatedStorage.TestHarness.TestConstants)
local TestRunner = require(ReplicatedStorage.TestHarness.TestRunner)

local MISSING_REPORT_TEST = "client_reported_every_test"

local log = Logger.new("ClientSuites")

local ClientSuites = {}

export type SuiteReport = {
	suiteName: string,
	expected: number,
	done: boolean,
	results: { TestRunner.TestResult },
}

local function newReport(folder: Folder): SuiteReport
	return {
		suiteName = folder.Name,
		expected = #SuiteLoader.modulesOf(folder),
		done = false,
		results = {},
	}
end

local function allDone(reports: { SuiteReport }): boolean
	for _, report in reports do
		if not report.done then
			return false
		end
	end
	return true
end

-- Books one payload into its suite. False when it is refused.
function ClientSuites.accept(reports: { SuiteReport }, payload: any): boolean
	local parsed = ClientReport.parse(payload)
	if not parsed then
		return false
	end
	for _, report in reports do
		if report.suiteName ~= parsed.suite then
			continue
		end
		if report.done then
			return false
		end
		if parsed.result then
			table.insert(report.results, parsed.result)
		else
			report.done = true
		end
		return true
	end
	return false
end

-- Adds, and returns, the failure for a suite whose reports are not all there.
function ClientSuites.close(report: SuiteReport): TestRunner.TestResult?
	local received = #report.results
	if report.done and received == report.expected then
		return nil
	end
	local failure: TestRunner.TestResult = {
		name = MISSING_REPORT_TEST,
		status = "FAIL",
		message = string.format("%d of %d tests reported, suite %s",
			received, report.expected, if report.done then "done" else "never finished"),
		elapsed = 0,
	}
	table.insert(report.results, failure)
	return failure
end

-- Runs `folders` on `player`'s client. Waits for them all, at most
-- CLIENT_REPORT_TIMEOUT_SEC.
function ClientSuites.run(player: Player?, folders: { Folder }): { SuiteReport }
	local reports: { SuiteReport } = {}
	for _, folder in folders do
		table.insert(reports, newReport(folder))
	end
	if #reports == 0 then
		return reports
	end

	if player then
		local remote = ReplicatedStorage.TestHarness.Remotes.ClientTestResults :: RemoteEvent
		local connection = remote.OnServerEvent:Connect(function(sender: Player, payload: any)
			if sender ~= player or not ClientSuites.accept(reports, payload) then
				log:warn("[CLIENT SUITE] refused a report from", sender.Name)
			end
		end)
		remote:FireClient(player)

		local deadline = os.clock() + TestConstants.CLIENT_REPORT_TIMEOUT_SEC
		while not allDone(reports) and player.Parent and os.clock() < deadline do
			task.wait()
		end
		connection:Disconnect()
	else
		log:warn("[CLIENT SUITE] no player joined to run the client suites")
	end

	for _, report in reports do
		local failure = ClientSuites.close(report)
		if failure then
			log:warn(string.format("[TEST FAIL] %s — %s", failure.name, failure.message or ""))
		end
		-- The client prints the markers for the tests it ran; a second set here
		-- would count each of them twice.
		log:info(string.format("[CLIENT SUITE] %s — %s",
			report.suiteName, TestRunner.summaryOf(TestRunner.tally(report.results))))
	end
	return reports
end

return ClientSuites
