--!strict

----------------------------------------------------------------------
-- cosmetic_shot_ends_on_cue — a drawn shot stops where the server says
----------------------------------------------------------------------
-- `CosmeticProjectile.finish`, the client's half of the proximity fuze: the
-- named shot stops at the given point and goes dark, drawing nothing; another
-- shot in the air flies on. NOT covered: the broadcast, and how it looks.
----------------------------------------------------------------------

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local CosmeticProjectile = require(ReplicatedStorage.Shared.Vfx.CosmeticProjectile)

local ORIGIN = Vector3.new(1600, 900, 0)
local LANE = Vector3.new(20, 0, 0)
local SPEED = 20
local LIFETIME_SEC = 3
local FLY_SEC = 0.3
-- Far below any id a running server has reached.
local ENDED_ID = -1
local OTHER_ID = -2
local END_POINT = ORIGIN + Vector3.new(0, 0, 4)
local NEAR_ENOUGH = 0.01

type Ctx = {
	ended: BasePart?,
	other: BasePart?,
	otherBefore: Vector3,
	draws: number,
}

local function launch(ctx: Ctx, shotId: number, origin: Vector3): BasePart?
	local before: { [Instance]: true } = {}
	for _, child in workspace:GetChildren() do
		before[child] = true
	end
	CosmeticProjectile.launch({
		shotId = shotId,
		origin = origin,
		direction = Vector3.zAxis,
		speed = SPEED,
		size = Vector3.one,
		color = Color3.new(1, 0, 0),
		lifetimeSec = LIFETIME_SEC,
		drawAt = function()
			ctx.draws += 1
		end,
	})
	for _, child in workspace:GetChildren() do
		if not before[child] and child.Name == "CosmeticProjectile" and child:IsA("BasePart") then
			return child
		end
	end
	return nil
end

return {
	name = "cosmetic_shot_ends_on_cue",

	run = function(ctx: Ctx)
		ctx.draws = 0
		ctx.ended = launch(ctx, ENDED_ID, ORIGIN)
		ctx.other = launch(ctx, OTHER_ID, ORIGIN + LANE)
		task.wait(FLY_SEC)
		CosmeticProjectile.finish(ENDED_ID, END_POINT)
		-- A cue for a shot that has already ended is ignored.
		CosmeticProjectile.finish(ENDED_ID, ORIGIN)
		ctx.otherBefore = if ctx.other then ctx.other.Position else ORIGIN
		task.wait(FLY_SEC)
	end,

	verify = function(ctx: Ctx): (boolean, string?)
		local ended, other = ctx.ended, ctx.other
		if not ended or not other then
			return false, "a shot was not drawn"
		end
		if (ended.Position - END_POINT).Magnitude > NEAR_ENOUGH then
			return false, "the ended shot is at " .. tostring(ended.Position)
		end
		if ended.Transparency ~= 1 then
			return false, "the ended shot is still visible"
		end
		if other.Transparency == 1 or other.Position.Z <= ctx.otherBefore.Z then
			return false, "the cue stopped another shot"
		end
		if ctx.draws ~= 0 then
			return false, "ending the shot drew an effect; the server sends the blast"
		end
		return true, "the named shot stopped at the point; the other flew on"
	end,

	teardown = function(ctx: Ctx)
		if ctx.ended then
			ctx.ended:Destroy()
		end
		if ctx.other then
			ctx.other:Destroy()
		end
	end,
}
