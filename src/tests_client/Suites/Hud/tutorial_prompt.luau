--!strict

----------------------------------------------------------------------
-- tutorial_prompt — every tutorial line fits its card, clear of the middle
----------------------------------------------------------------------
-- A second prompt card built on this screen, in this client's language:
-- each line fits, the card ends well above the middle (where the letters
-- float), and Skip is on screen and does not lie over the card.
--
-- NOT covered: which line is due (tutorial_rules), the glow, the markers and
-- the hub arrow, which need the room.
----------------------------------------------------------------------

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local HudLayoutManager = require(ReplicatedStorage.Shared.Hud.HudLayoutManager)
local MemorizeButtonConfig = require(ReplicatedStorage.Shared.Hud.MemorizeButtonConfig)
local TutorialPromptBuilder = require(ReplicatedStorage.Shared.Hud.TutorialPromptBuilder)
local Config = require(ReplicatedStorage.Shared.Hud.TutorialPromptConfig)
local Locale = require(ReplicatedStorage.Shared.Localization.Locale)
local TutorialConstants = require(ReplicatedStorage.Shared.Tutorial.TutorialConstants)

local SETTLE_SEC = 0.2
local CARD_LOWEST_SHARE = 0.25

return {
	name = "tutorial_prompt",

	run = function(_ctx: any)
		local prompt = TutorialPromptBuilder.build()
		prompt.screenGui.Name = "TutorialPromptTest"
		prompt.screenGui.Parent = Players.LocalPlayer:WaitForChild("PlayerGui")
		HudLayoutManager:attachScale(prompt.screenGui)
		prompt:setCardShown(true, false)
		prompt:setSkipShown(true)

		local ok, problem = pcall(function()
			local word = { TutorialConstants.WORD }
			local absorb = { Locale.text(MemorizeButtonConfig.LABEL_DEFAULT) }
			local lines = {
				Locale.format(Config.TAP_LETTERS, word),
				Locale.format(Config.CLICK_LETTERS, word),
				Locale.format(Config.DRAG_LETTERS, word),
				Locale.format(Config.RETRY, absorb),
				Locale.format(Config.ABSORB, absorb),
				Locale.text(Config.CAST),
				Locale.text(Config.DONE),
				Locale.text(Config.DOOR),
			}
			local label = prompt.card:FindFirstChild("Line", true) :: TextLabel
			for _, line in lines do
				prompt:setLine(line)
				task.wait(SETTLE_SEC)
				assert(label.TextFits, "does not fit the card: " .. line)
			end

			local card, skip = prompt.card, prompt.skip
			local height = prompt.screenGui.AbsoluteSize.Y
			local bottom = card.AbsolutePosition.Y + card.AbsoluteSize.Y - prompt.screenGui.AbsolutePosition.Y
			assert(bottom <= height * CARD_LOWEST_SHARE, "the card reaches toward the letters")
			assert(skip.AbsolutePosition.X >= 0, "Skip is off the left of the screen")
			assert(skip.AbsolutePosition.X + skip.AbsoluteSize.X <= card.AbsolutePosition.X, "Skip lies over the card")
		end)

		prompt:destroy()
		assert(ok, problem)
	end,
}
