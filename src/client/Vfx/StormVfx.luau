--!strict

----------------------------------------------------------------------
-- StormVfx
----------------------------------------------------------------------
-- Draws one storm from its marker part: the ring on the floor, filling until
-- the storm starts to act; then low ice on the edge, snow and ice carried
-- round inside, and the wind. StormVfxController is the only caller.
--
-- The ring's outer edge is the storm's exact radius and is always drawn.
-- Reduced effects thins the snow only. Everything collides with nothing, runs
-- on the shared clock, and goes with the marker.
----------------------------------------------------------------------

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local C = require(ReplicatedStorage.Shared.Skills.StormConstants)
local CosmeticRing = require(ReplicatedStorage.Shared.Vfx.CosmeticRing)
local LoopSound = require(ReplicatedStorage.Shared.Vfx.LoopSound)
local Settings = require(ReplicatedStorage.Shared.Settings)
local SkillVisuals = require(ReplicatedStorage.Shared.Skills.SkillVisuals)
local VfxConfig = require(ReplicatedStorage.Shared.Vfx.VfxConfig)
local makeInert = require(ReplicatedStorage.Shared.Vfx.makeInert)

local FOLDER_NAME = "StormVfx"
local TURN = math.pi * 2
-- A part cannot be smaller than this on any side.
local MIN_SIZE_STUDS = 0.05

type Spike = { part: BasePart, size: Vector3, foot: CFrame }

type Flake = {
	part: BasePart,
	size: number,
	orbit: number,
	phase: number,
	turnsPerSec: number,
	spin: Vector3,
	fallPerSec: number,
	fallOffset: number,
}

export type Drawing = {
	step: (now: number) -> (),
	destroy: () -> (),
}

local StormVfx = {}

local rng = Random.new()

local function within(range: NumberRange): number
	return rng:NextNumber(range.Min, range.Max)
end

