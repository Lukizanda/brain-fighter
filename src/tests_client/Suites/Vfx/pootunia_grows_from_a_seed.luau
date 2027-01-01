--!strict

----------------------------------------------------------------------
-- pootunia_grows_from_a_seed — a plant comes up where a thrown seed lands
----------------------------------------------------------------------
-- Two plants, drawn by hand from markers of their own on no floor at all: one
-- just cast, whose seed has to cross from the caster before anything stands
-- there, and one this player hears of late, which stands at once. A third goes
-- away while its seed is in the air and must leave nothing behind.
--
-- NOT covered: the arm swing, which takes the caster's own character.
----------------------------------------------------------------------

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local C = require(ReplicatedStorage.Shared.Vfx.PootuniaConstants)

local AT = Vector3.new(700, 1400, 700)
local THROWN_FROM = AT + Vector3.new(-6, 4, 0)
local PLANT, SEED = "PootuniaVfx", "PootuniaSeedVfx"
local LIFE_SEC = 16
local LONG_AGO_SEC = 5
local NEAR = 1

return {
	name = "pootunia_grows_from_a_seed",

	run = function(_ctx: any)
		local client = Players.LocalPlayer:WaitForChild("PlayerScripts"):WaitForChild("Client")
		local PootuniaVfx = require(client:WaitForChild("Vfx"):WaitForChild("PootuniaVfx") :: ModuleScript) :: any
		local drawings: { any } = {}

		local function near(name: string): Model?
			for _, item in workspace:GetChildren() do
				if item.Name == name and item:IsA("Model") and (item:GetPivot().Position - AT).Magnitude < 20 then
					return item
				end
			end
			return nil
		end
		-- Untagged, so that only this test draws it.
		local function draw(plantedAt: number): any
			local marker = Instance.new("Part")
			marker.Position = AT
			marker:SetAttribute(C.Attribute.OWNER_ID, 0)
			marker:SetAttribute(C.Attribute.HEAL_RADIUS, 8)
			marker:SetAttribute(C.Attribute.PLANTED_AT, plantedAt)
			marker:SetAttribute(C.Attribute.ENDS_AT, plantedAt + LIFE_SEC)
			marker:SetAttribute(C.Attribute.HEALTH, 1)
			marker:SetAttribute(C.Attribute.THROWN_FROM, THROWN_FROM)
			local drawing = PootuniaVfx.draw(marker, false)
			table.insert(drawings, drawing)
			return drawing
		end

		local function scenario()
			local now = workspace:GetServerTimeNow()
			local thrown = draw(now)
			thrown.step(now, 0)
			assert(not near(SEED), "the seed leaves before the arm is up")
			-- A moment past it: the throw started a little after `now`.
			local leavesAt = now + C.THROW_RELEASE_SEC + 0.02
			thrown.step(leavesAt, 0)
			local seed = near(SEED)
			assert(seed, "no seed is thrown")
			local start = (seed:FindFirstChild("Seed") :: BasePart).Position
			assert((start - THROWN_FROM).Magnitude < NEAR, `the seed starts {start - THROWN_FROM} off its caster's hand`)
			assert(not near(PLANT), "the plant stands before its seed lands")

			thrown.step(leavesAt + C.SEED_SEC / 2, 0)
			local middle = (seed:FindFirstChild("Seed") :: BasePart).Position
			assert(middle.Y > THROWN_FROM.Y, "the seed is not lobbed")

			thrown.step(now + C.SEED_LANDS_BY_SEC, 0)
			assert(not near(SEED), "the seed is still there after landing")
			assert(near(PLANT), "no plant comes up where the seed landed")
			thrown.destroy()

			local late = draw(now - LONG_AGO_SEC)
			late.step(now, 0)
			assert(near(PLANT) and not near(SEED), "a plant heard of late does not just stand there")
			late.destroy()

			now = workspace:GetServerTimeNow()
			local cut = draw(now)
			cut.step(now + C.THROW_RELEASE_SEC + 0.02, 0)
			assert(near(SEED), "no seed to cut short")
			cut.leave(now)
			assert(cut.step(now, 0) == false, "a plant gone in mid-throw goes on")
			cut.destroy()
			assert(not near(SEED) and not near(PLANT), "something is left behind")
		end

		local ok, problem = pcall(scenario :: () -> any)
		for _, drawing in drawings do
			drawing.destroy()
		end
		assert(ok, problem)
	end,
}
