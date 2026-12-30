--!strict

----------------------------------------------------------------------
-- runner_checks_client_reports — what the server takes from a client
----------------------------------------------------------------------
-- Malformed payloads and suites nobody asked for are refused, and a client
-- that reports too little adds a failure instead of shrinking the total.
----------------------------------------------------------------------

local ServerStorage = game:GetService("ServerStorage")

local ClientSuites = require(ServerStorage.Tests.ClientSuites)

local SUITE = "Fake"
local LONG_NAME_LENGTH = 200
local NAN = 0 / 0

local function newReport(expected: number): ClientSuites.SuiteReport
	return { suiteName = SUITE, expected = expected, done = false, results = {} }
end

local function payloadWith(overrides: { [string]: any }): any
	local result: { [string]: any } = { name = "a test", status = "PASS", elapsed = 0 }
	for key, value in overrides do
		result[key] = value
	end
	return { suite = SUITE, result = result }
end

local refused: { [string]: any } = {
	["not a table"] = "PASS",
	["no suite"] = { result = payloadWith({}).result },
	["a server suite"] = { suite = "Unit", result = payloadWith({}).result },
	["result is not a table"] = { suite = SUITE, result = true },
	["empty name"] = payloadWith({ name = "" }),
	["name too long for an attribute"] = payloadWith({ name = string.rep("x", LONG_NAME_LENGTH) }),
	["unknown status"] = payloadWith({ status = "GREEN" }),
	["message is not text"] = payloadWith({ message = {} }),
	["elapsed is NaN"] = payloadWith({ elapsed = NAN }),
	["elapsed is negative"] = payloadWith({ elapsed = -1 }),
}

return {
	name = "runner_checks_client_reports",

	verify = function(_ctx: any): (boolean, string?)
		for label, payload in refused do
			local report = newReport(1)
			if ClientSuites.accept({ report }, payload) or #report.results > 0 or report.done then
				return false, "accepted: " .. label
			end
		end

		local complete = newReport(1)
		if not ClientSuites.accept({ complete }, payloadWith({})) or not ClientSuites.accept({ complete }, { suite = SUITE }) then
			return false, "refused a valid report"
		end
		if ClientSuites.accept({ complete }, payloadWith({})) then
			return false, "accepted a result after the suite was done"
		end
		ClientSuites.close(complete)
		if #complete.results ~= 1 or complete.results[1].status ~= "PASS" then
			return false, "a complete suite did not stay at its one pass"
		end

		local silent = newReport(1)
		ClientSuites.close(silent)
		if #silent.results ~= 1 or silent.results[1].status ~= "FAIL" then
			return false, "a silent client was not a failure"
		end

		local short = newReport(2)
		ClientSuites.accept({ short }, payloadWith({}))
		ClientSuites.accept({ short }, { suite = SUITE })
		ClientSuites.close(short)
		if #short.results ~= 2 or short.results[2].status ~= "FAIL" then
			return false, "a lost result was not a failure"
		end
		return true, nil
	end,
}
