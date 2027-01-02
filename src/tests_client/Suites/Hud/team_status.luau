--!strict

----------------------------------------------------------------------
-- team_status — the strip that follows a gathering team
----------------------------------------------------------------------
-- Who is told what: ready and short of players, ready with the countdown on,
-- leaving, and everybody else; Cancel only for somebody who can still cancel;
-- nothing when nobody waits. And the strip hides and shows its button.
----------------------------------------------------------------------

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local shared = ReplicatedStorage.Shared
local Config = require(shared.Hud.TeamStatusConfig)
local TeamStatusBuilder = require(shared.Hud.TeamStatusBuilder)
local TeamStatusRules = require(shared.Hud.TeamStatusRules)
local Lobby = require(shared.Lobby)
local Locale = require(shared.Localization.Locale)

local DOOR = "door.boss"
local NAME = "Boss Fight"
local NOW = 100

local function door(waiting: number, startsAt: number?, caller: string?): TeamStatusRules.Door
	return { key = DOOR, name = NAME, waiting = waiting, teamMin = 2, startsAt = startsAt, caller = caller }
end

local function expect(label: string, got: TeamStatusRules.Status?, text: string?, canCancel: boolean)
	local gotText = got and got.text
	assert(gotText == text, `{label}: says {gotText}, expected {text}`)
	assert((got ~= nil and got.canCancel) == canCancel, `{label}: Cancel is wrong`)
end

return {
	name = "team_status",

	run = function(ctx: any)
		local status = TeamStatusRules.statusFor
		expect("nobody waits", status(door(0), nil, NOW), nil, false)
		expect("ready alone", status(door(1, nil, "Ann"), DOOR, NOW), Locale.format(Config.NEED_MORE, { NAME, 1 }), true)
		expect("somebody else waits", status(door(1, nil, "Ann"), nil, NOW), Locale.format(Config.CALL, { "Ann", NAME }), false)
		expect("ready, counting", status(door(2, NOW + 6.4), DOOR, NOW), Locale.format(Config.STARTING_IN, { NAME, 7 }), true)
		expect("others, counting", status(door(2, NOW + 6.4), nil, NOW), Locale.format(Config.CALL_STARTING, { NAME, 7 }), false)
		expect("at zero", status(door(2, NOW - 1), DOOR, NOW), Locale.format(Config.STARTING_IN, { NAME, 1 }), true)
		expect("leaving", status(door(0), Lobby.DEPARTING, NOW), Locale.text(Config.DEPARTING), false)

		local handle = TeamStatusBuilder.build()
		ctx.handle = handle
		local cancel = handle.panel:FindFirstChild("Cancel", true) :: GuiObject
		assert(not handle.panel.Visible, "the strip starts on screen")
		handle:show("Ready", true)
		assert(handle.panel.Visible and cancel.Visible, "no Cancel for somebody who is ready")
		handle:show("Call", false)
		assert(handle.panel.Visible and not cancel.Visible, "Cancel for somebody who is not ready")
		handle:show(nil, false)
		assert(not handle.panel.Visible, "the strip stays with nothing to say")
	end,

	verify = function(_ctx: any): (boolean, string?)
		return true, nil
	end,

	teardown = function(ctx: any)
		if ctx.handle then
			ctx.handle:destroy()
		end
	end,
}
