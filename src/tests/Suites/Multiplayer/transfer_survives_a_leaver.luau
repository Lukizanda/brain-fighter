--!strict

----------------------------------------------------------------------
-- transfer_survives_a_leaver — gone, or never loading, during a transfer
----------------------------------------------------------------------
-- The real `SessionRegistry.transferDetached` with a stand-in for the player:
-- a table with the members the registry uses, since the harness has one real
-- Player and cannot disconnect it. The stand-in has no character, so the
-- transfer has to load one, and:
--
--   leaves       disappears mid-load; PlayerRemoving's unassign never ran
--   moves        leaves the session mid-load, then the character arrives
--   throws       LoadCharacterAsync errors
--
-- Each time the caller gets control back at once, the answer is false, and
-- the test arena's roster ends empty. Then CharacterPlacement alone: a load
-- that never returns is given up on, and a pad is picked after the load.
--
-- NOT covered: a real client disconnecting (needs a second client).
----------------------------------------------------------------------

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")

local NoOpMode = require(ReplicatedStorage.Shared.GameMode.Modes.NoOpMode)
local CharacterPlacement = require(ServerScriptService.Server.GameMode.Scripts.CharacterPlacement)
local SessionRegistry = require(ServerScriptService.Server.GameMode.Scripts.SessionRegistry)

local TEST_ARENA = "LeaverTest"
local LOAD_SEC = 0.3
local ANSWER_TIMEOUT_SEC = 3
local SHORT_TIMEOUT_SEC = 0.3
local PAD = CFrame.new(0, 5000, 0)

type Ctx = {
	leaverProblems: { string },
	leaverFakes: { any },
	leaverModels: { Model },
}

local function newModel(ctx: Ctx): Model
	local model = Instance.new("Model")
	table.insert(ctx.leaverModels, model)
	return model
end

-- `onLoad` is the body of LoadCharacterAsync.
local function newFake(ctx: Ctx, name: string, onLoad: (fake: any) -> ()): any
	local fake: any = { Name = name, UserId = 0, Parent = workspace, Character = nil }
	function fake.SetAttribute() end
	function fake.LoadCharacterAsync()
		onLoad(fake)
	end
	table.insert(ctx.leaverFakes, fake)
	return fake
end

return {
	name = "transfer_survives_a_leaver",

	setup = function(ctx: Ctx)
		ctx.leaverProblems = {}
		ctx.leaverFakes = {}
		ctx.leaverModels = {}
		SessionRegistry.create(TEST_ARENA, NoOpMode)
	end,

	run = function(ctx: Ctx)
		local function check(condition: boolean, message: string)
			if not condition then
				table.insert(ctx.leaverProblems, message)
			end
		end

		-- Transfers `fake`, runs `midLoad` once the caller has control back,
		-- and waits for the answer.
		local function transfer(label: string, fake: any, midLoad: (() -> ())?)
			local answer: { moved: boolean? } = {}
			SessionRegistry.transferDetached(fake, TEST_ARENA, function(moved: boolean)
				answer.moved = moved
			end)
			if midLoad then
				check(answer.moved == nil, label .. ": the caller waited for the load")
				midLoad()
			end
			local deadline = os.clock() + ANSWER_TIMEOUT_SEC
			while answer.moved == nil and os.clock() < deadline do
				task.wait()
			end
			check(answer.moved == false, string.format("%s: answered %s", label, tostring(answer.moved)))
		end

		local leaver = newFake(ctx, "Leaver", function()
			task.wait(LOAD_SEC)
		end)
		transfer("leaves", leaver, function()
			leaver.Parent = nil
		end)
		check(SessionRegistry.forPlayer(leaver) == nil, "leaves: still mapped to a session")
		check(#(SessionRegistry.rosterOf(TEST_ARENA) or {}) == 0, "leaves: still on the roster")

		local moverBody = newModel(ctx)
		local moverPivot = moverBody:GetPivot()
		local mover = newFake(ctx, "Mover", function(fake: any)
			task.wait(LOAD_SEC)
			fake.Character = moverBody
		end)
		transfer("moves", mover, function()
			-- Off the roster but still on the server, as a second transfer leaves them.
			SessionRegistry.unassign(mover)
		end)
		check(moverBody:GetPivot() == moverPivot, "moves: placed in the arena it had left")
		check(#(SessionRegistry.rosterOf(TEST_ARENA) or {}) == 0, "moves: still on the roster")

		local thrower = newFake(ctx, "Thrower", function()
			error("deliberate load error", 0)
		end)
		transfer("throws", thrower, nil)

		-- A load that never comes back.
		local startedAt = os.clock()
		local placed = CharacterPlacement.loadAndPlace({
			body = {
				load = function()
					coroutine.yield()
				end,
				current = function(): Model?
					return nil
				end,
				isPresent = function(): boolean
					return true
				end,
			},
			isCurrent = function(): boolean
				return true
			end,
			pickSpawn = function(): CFrame
				return PAD
			end,
			timeoutSec = SHORT_TIMEOUT_SEC,
		})
		check(not placed, "never loads: reported as placed")
		check(os.clock() - startedAt < ANSWER_TIMEOUT_SEC, "never loads: not given up on in time")

		-- The pad is picked with the character already there.
		local body = newModel(ctx)
		local loaded = false
		local pickedAfterLoad = false
		placed = CharacterPlacement.loadAndPlace({
			body = {
				load = function()
					task.wait(LOAD_SEC)
					loaded = true
				end,
				current = function(): Model?
					return body
				end,
				isPresent = function(): boolean
					return true
				end,
			},
			isCurrent = function(): boolean
				return true
			end,
			pickSpawn = function(): CFrame
				pickedAfterLoad = loaded
				return PAD
			end,
		})
		check(placed and body:GetPivot().Position == PAD.Position, "loads: not placed on the pad")
		check(pickedAfterLoad, "loads: the pad was picked before the character loaded")
	end,

	teardown = function(ctx: Ctx)
		for _, fake in ctx.leaverFakes do
			SessionRegistry.unassign(fake)
		end
		SessionRegistry.destroy(TEST_ARENA)
		for _, model in ctx.leaverModels do
			model:Destroy()
		end
	end,

	verify = function(ctx: Ctx): (boolean, string?)
		if #ctx.leaverProblems > 0 then
			return false, table.concat(ctx.leaverProblems, "; ")
		end
		return true, nil
	end,
}
