--!strict

----------------------------------------------------------------------
-- TutorialServiceConstants
----------------------------------------------------------------------
-- How long a joining player may take to become ready for the tutorial room,
-- and what the analytics events are called.
----------------------------------------------------------------------

local TutorialServiceConstants = {
	-- Past this their saved data is taken as unavailable and they stay in the hub.
	DATA_TIMEOUT_SEC = 20,
	-- For a living character in the hub, once their device has loaded the game.
	CHARACTER_TIMEOUT_SEC = 15,
	POLL_SEC = 0.1,

	Event = {
		Start = "tutorial_start", -- value = 1; field one = Source
		End = "tutorial_end", -- value = seconds inside; field one = Result
	},
	Source = {
		FirstVisit = "first_visit",
		Door = "door",
	},
	Result = {
		Finished = "finished",
		Skipped = "skipped",
		Disconnected = "disconnected",
	},
}

return TutorialServiceConstants
