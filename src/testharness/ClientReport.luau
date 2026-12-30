--!strict

----------------------------------------------------------------------
-- ClientReport
----------------------------------------------------------------------
-- What a client sends over Remotes.ClientTestResults, and the server's check
-- of it. The same remote, fired by the server with no arguments, tells one
-- client to start.
--
-- One report per finished test, then one without a `result` when the suite is
-- done. `parse` checks shape only; ClientSuites decides whether the suite is
-- one it asked for.
----------------------------------------------------------------------

local TestConstants = require(script.Parent.TestConstants)
local TestRunner = require(script.Parent.TestRunner)

local ClientReport = {}

export type Report = {
	suite: string,
	result: TestRunner.TestResult?,
}

local STATUSES: { [string]: TestRunner.Status } = {
	PASS = "PASS",
	FAIL = "FAIL",
	SKIP = "SKIP",
}

local function isText(value: any): boolean
	return type(value) == "string" and utf8.len(value) ~= nil
end

local function parseResult(suite: string, raw: any): TestRunner.TestResult?
	if type(raw) ~= "table" then
		return nil
	end
	local status = if type(raw.status) == "string" then STATUSES[raw.status] else nil
	if not status or not isText(raw.name) or raw.name == "" then
		return nil
	end
	if raw.message ~= nil and not isText(raw.message) then
		return nil
	end
	-- The upper bound also refuses NaN, which fails every comparison.
	if type(raw.elapsed) ~= "number" or not (raw.elapsed >= 0 and raw.elapsed < math.huge) then
		return nil
	end

	local result: TestRunner.TestResult = {
		name = raw.name,
		status = status,
		message = raw.message,
		elapsed = raw.elapsed,
	}
	local key = TestRunner.attributeOf(suite, result)
	return if #key <= TestConstants.ATTRIBUTE_NAME_MAX_LENGTH then result else nil
end

-- The report in `payload`, rebuilt from its known fields, or nil.
function ClientReport.parse(payload: any): Report?
	if type(payload) ~= "table" or not isText(payload.suite) or payload.suite == "" then
		return nil
	end
	if payload.result == nil then
		return { suite = payload.suite, result = nil }
	end
	local result = parseResult(payload.suite, payload.result)
	return if result then { suite = payload.suite, result = result } else nil
end

return ClientReport
