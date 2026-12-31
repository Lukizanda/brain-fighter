--!strict

----------------------------------------------------------------------
-- letter_streams_whole — a spawned letter reaches a client in one piece
----------------------------------------------------------------------
-- LetterBlockAnimator shrinks and regrows a new block. A part that arrives
-- while the block is shrunk is regrown too large and hides the letter, so a
-- block must stream atomically.
--
-- NOT covered: the streaming itself, which is the engine's.
----------------------------------------------------------------------

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local LetterBlocks = require(ReplicatedStorage.Shared.LetterBlocks)

local SPAWN_AT = CFrame.new(500, 1200, 500)

return {
	name = "letter_streams_whole",

	run = function(ctx: any)
		local block = LetterBlocks.spawn("A", "red", SPAWN_AT, workspace)
		ctx.mode = block.ModelStreamingMode
		block:Destroy()
	end,

	verify = function(ctx: any): (boolean, string?)
		if ctx.mode ~= Enum.ModelStreamingMode.Atomic then
			return false, "a letter block streams as " .. tostring(ctx.mode)
		end
		return true, nil
	end,
}
