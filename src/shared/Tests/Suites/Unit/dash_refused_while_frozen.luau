--!strict

----------------------------------------------------------------------
-- dash_refused_while_frozen
----------------------------------------------------------------------
-- `DashController:trigger` does nothing for a frozen character. On a stand-in
-- rig with the two moves counted instead of performed.
----------------------------------------------------------------------

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local DashController = require(ReplicatedStorage.Shared.Character.DashController)
local SkillConstants = require(ReplicatedStorage.Shared.Skills.SkillConstants)

type Ctx = { rig: Model?, whileFrozen: number, after: number }

return {
	name = "dash_refused_while_frozen",

	run = function(ctx: Ctx)
		local rig = Instance.new("Model")
		ctx.rig = rig
		local humanoid = Instance.new("Humanoid")
		Instance.new("Animator").Parent = humanoid
		humanoid.Parent = rig
		local root = Instance.new("Part")
		root.Name = "HumanoidRootPart"
		root.Parent = rig

		local moves = 0
		local function count()
			moves += 1
		end
		local dash = DashController.new(rig) :: any
		dash._enabled = true
		dash._performDash = count
		dash._performRoll = count

		rig:SetAttribute(SkillConstants.FROZEN_ATTRIBUTE, true)
		dash:trigger()
		ctx.whileFrozen = moves
		rig:SetAttribute(SkillConstants.FROZEN_ATTRIBUTE, nil)
		dash:trigger()
		ctx.after = moves
	end,

	verify = function(ctx: Ctx): (boolean, string?)
		if ctx.whileFrozen ~= 0 then
			return false, "a frozen character dashed"
		end
		if ctx.after ~= 1 then
			return false, string.format("%d moves after the thaw, expected 1", ctx.after)
		end
		return true, "refused while frozen, back after"
	end,

	teardown = function(ctx: Ctx)
		if ctx.rig then
			ctx.rig:Destroy()
		end
	end,
}
