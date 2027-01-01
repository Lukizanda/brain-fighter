--!strict

----------------------------------------------------------------------
-- TutorialConstants
----------------------------------------------------------------------
-- What the tutorial room teaches and how both sides recognise it. The room's
-- letters are place-file content (tools/levelart/tutorial/) and have to spell
-- WORD in COLOR: `tutorial_template_is_valid` checks that they do.
-- See wiki/design/tutorial.md.
----------------------------------------------------------------------

local TutorialConstants = {
	-- Key in Modes/init.luau, the ArenaSlot's `Mode` and the hub pad's `TargetMode`.
	MODE_KEY = "Tutorial",
	-- Under ServerStorage.ArenaTemplates.
	ARENA_TEMPLATE = "Tutorial",

	-- All in one colour: only red spells hurt the dummy, and the word has to
	-- pay for a first-tier one.
	WORD = "FIRE",
	COLOR = "red",

	-- Workspace attribute. In Studio nobody is sent into the room on joining
	-- unless it is true, so playtests and suites start in the hub.
	STUDIO_AUTO_START_ATTRIBUTE = "TutorialAutoStart",
}

return TutorialConstants
