--!strict

----------------------------------------------------------------------
-- ward_letter_follows — a ward letter is drawn where the server has it
----------------------------------------------------------------------
-- The running LetterBlockAnimator rewrites every block's pivot, so a letter
-- that only the server moves is drawn where it spawned (seen 2026-12-31: the
-- boss walked away from its ward letters). A letter built on this client
-- only, high over everything, is given a new published position and must be
-- there when a frame is drawn.
----------------------------------------------------------------------

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local LetterBlocks = require(ReplicatedStorage.Shared.LetterBlocks)
local WardConstants = require(ReplicatedStorage.Shared.BlockSpawner.WardConstants)

local SPAWNED_AT = Vector3.new(500, 1200, 500)
local MOVED_TO = SPAWNED_AT + Vector3.new(20, 0, 0)
local SETTLE_SEC = 1.5
-- The bob is half a stud.
local TOLERANCE_STUDS = 1

return {
	name = "ward_letter_follows",

	run = function(ctx: any)
		local block = LetterBlocks.spawn("A", "red", CFrame.new(SPAWNED_AT), workspace)
		ctx.block = block
		block:SetAttribute(WardConstants.POSITION_ATTRIBUTE, SPAWNED_AT)
		task.wait(SETTLE_SEC)
		block:SetAttribute(WardConstants.POSITION_ATTRIBUTE, MOVED_TO)
		task.wait(SETTLE_SEC)
		RunService.PreRender:Wait()
		ctx.offBy = (block:GetPivot().Position - MOVED_TO).Magnitude
	end,

	verify = function(ctx: any): (boolean, string?)
		if ctx.offBy == nil then
			return false, "the test did not finish"
		end
		if ctx.offBy > TOLERANCE_STUDS then
			return false, string.format("the letter was drawn %.1f studs from its published position", ctx.offBy)
		end
		return true, nil
	end,

	teardown = function(ctx: any)
		if ctx.block then
			ctx.block:Destroy()
		end
	end,
}
