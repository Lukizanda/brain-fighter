--!strict

----------------------------------------------------------------------
-- trophy_plate — what the plates under the cups say, and that it fits
----------------------------------------------------------------------
-- Loading, empty and champion for each ranking, in this client's language, on
-- a card of the real size with Roblox's longest name.
--
-- NOT covered: the cabinet's art, and how it reads from a distance.
----------------------------------------------------------------------

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local LeaderboardConstants = require(ReplicatedStorage.Shared.Leaderboards.LeaderboardConstants)
local Locale = require(ReplicatedStorage.Shared.Localization.Locale)

-- tools/levelart/lobby/trophy_plates.luau: CARD.
local CARD_SIZE = Vector3.new(4, 1, 0.06)
local AT = Vector3.new(400, 1400, 400)
local SETTLE_SEC = 0.2
local LONG_NAME = string.rep("W", 20)
local BIG_VALUES = { soloScore = 4700, teamScore = 4700, duelsWon = 99999 }
-- Canvas pixels: under this a line is too small beside the others.
local SMALLEST_TEXT = 32
-- The longest values in any language here: one line, whatever language runs.
local LONG_VALUES = { "1234 victorias", "99999 victorias", "99999 wins", "4700 puntos" }

local function same(label: string, got: any, want: any)
	if got ~= want then
		error(`{label}: got "{got}", expected "{want}"`, 0)
	end
end

return {
	name = "trophy_plate",

	setup = function(ctx: any)
		ctx.made = {}
	end,

	run = function(ctx: any)
		local player = Players.LocalPlayer
		local folder = player:WaitForChild("PlayerScripts"):WaitForChild("Client"):WaitForChild("Leaderboards")
		local ChampionText = require(folder:WaitForChild("ChampionText") :: ModuleScript) :: any
		local ChampionBuilder = require(folder:WaitForChild("ChampionBuilder") :: ModuleScript) :: any
		local C = require(folder:WaitForChild("ChampionConfig") :: ModuleScript) :: any

		local function champion(value: number, isAllTimeLoaded: boolean?): any
			return {
				isLoaded = true,
				weekly = {},
				isAllTimeLoaded = isAllTimeLoaded ~= false,
				allTime = {},
				champion = { rank = 1, userId = 1, displayName = LONG_NAME, value = value },
			}
		end
		local empty = { isLoaded = true, weekly = {}, isAllTimeLoaded = true, allTime = {} }

		for _, ranking in LeaderboardConstants.RANKINGS do
			local isDuels = ranking == "duelsWon"
			same("nothing sent", ChampionText.line(ranking, nil).text, Locale.text(C.LOADING))
			same("all-time unread", ChampionText.line(ranking, champion(5, false)).text, Locale.text(C.LOADING))
			same("empty", ChampionText.line(ranking, empty).text, Locale.text(C.EMPTY))
			same("name", ChampionText.line(ranking, champion(5)).name, LONG_NAME)
			local want = Locale.format(if isDuels then C.WINS else C.POINTS, { 20 })
			same("value", ChampionText.line(ranking, champion(20)).value, want)
			if isDuels then
				same("one win", ChampionText.line(ranking, champion(1)).value, Locale.text(C.WIN))
			end

			local part = Instance.new("Part")
			part.Anchored = true
			part.CanCollide = false
			part.Size = CARD_SIZE
			part.Position = AT
			part.Parent = workspace
			local plate = ChampionBuilder.build(ranking)
			local gui = plate.gui :: SurfaceGui
			gui.Adornee = part
			gui.Parent = player:WaitForChild("PlayerGui")
			table.insert(ctx.made, part)
			table.insert(ctx.made, gui)
			local function label(name: string): TextLabel
				return gui:FindFirstChild(name) :: TextLabel
			end
			local function expectFit(name: string)
				local shown = label(name)
				assert(shown.Visible and shown.TextFits, `{ranking}: {name} does not show or fit: {shown.Text}`)
				local height = shown.TextBounds.Y
				assert(name == "PlayerName" or height >= SMALLEST_TEXT, `{ranking}: shrinks to {height}: {shown.Text}`)
			end

			for _, board in { champion(5, false), empty } do
				plate:setLine(ChampionText.line(ranking, board))
				task.wait(SETTLE_SEC)
				expectFit("Title")
				expectFit("Note")
				assert(not label("PlayerName").Visible and not label("Value").Visible, "a plate with nobody still names someone")
			end
			plate:setLine(ChampionText.line(ranking, champion(BIG_VALUES[ranking])))
			task.wait(SETTLE_SEC)
			expectFit("PlayerName")
			expectFit("Value")
			assert(not label("Note").Visible, "a champion's plate still says it is waiting")
			local name, value = label("PlayerName"), label("Value")
			for _, text in LONG_VALUES do
				plate:setLine({ kind = "champion", name = LONG_NAME, value = text })
				task.wait(SETTLE_SEC)
				expectFit("Value")
				local oneLine = value.TextBounds.X / value.TextBounds.Y
				assert(oneLine > #text / 4, `{text} breaks onto two lines`)
			end
			assert(name.AbsolutePosition.X + name.AbsoluteSize.X <= value.AbsolutePosition.X, "a name can run into the score")
		end
	end,

	teardown = function(ctx: any)
		for _, instance in ctx.made do
			instance:Destroy()
		end
	end,
}
