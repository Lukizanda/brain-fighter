--!strict

----------------------------------------------------------------------
-- cover_shows_its_damage — cover answers every hit, and warns before it goes
----------------------------------------------------------------------
-- A stand-in wall on this client, its published attributes written here in
-- the server's place, drawn by the running BreakableWallVisuals: every hit
-- shakes it without moving the part players collide with, it reddens step by
-- step, one strong shot from breaking it throbs and sparks, and breaking or
-- mending it puts everything back.
--
-- NOT covered: how it looks and sounds.
----------------------------------------------------------------------

local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local C = require(ReplicatedStorage.Shared.Arena.BreakableWallConstants)

local POSITION = Vector3.new(400, 1700, 400)
local SIZE = Vector3.new(14, 8, 4)
local ART_COLOR = Color3.fromRGB(88, 103, 118)
local MAX_HEALTH = 8
local WORN_HEALTH = 4
local SETTLE_SEC = 0.1

return {
	name = "cover_shows_its_damage",

	run = function(ctx: any)
		local wall = Instance.new("Part")
		ctx.wall = wall
		wall.Anchored = true
		wall.Size = SIZE
		wall.Position = POSITION
		wall:SetAttribute(C.Authored.MaxHealth, MAX_HEALTH)
		wall:SetAttribute(C.Authored.SpellDamage, true)
		wall:SetAttribute(C.Published.Health, MAX_HEALTH)
		wall:SetAttribute(C.Published.State, C.State.Intact)
		local art = Instance.new("Part")
		art.Name = "Deco_1"
		art.Anchored = true
		art.CanCollide = false
		art.Color = ART_COLOR
		art.Size = SIZE + Vector3.one
		art.Position = POSITION
		art.Parent = wall
		wall.Parent = workspace
		CollectionService:AddTag(wall, C.TAG)
		task.wait(SETTLE_SEC)

		local function publish(health: number, state: string)
			wall:SetAttribute(C.Published.Health, health)
			wall:SetAttribute(C.Published.State, state)
			task.wait(SETTLE_SEC)
		end
		local function emitting(name: string): boolean
			local emitter = wall:FindFirstChild(name)
			return emitter ~= nil and emitter:IsA("ParticleEmitter") and emitter.Enabled
		end
		local function atRest(when: string)
			assert(art.Position == POSITION, when .. ": the art is out of place")
			assert(wall:FindFirstChild(C.BODY_COPY_NAME) == nil, when .. ": the body copy is still there")
		end
		local function redness(): number
			return art.Color.R - ART_COLOR.R
		end

		publish(MAX_HEALTH - 1, C.State.Intact)
		assert(art.CFrame ~= CFrame.new(POSITION), "a hit in the intact stage did not shake the art")
		assert(wall:FindFirstChild(C.BODY_COPY_NAME), "the wall's own body did not shake")
		assert(wall.Position == POSITION, "the part players collide with moved")
		task.wait(C.Hit.SHAKE_SEC + SETTLE_SEC)
		atRest("after a hit")
		assert(wall.Transparency == 0, "the wall's own body did not come back")
		local first = redness()
		assert(first > 0, "one hit left no red")

		publish(WORN_HEALTH, C.State.Cracked)
		task.wait(C.Hit.SHAKE_SEC + SETTLE_SEC)
		local second = redness()
		assert(second > first, "the red did not deepen with the damage")
		assert(emitting("WallSmoke"), "a worn wall does not smoke")

		publish(C.STRONGEST_SPELL_WALL_DAMAGE, C.State.Critical)
		task.wait(C.Hit.SHAKE_SEC + SETTLE_SEC)
		assert(emitting("WallSparks"), "a failing wall does not spark")
		local low, high = math.huge, -math.huge
		local untilTime = os.clock() + C.Failing.THROB_SEC
		while os.clock() < untilTime do
			low, high = math.min(low, redness()), math.max(high, redness())
			task.wait()
		end
		assert(low > second and high > low, "one strong shot from breaking, and it does not throb")

		publish(C.STRONGEST_SPELL_WALL_DAMAGE - 1, C.State.Critical)
		publish(0, C.State.Broken)
		atRest("broken mid-shake")
		assert(wall.Transparency == C.BROKEN_TRANSPARENCY, "a broken wall still shows")
		assert(not emitting("WallSmoke") and not emitting("WallSparks"), "a broken wall still smoulders")

		publish(MAX_HEALTH, C.State.Intact)
		assert(art.Color == ART_COLOR, "a mended wall is not its own colour")
	end,

	teardown = function(ctx: any)
		if ctx.wall then
			ctx.wall:Destroy()
		end
	end,
}
