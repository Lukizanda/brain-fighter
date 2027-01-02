--!strict

----------------------------------------------------------------------
-- lobby_ribbon — who wears which ribbon, and where it hangs
----------------------------------------------------------------------
-- The best weekly rank wins; an unread board and the all-time rows give
-- nothing; the ribbon goes in an arena and comes back; medal and navy colours;
-- the ribbon stands clear of names of every length.
--
-- NOT covered: a second real player, and how it reads from a distance.
----------------------------------------------------------------------

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Arena = require(ReplicatedStorage.Shared.GameMode.Arena)
local NameplateBuilder = require(ReplicatedStorage.Shared.Hud.NameplateBuilder)

local WEARER = 7
local OTHER = 8
local SETTLE_SEC = 0.2
local VIEW_DISTANCE = 20
-- Roblox's longest username, in wide letters.
local NAMES = { "Lumi", "MangoRocket", string.rep("W", 20) }

local function same(label: string, got: any, want: any)
	if got ~= want then
		error(`{label}: got "{got}", expected "{want}"`, 0)
	end
end

local function board(rank: number?, isLoaded: boolean?): any
	local weekly = { { rank = 1, userId = OTHER, displayName = "Other", value = 9 } }
	if rank then
		table.insert(weekly, { rank = rank, userId = WEARER, displayName = "Wearer", value = 1 })
	end
	return {
		isLoaded = isLoaded ~= false,
		weekly = weekly,
		isAllTimeLoaded = true,
		allTime = { { rank = 1, userId = WEARER, displayName = "Wearer", value = 9 } },
	}
end

return {
	name = "lobby_ribbon",

	setup = function(ctx: any)
		ctx.made = {}
		local folder = Players.LocalPlayer:WaitForChild("PlayerScripts"):WaitForChild("Client"):WaitForChild("Leaderboards")
		ctx.folder = folder
		-- The live feed: its boards are swapped for the test and put back.
		ctx.state = (require(folder:WaitForChild("LeaderboardFeed") :: ModuleScript) :: any).get()
		ctx.boards = ctx.state.boards
	end,

	run = function(ctx: any)
		local LobbyRibbon = require(ctx.folder:WaitForChild("LobbyRibbon") :: ModuleScript) :: any
		local RibbonBuilder = require(ctx.folder:WaitForChild("RibbonBuilder") :: ModuleScript) :: any
		local C = require(ctx.folder:WaitForChild("RibbonConfig") :: ModuleScript) :: any

		-- the choice of rank
		local best = LobbyRibbon.bestRank
		same("nothing sent", best(nil, WEARER), nil)
		same("on no board", best({ soloScore = board(nil), duelsWon = board(nil) }, WEARER), nil)
		same("one board", best({ soloScore = board(nil), teamScore = board(6) }, WEARER), 6)
		same("best of three", best({ soloScore = board(9), teamScore = board(2), duelsWon = board(4) }, WEARER), 2)
		same("unread board", best({ soloScore = board(1, false), duelsWon = board(5) }, WEARER), 5)

		-- following a player
		local wearer = Instance.new("Folder")
		table.insert(ctx.made, wearer)
		local shown: number? = nil
		local calls = 0
		local function goTo(state: string)
			wearer:SetAttribute(Arena.STATE_ATTRIBUTE, state)
			task.wait(SETTLE_SEC)
		end
		ctx.state.boards = { soloScore = board(3) }
		wearer:SetAttribute(Arena.STATE_ATTRIBUTE, Arena.PlayerState.InLobby)
		local stop = LobbyRibbon.follow(wearer, WEARER, function(rank: number?)
			shown = rank
			calls += 1
		end)
		ctx.stop = stop
		task.wait(SETTLE_SEC)
		same("in the lobby", shown, 3)
		goTo(Arena.PlayerState.InArena)
		same("in an arena", shown, nil)
		goTo(Arena.PlayerState.InLobby)
		same("back in the lobby", shown, 3)
		local before = calls
		goTo(Arena.PlayerState.Queued)
		same("queued", shown, 3)
		same("nothing changed, nothing drawn", calls, before)
		ctx.state.boards = { soloScore = board(nil) }
		goTo(Arena.PlayerState.InLobby)
		same("off the board", shown, nil)
		stop()
		ctx.state.boards = { soloScore = board(3) }
		goTo(Arena.PlayerState.Queued)
		same("stopped", shown, nil)
		ctx.state.boards = ctx.boards

		-- the picture, in front of the camera so that it is laid out
		local camera = workspace.CurrentCamera :: Camera
		for _, name in NAMES do
			local anchor = Instance.new("Part")
			anchor.Anchored = true
			anchor.CanCollide = false
			anchor.Transparency = 1
			anchor.CFrame = camera.CFrame * CFrame.new(0, 0, -VIEW_DISTANCE)
			anchor.Parent = workspace
			table.insert(ctx.made, anchor)
			local plate = NameplateBuilder.build(anchor)
			plate.gui.AlwaysOnTop = true
			plate.gui.Parent = anchor
			plate:setName(name)
			local ribbon = RibbonBuilder.build(plate.badge)
			same("a new ribbon", ribbon.frame.Visible, false)
			for rank = 1, 10 do
				ribbon:setRank(rank)
				local number = ribbon.frame:FindFirstChild("Number", true) :: TextLabel
				local face = number.Parent :: Frame
				same(`rank {rank}: number`, number.Text, tostring(rank))
				same(`rank {rank}: colour`, face.BackgroundColor3, (C.MEDALS[rank] or C.NAVY).face)
			end
			task.wait(SETTLE_SEC)
			local label = plate.gui:FindFirstChild("PlayerName", true) :: TextLabel
			assert(label.AbsoluteSize.X > 0, "the plate was not laid out")
			local nameLeft = label.AbsolutePosition.X + (label.AbsoluteSize.X - label.TextBounds.X) / 2
			local ribbonRight = plate.badge.AbsolutePosition.X + plate.badge.AbsoluteSize.X
			assert(ribbonRight <= nameLeft, `{name}: the ribbon reaches {ribbonRight}, the name starts at {nameLeft}`)
			-- a billboard does not draw what is wholly outside it
			assert(plate.badge.AbsolutePosition.X >= plate.gui.AbsolutePosition.X - 1, `{name}: the ribbon is outside the billboard`)
			ribbon:setRank(nil)
			same("taken off", ribbon.frame.Visible, false)
			plate:destroy()
		end
	end,

	teardown = function(ctx: any)
		ctx.state.boards = ctx.boards
		if ctx.stop then
			ctx.stop()
		end
		for _, instance in ctx.made do
			instance:Destroy()
		end
	end,
}
