--!strict

----------------------------------------------------------------------
-- TargetAim
----------------------------------------------------------------------
-- What a tap on the world means: a letter block, or in a duel the rival or
-- their turret plant (wiki/design/pvp-spells.md § Tap to target).
--
-- The letter always wins. BlockAim is asked first and a target only counts
-- when it finds nothing, so what glows under the pointer is still what pops.
-- A target needs no exact tap: anything within a margin round its body will
-- do. The player must be able to see it.
----------------------------------------------------------------------

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Hittables = require(ReplicatedStorage.Shared.Skills.Hittables)
local LineOfSight = require(ReplicatedStorage.Shared.Skills.LineOfSight)
local Plants = require(ReplicatedStorage.Shared.Skills.Plants)
local PootuniaConstants = require(ReplicatedStorage.Shared.Vfx.PootuniaConstants)
local BlockAim = require(script.Parent.BlockAim)

local HALF = 0.5
-- How far up a plant the camera must see: just under its tip.
local TOP_SHARE = 0.9
-- How far from a target's body a tap still picks it, as a share of the
-- viewport's height. With the body itself this makes a plant across the arena
-- a finger wide on a phone.
local MARGIN_SCREEN_FRACTION = 0.06
-- What a tap must land near: a rival's body round their root part, and a
-- plant's whole bulb.
local RIVAL_BODY_STUDS = Vector3.new(4, 6, 4)
local PLANT_BODY_STUDS = PootuniaConstants.BODY_SIZE

type Body = { centre: Vector3, size: Vector3, top: Vector3 }
type Candidate = { model: Model, top: Vector3, gap: number, offCentre: number }

local TargetAim = {}

-- Everyone a tap could pick: nothing unless a rival's plant stands, because
-- without one the rival is the target already.
local function candidatesFor(character: Model): { Hittables.Hittable }
	local candidates = Plants.hostileTo(character)
	if #candidates == 0 then
		return candidates
	end
	local arenaId = Hittables.arenaOfSource(character)
	for _, rig in Hittables.collect(Players:GetPlayers(), arenaId) do
		if rig.model ~= character then
			table.insert(candidates, rig)
		end
	end
	return candidates
end

local function bodyOf(h: Hittables.Hittable): Body
	local marker = Plants.markerOf(h.model)
	if marker then
		return {
			centre = marker.Position + Vector3.yAxis * PLANT_BODY_STUDS.Y * HALF,
			size = PLANT_BODY_STUDS,
			top = marker.Position + Vector3.yAxis * PLANT_BODY_STUDS.Y * TOP_SHARE,
		}
	end
	return { centre = h.hrp.Position, size = RIVAL_BODY_STUDS, top = h.hrp.Position }
end

local function pickTarget(camera: Camera, character: Model, point: Vector2): Model?
	local viewportHeight = camera.ViewportSize.Y
	local margin = viewportHeight * MARGIN_SCREEN_FRACTION
	local pixelsPerStudAtOne = viewportHeight * HALF / math.tan(math.rad(camera.FieldOfView) * HALF)

	local near: { Candidate } = {}
	for _, h in candidatesFor(character) do
		local body = bodyOf(h)
		local screen = camera:WorldToViewportPoint(body.centre)
		if screen.Z <= 0 then
			continue
		end
		local size = body.size * (pixelsPerStudAtOne / screen.Z)
		local offset = Vector2.new(math.abs(point.X - screen.X), math.abs(point.Y - screen.Y))
		local gap = Vector2.new(
			math.max(0, offset.X - math.max(size.X, size.Z) * HALF),
			math.max(0, offset.Y - size.Y * HALF)
		).Magnitude
		if gap <= margin then
			table.insert(near, { model = h.model, top = body.top, gap = gap, offCentre = offset.Magnitude })
		end
	end
	table.sort(near, function(a: Candidate, b: Candidate): boolean
		if a.gap ~= b.gap then
			return a.gap < b.gap
		end
		return a.offCentre < b.offCentre
	end)
	for _, candidate in near do
		if LineOfSight.canSee(character, candidate.model)
			or LineOfSight.canSeePoint(camera.CFrame.Position, candidate.top) then
			return candidate.model
		end
	end
	return nil
end

-- `point` and `held` as BlockAim.pick takes them. At most one of the two
-- answers is not nil.
function TargetAim.pick(camera: Camera, character: Model, point: Vector2, held: Model?): (BlockAim.Aim?, Model?)
	local aim = BlockAim.pick(camera, character, point, held)
	if aim then
		return aim, nil
	end
	return nil, pickTarget(camera, character, point)
end

return TargetAim
