--!strict

----------------------------------------------------------------------
-- bomb_seeker_hits_plant — a Pootunia in a seeker's path takes the burst, at one health each, and spares whoever is behind it
----------------------------------------------------------------------
-- As bomb_seeker_hits_wall, with the player's own plant as the cover. It is
-- narrower than a flight of seekers, so here they hardly spread, and it stands
-- near the player, where their paths meet.
--
-- Also the line test itself (`Hittables.drumEntry`): through the side, down
-- through the top, over, beside, short of it, and from inside.
----------------------------------------------------------------------

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerStorage = game:GetService("ServerStorage")

local Hittables = require(ReplicatedStorage.Shared.Skills.Hittables)
local Plants = require(ReplicatedStorage.Shared.Skills.Plants)
local Pootunia = require(ReplicatedStorage.Shared.Skills.Pootunia)
local SkillConstants = require(ReplicatedStorage.Shared.Skills.SkillConstants)
local SkillDelivery = require(ReplicatedStorage.Shared.Skills.SkillDelivery)
local SpellRegistry = require(ReplicatedStorage.Shared.SpellRegistry)
local bombFixture = require(ServerStorage.Tests.Helpers.bombFixture)

local PLANT_Z = 75
local PLAYER_BEHIND_STUDS = 10
local SPACING_STUDS = 0.01
-- Its foot, far enough down that a seeker's height is the bulb's.
local PLANT_DROP_STUDS = 3.4

local DRUM = Vector3.new(4, 6, 4)
local TOLERANCE = 1e-3
local LINES: { { name: string, from: Vector3, delta: Vector3, want: number? } } = {
	{ name = "side", from = Vector3.new(0, 0, -10), delta = Vector3.new(0, 0, 20), want = 8 },
	{ name = "top", from = Vector3.new(0, 10, 0), delta = Vector3.new(0, -20, 0), want = 7 },
	{ name = "over", from = Vector3.new(0, 4, -10), delta = Vector3.new(0, 0, 20) },
	{ name = "beside", from = Vector3.new(2.5, 0, -10), delta = Vector3.new(0, 0, 20) },
	{ name = "short", from = Vector3.new(0, 0, -10), delta = Vector3.new(0, 0, 7) },
	{ name = "away", from = Vector3.new(0, 0, -10), delta = Vector3.new(0, 0, -20) },
	{ name = "inside", from = Vector3.zero, delta = Vector3.new(0, 0, 20) },
}

return {
	name = "bomb_seeker_hits_plant",

	setup = function(ctx: any)
		bombFixture.record(ctx)
	end,

	run = function(ctx: any)
		if not bombFixture.begin(ctx, bombFixture.spec({ bombSeekerSpacing = SPACING_STUDS })) then
			return
		end
		local player: Player = ctx.player
		local root: BasePart = ctx.root
		ctx.boss:AddTag(SkillConstants.BOSS_TAG)

		local playerAt = root.Position + Vector3.new(0, 0, PLANT_Z + PLAYER_BEHIND_STUDS)
		local character = player.Character
		local playerHumanoid = character and character:FindFirstChildOfClass("Humanoid")
		if not character or not playerHumanoid or not bombFixture.placePlayer(player, playerAt) then
			return
		end
		playerHumanoid.Health = playerHumanoid.MaxHealth

		local model = bombFixture.lobAndLand(ctx.bombs, ctx.clock, root.Position, nil)
		if not model then
			return
		end
		bombFixture.hatchAll(ctx.bombs, ctx.clock, model)
		local seeker = bombFixture.seeker(model, 1)
		local height = if seeker then seeker.Position.Y else root.Position.Y
		SkillDelivery.deliver(SpellRegistry.getSpell("green", 3).skill, {
			origin = CFrame.new(playerAt),
			source = character,
			target = Vector3.new(root.Position.X, height - PLANT_DROP_STUDS, root.Position.Z + PLANT_Z),
			mode = "authoritative",
		} :: any)
		local plant = Pootunia.plantOf(character)
		local plantHumanoid = plant and plant:FindFirstChildOfClass("Humanoid")
		if not plantHumanoid then
			return
		end
		ctx.planted = true
		ctx.ended = bombFixture.runUntil(ctx.bombs, ctx.clock, bombFixture.STEP_SEC, function()
			return model.Parent == nil
		end)
		ctx.worn = plantHumanoid.MaxHealth - plantHumanoid.Health
		task.wait(bombFixture.SETTLE_SEC)
		ctx.hits = 0
		for _, burst in ctx.bursts do
			ctx.hits += burst.hitCount
		end
	end,

	verify = function(ctx: any): (boolean, string?)
		for _, line in LINES do
			local got = Hittables.drumEntry(Vector3.zero, DRUM, line.from, line.delta)
			local right = if line.want then got ~= nil and math.abs(got - line.want) < TOLERANCE else got == nil
			if not right then
				return false, string.format("the %s line meets the drum at %s, expected %s", line.name, tostring(got), tostring(line.want))
			end
		end
		if not ctx.planted then
			return false, "no player, no puzzle landed, or no plant stood"
		end
		if not ctx.ended then
			return false, "the seekers did not all end at the plant"
		end
		if ctx.hits ~= 0 then
			return false, "a player behind the plant was hurt"
		end
		if #ctx.bursts == 0 or ctx.worn ~= #ctx.bursts * Plants.BOSS_HIT.amount then
			return false, string.format("%d seekers wore the plant by %s", #ctx.bursts, tostring(ctx.worn))
		end
		return true, nil
	end,

	teardown = function(ctx: any)
		if ctx.bf and ctx.bf.arenaId then
			Pootunia.endArena(ctx.bf.arenaId)
		end
		bombFixture.finish(ctx)
	end,
}