local function pick(colors: { Color3 }): Color3
	return colors[rng:NextInteger(1, #colors)]
end

local function solid(className: "Part" | "WedgePart", name: string, color: Color3, parent: Instance): BasePart
	local part = Instance.new(className) :: BasePart
	part.Name = name
	part.Color = color
	part.Material = Enum.Material.SmoothPlastic
	part.Size = Vector3.one * MIN_SIZE_STUDS
	makeInert(part, true)
	part.Parent = parent
	return part
end

local function buildSpikes(centre: Vector3, radius: number, folder: Folder): { Spike }
	local params = RaycastParams.new()
	params.RespectCanCollide = true
	params.IgnoreWater = true
	local spikes: { Spike } = {}
	for index = 1, C.SPIKE_COUNT do
		local angle = TURN * index / C.SPIKE_COUNT
		local outward = Vector3.new(math.cos(angle), 0, math.sin(angle))
		local at = centre + outward * radius
		local floor = workspace:Raycast(
			at + Vector3.yAxis * C.SPIKE_PROBE_UP_STUDS,
			-Vector3.yAxis * (C.SPIKE_PROBE_UP_STUDS + C.SPIKE_PROBE_DOWN_STUDS),
			params
		)
		local foot = if floor then floor.Position else at
		local height = within(C.SPIKE_HEIGHT)
		local width = height * C.SPIKE_WIDTH_SHARE
		table.insert(spikes, {
			part = solid("WedgePart", "StormSpike", pick(C.SPIKE_COLORS), folder),
			size = Vector3.new(width, height, width),
			-- Leaning out, so the ring's inside stays clear.
			foot = CFrame.lookAlong(foot, outward) * CFrame.Angles(math.rad(-C.SPIKE_TILT_DEG), 0, 0),
		})
	end
	return spikes
end

local function buildFlakes(folder: Folder): { Flake }
	local flakes: { Flake } = {}
	local count = if Settings.isReducedVfx() then C.FLAKE_REDUCED_COUNT else C.FLAKE_COUNT
	for _ = 1, count do
		table.insert(flakes, {
			part = solid("Part", "StormFlake", pick(C.FLAKE_COLORS), folder),
			size = within(C.FLAKE_SIZE),
			orbit = within(C.FLAKE_ORBIT),
			phase = rng:NextNumber() * TURN,
			turnsPerSec = within(C.FLAKE_TURNS_PER_SEC),
			spin = Vector3.new(within(C.FLAKE_SPIN_PER_SEC), within(C.FLAKE_SPIN_PER_SEC), 0) * TURN,
			fallPerSec = within(C.FLAKE_FALL_STUDS_PER_SEC),
			fallOffset = rng:NextNumber() * C.FLAKE_CEILING_STUDS,
		})
	end
	return flakes
end

-- nil for a marker without its attributes.
function StormVfx.draw(marker: BasePart): Drawing?
	local radius = marker:GetAttribute(C.Attribute.RADIUS)
	local landedAt = marker:GetAttribute(C.Attribute.LANDED_AT)
	local armsAt = marker:GetAttribute(C.Attribute.ARMS_AT)
	local endsAt = marker:GetAttribute(C.Attribute.ENDS_AT)
	if type(radius) ~= "number" or type(landedAt) ~= "number" or type(armsAt) ~= "number" or type(endsAt) ~= "number" then
		return nil
	end
	local centre = marker.Position

	local folder = Instance.new("Folder")
	folder.Name = FOLDER_NAME
	folder.Parent = workspace

	local ring = CosmeticRing.new(centre, {
		radius = radius,
		color = C.RING_COLOR,
		fillColor = C.RING_FILL_COLOR,
		strokeStuds = C.RING_STROKE_STUDS,
		fillTransparency = C.RING_FILL_TRANSPARENCY,
	})
	ring.part.Parent = folder

	local spikes: { Spike }? = nil
	local flakes: { Flake }? = nil
	local wind: Sound? = nil
	local windOver = false

	local function step(now: number)
		ring.setFill((now - landedAt) / math.max(armsAt - landedAt, MIN_SIZE_STUDS))
		local age = now - armsAt
		if age < 0 then
			return
		end
		if not spikes then
			spikes = buildSpikes(centre, radius, folder)
			flakes = buildFlakes(folder)
			wind = LoopSound.start(ring.part, VfxConfig.SFX.stormLoop, C.LOOP_VOLUME)
		end
		if not windOver and now >= endsAt - C.LOOP_FADE_SEC then
			windOver = true
			LoopSound.stop(wind, C.LOOP_FADE_SEC)
		end

		local grown = math.clamp(age / C.SPIKE_POP_SEC, 0, 1)
		for _, spike in spikes :: { Spike } do
			local size = (spike.size * grown):Max(Vector3.one * MIN_SIZE_STUDS)
			spike.part.Size = size
			spike.part.CFrame = spike.foot * CFrame.new(0, size.Y / 2, 0)
		end

		local scale = math.clamp(math.min(age / C.FLAKE_GROW_SEC, (endsAt - now) / C.FLAKE_FADE_SEC), 0, 1)
		for _, flake in flakes :: { Flake } do
			local angle = flake.phase + age * flake.turnsPerSec * TURN
			local fallen = (flake.fallOffset + age * flake.fallPerSec) % C.FLAKE_CEILING_STUDS
			local reach = radius * flake.orbit
			local spin = flake.spin * age
			flake.part.Size = Vector3.one * math.max(flake.size * scale, MIN_SIZE_STUDS)
			flake.part.CFrame = CFrame.new(
				centre.X + math.cos(angle) * reach,
				centre.Y + C.FLAKE_CEILING_STUDS - fallen,
				centre.Z + math.sin(angle) * reach
			) * CFrame.Angles(spin.X, spin.Y, 0)
		end
	end

	return {
		step = step,
		destroy = function()
			SkillVisuals.spawnEffectAtPoint(centre, C.Vfx.END)
			ring.destroy()
			folder:Destroy()
		end,
	}
end

return StormVfx
