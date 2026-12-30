--!strict

----------------------------------------------------------------------
-- sweep_close_rule — ArenaInstancer.shouldClose (pure)
----------------------------------------------------------------------

local ServerScriptService = game:GetService("ServerScriptService")

local ArenaInstancer = require(ServerScriptService.Server.Arena.ArenaInstancer)
local ArenaInstancerConstants = require(ServerScriptService.Server.Arena.ArenaInstancerConstants)

local GRACE = ArenaInstancerConstants.CLOSE_GRACE_SEC
local JUST_UNDER = GRACE - 0.1

-- state, had occupant, roster count, round active, seconds empty, closes
local CASES: { { any } } = {
	{ "Open", true, 0, false, 0, true },
	{ "Open", true, 1, false, GRACE, false },
	{ "Open", true, 0, true, 0, false },
	{ "Open", true, 0, true, JUST_UNDER, false },
	{ "Open", true, 0, true, GRACE, true },
	{ "Open", false, 0, false, GRACE, false },
	{ "Opening", false, 0, false, GRACE, false },
	{ "Opening", true, 0, false, GRACE, false },
	{ "Closing", true, 0, false, GRACE, false },
}

return {
	name = "sweep_close_rule",

	verify = function(_ctx: any): (boolean, string?)
		for index, case in CASES do
			local got = ArenaInstancer.shouldClose(case[1], case[2], case[3], case[4], case[5])
			if got ~= case[6] then
				return false, string.format("case %d gave %s", index, tostring(got))
			end
		end
		return true, nil
	end,
}
