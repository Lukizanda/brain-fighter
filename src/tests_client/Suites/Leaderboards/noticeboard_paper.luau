--!strict

----------------------------------------------------------------------
-- noticeboard_paper — every line fits, and rows are reused
----------------------------------------------------------------------
-- Papers of the real size, built far from the player, in this client's
-- language: each row shows its state, a long name is cut short of the score,
-- and changing the rows makes no new instances.
--
-- NOT covered: avatar pictures loading, and how it reads from a distance.
----------------------------------------------------------------------

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local LeaderboardConstants = require(ReplicatedStorage.Shared.Leaderboards.LeaderboardConstants)
local Locale = require(ReplicatedStorage.Shared.Localization.Locale)

-- tools/levelart/lobby/noticeboard.luau: PAPER_W and PAPER_H, and the felt.
local PAPER_SIZE = Vector3.new(17.306, 18.25, 0.1)
local FELT_SIZE = Vector3.new(55, 21, 0.3)
local AT = Vector3.new(400, 1400, 400)
local SETTLE_SEC = 0.2
-- Roblox's longest display name, in wide letters.
local LONG_NAME = string.rep("W", 20)
local SMALLEST_OWN_TEXT = 30
local BIG_VALUES = { soloScore = 4700, teamScore = 4700, duelsWon = 99999 }

return {
	name = "noticeboard_paper",

	setup = function(ctx: any)
		ctx.made = {}
	end,

	run = function(ctx: any)
		local player = Players.LocalPlayer
		local folder = player:WaitForChild("PlayerScripts"):WaitForChild("Client"):WaitForChild("Leaderboards")
		local Builder = require(folder:WaitForChild("NoticeboardBuilder") :: ModuleScript) :: any
		local BoardText = require(folder:WaitForChild("BoardText") :: ModuleScript) :: any
		local C = require(folder:WaitForChild("NoticeboardConfig") :: ModuleScript) :: any

		local function hang(gui: SurfaceGui, size: Vector3)
			local part = Instance.new("Part")
			part.Anchored = true
			part.CanCollide = false
			part.Size = size
			part.Position = AT
			part.Parent = workspace
			gui.Adornee = part
			gui.Parent = player:WaitForChild("PlayerGui")
			table.insert(ctx.made, part)
			table.insert(ctx.made, gui)
		end
		local function label(gui: Instance, name: string): TextLabel
			return gui:FindFirstChild(name, true) :: TextLabel
		end

		for _, spec in C.BOARDS do
			local header = Builder.buildHeader(spec)
			hang(header.gui, FELT_SIZE)
			task.wait(SETTLE_SEC)
			assert(label(header.gui, "Title").TextFits, spec.model .. ": the title does not fit the felt")
			local note = header.gui:FindFirstChild("Note") :: TextLabel?
			assert((note ~= nil) == (spec.note ~= nil), spec.model .. ": a note is missing or not wanted")
			assert(not note or note.TextFits, spec.model .. ": the note does not fit the felt")
		end

		for _, ranking in LeaderboardConstants.RANKINGS do
			local paper = Builder.buildPaper(C.BOARDS[1], ranking)
			local gui = paper.gui :: SurfaceGui
			hang(gui, PAPER_SIZE)
			assert(label(gui, "Loading").Visible, "a new paper does not say it is loading")

			local weekly: { any } = {}
			for index = 1, LeaderboardConstants.ROW_COUNT do
				weekly[index] = { rank = index, userId = -index, displayName = LONG_NAME, value = BIG_VALUES[ranking] }
			end
			paper:setRows(BoardText.rows("weekly", { isLoaded = true, weekly = weekly }, -1))
			task.wait(SETTLE_SEC)
			local count = #gui:GetDescendants()
			for _, name in { "Heading", "Rule", "Value" } do
				assert(label(gui, name).TextFits, `{ranking}: {name} does not fit`)
			end
			local row = gui:FindFirstChild("Row_1") :: Frame
			local name, value = label(row, "PlayerName"), label(row, "Value")
			assert(name.AbsolutePosition.X + name.AbsoluteSize.X <= value.AbsolutePosition.X, "a name can run into the score")
			assert((row:FindFirstChild("Medal") :: Frame).Visible, "first place has no medal")
			assert(not label(gui, "Loading").Visible, "still says it is loading")

			-- A teammates line under the name, and the same row without one again.
			local plainHeight = name.AbsoluteSize.Y
			weekly[1].teammates = { names = { LONG_NAME, LONG_NAME }, more = 2 }
			paper:setRows(BoardText.rows("weekly", { isLoaded = true, weekly = weekly }, -1))
			task.wait(SETTLE_SEC)
			local with = label(row, "With")
			assert(with.Visible, "the teammates do not show")
			assert(name.AbsolutePosition.Y + name.TextBounds.Y <= with.AbsolutePosition.Y + C.NAME_GAP, "the name covers the teammates")
			assert(with.AbsolutePosition.Y + with.AbsoluteSize.Y <= row.AbsolutePosition.Y + row.AbsoluteSize.Y, "the teammates leave their row")
			assert(with.AbsolutePosition.X + with.AbsoluteSize.X <= value.AbsolutePosition.X, "the teammates can run into the score")
			weekly[1].teammates = nil
			paper:setRows(BoardText.rows("weekly", { isLoaded = true, weekly = weekly }, -1))
			task.wait(SETTLE_SEC)
			assert(not with.Visible and name.AbsoluteSize.Y == plainHeight, "a row keeps its teammates layout")

			paper:setRows(BoardText.rows("weekly", { isLoaded = true, weekly = {} }, -1))
			task.wait(SETTLE_SEC)
			local open = label(row, "Open")
			assert(open.Visible and open.TextFits, "the open spot does not show or fit")
			assert(not name.Visible and not value.Visible, "an open spot still shows a player")
			assert(#gui:GetDescendants() == count, "changing the rows made new instances")

			local score, big = { BIG_VALUES.soloScore }, { BIG_VALUES.duelsWon }
			for _, text in {
				{ left = Locale.text(C.OWN_NOT_LOADED), right = "" },
				{ left = Locale.text(C.OWN_NO_SCORE), right = Locale.text(C.ANY_SCORE) },
				{ left = Locale.text(C.OWN_NO_SCORE), right = Locale.format(C.BEAT_SCORE, score) },
				{ left = Locale.format(C.OWN_SCORE, score), right = Locale.format(C.GAP_SCORE, score) },
				{ left = Locale.format(C.OWN_SCORE, score), right = Locale.format(C.ON_BOARD, { 10 }) },
				{ left = Locale.format(C.OWN_WINS, big), right = Locale.format(C.GAP_WINS, big) },
				{ left = Locale.format(C.OWN_WINS, big), right = Locale.format(C.ON_BOARD, { 10 }) },
			} do
				paper:setOwnLine(text)
				task.wait()
				for _, side in { "Best", "Gap" } do
					local shown = label(gui, side)
					local height = shown.TextBounds.Y
					assert(shown.Text == "" or shown.TextFits, `does not fit: {shown.Text}`)
					assert(shown.Text == "" or height >= SMALLEST_OWN_TEXT, `shrinks to {height}: {shown.Text}`)
				end
			end
		end
	end,

	teardown = function(ctx: any)
		for _, instance in ctx.made do
			instance:Destroy()
		end
	end,
}
