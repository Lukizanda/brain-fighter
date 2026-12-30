--!strict

----------------------------------------------------------------------
-- spawn_hides_from_boss — which pad a boss fight sends a player to
----------------------------------------------------------------------
-- `SpawnManager.getBestSpawn` on a throwaway arena, high above the map:
-- two pads behind walls and one farther pad in the open. The picks: the
-- farther hidden pad, then the other hidden pad for a second player in the
-- same moment (both beat the open one, though it is farthest), and with the
-- walls gone the farthest pad.
----------------------------------------------------------------------

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")
local ServerStorage = game:GetService("ServerStorage")

local arenaEntryFixture = require(ServerStorage.Tests.Helpers.arenaEntryFixture)
local BossLocator = require(ReplicatedStorage.Shared.Boss.BossLocator)
local SpawnManager = require(ServerScriptService.Server.GameMode.Scripts.GameModeService.SpawnManager)

local TEST_ARENA = "SpawnHideTest"
local TEST_TAG = "SpawnHideTestPad"
local NO_TAG = "SpawnHideTestScenery"
local ORIGIN = Vector3.new(0, 3000, 0)
local HIDDEN_NEAR = ORIGIN + Vector3.new(60, 0, 0)
local HIDDEN_FAR = ORIGIN + Vector3.new(-80, 0, 0)
local OPEN = ORIGIN + Vector3.new(0, 0, 120)
local WALL_SIZE = Vector3.new(2, 40, 40)
local WALL_SHARE = 0.8 -- how far along the line from the boss to the pad
local SAME_PAD_STUDS = 5

-- Stand-ins: the pick reads only identity, name and `Character`.
local function stranger(name: string): any
	return { Name = name, Character = nil }
end

local function padAt(cframe: CFrame): string
	for name, position in { near = HIDDEN_NEAR, far = HIDDEN_FAR, open = OPEN } do
		if (cframe.Position - position).Magnitude < SAME_PAD_STUDS then
			return name
		end
	end
	return tostring(cframe.Position)
end

return {
	name = "spawn_hides_from_boss",

	run = function(ctx: any)
		local fixture = arenaEntryFixture.new()
		ctx.fixture = fixture
		for _, position in { HIDDEN_NEAR, HIDDEN_FAR, OPEN } do
			fixture:part(TEST_TAG, TEST_ARENA, CFrame.new(position))
		end
		fixture:part(NO_TAG, TEST_ARENA, CFrame.new(ORIGIN)).Name = BossLocator.POINT_NAME
		local walls: { BasePart } = {}
		for _, position in { HIDDEN_NEAR, HIDDEN_FAR } do
			local wall = fixture:part(NO_TAG, TEST_ARENA, CFrame.new(ORIGIN:Lerp(position, WALL_SHARE)))
			wall.Size = WALL_SIZE
			wall.CanCollide = true
			table.insert(walls, wall)
		end

		SpawnManager.registerArena(TEST_ARENA, TEST_TAG, true)
		local first, second = stranger("First"), stranger("Second")
		local roster = { first, second }
		ctx.first = padAt(SpawnManager.getBestSpawn(first, TEST_ARENA, roster))
		ctx.second = padAt(SpawnManager.getBestSpawn(second, TEST_ARENA, roster))
		ctx.again = padAt(SpawnManager.getBestSpawn(first, TEST_ARENA, roster))
		for _, wall in walls do
			wall.CanCollide = false
		end
		ctx.noCover = padAt(SpawnManager.getBestSpawn(stranger("Third"), TEST_ARENA, {}))
	end,

	verify = function(ctx: any): (boolean, string?)
		local got = string.format("%s, %s, %s, %s", ctx.first, ctx.second, ctx.again, ctx.noCover)
		return got == "far, near, far, open", "picked " .. got .. "; expected far, near, far, open"
	end,

	teardown = function(ctx: any)
		SpawnManager.unregisterArena(TEST_ARENA)
		if ctx.fixture then
			ctx.fixture:cleanup(nil)
		end
	end,
}
