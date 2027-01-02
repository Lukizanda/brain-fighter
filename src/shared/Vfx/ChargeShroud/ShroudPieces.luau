--!strict

----------------------------------------------------------------------
-- ShroudPieces — the rings of solid pieces circling a charging body.
----------------------------------------------------------------------
-- Posed each frame from an intensity (0 = tier 1, 1 = the top tier): more
-- pieces, longer, wider and faster as it climbs. Which pieces is
-- ShroudConfig's; when a charge starts and ends is ChargeShroudVfx's.
----------------------------------------------------------------------

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local ShroudConfig = require(ReplicatedStorage.Shared.Vfx.ChargeShroud.ShroudConfig)
local ShroudPart = require(ReplicatedStorage.Shared.Vfx.ChargeShroud.ShroudPart)

local ramp = ShroudConfig.ramp

-- Each piece sits this far round from the last. The golden angle keeps any
-- number of them spread out, so a piece can join without the rest shuffling.
local GOLDEN_ANGLE = math.pi * (3 - math.sqrt(5))
-- How far up its climb each piece starts from the last. Not a golden share:
-- that would tie height to angle and string every piece along one ribbon.
local CLIMB_SHARE = math.sqrt(2) - 1

-- A piece grows in, or shrinks away, over this long.
local GROW_SEC = 0.16

-- Everything turns this much faster at the top tier, and again while the
-- charge strains at what its caster can pay for.
local FULL_SPEED_FACTOR = 1.7
local STRAIN_SPEED_FACTOR = 1.6
-- A dimmed charge nearly stops.
local DIMMED_SPEED_FACTOR = 0.25
local DIMMED_TRANSPARENCY = 0.55

local BOB_HZ = 0.9
-- How unlike each other the pieces of one ring are, either way.
local LENGTH_JITTER = 0.25
local RADIUS_JITTER = 0.15

type Item = {
	piece: ShroudPart.Piece,
	index: number,
	grown: number,
	lengthFactor: number,
	radiusFactor: number,
}

type RingState = {
	ring: ShroudConfig.Ring,
	items: { Item },
}

export type Pieces = {
	rings: { RingState },
	countScale: number,
	transparency: number,
	-- Runs faster as the charge climbs, so a change of speed never jumps.
	turned: number,
	clock: number,
	dimmed: boolean,
}

export type Pose = {
	-- The floor under the body.
	foot: Vector3,
	intensity: number,
	straining: boolean,
	-- Multipliers for a tier crossing and for the end of the charge.
	lengthFactor: number,
	radiusFactor: number,
}

local ShroudPieces = {}

local random = Random.new()

function ShroudPieces.new(element: ShroudConfig.Element, countScale: number, transparency: number): Pieces
	local rings: { RingState } = {}
	for _, ring in element.rings do
		table.insert(rings, { ring = ring, items = {} })
	end
	return {
		rings = rings,
		countScale = countScale,
		transparency = transparency,
		turned = random:NextNumber(0, math.pi * 2),
		clock = 0,
		dimmed = false,
	}
end

local function addItem(self: Pieces, state: RingState)
	local piece = ShroudPart.new(state.ring.look)
	if not piece then
		return
	end
	if self.dimmed then
		ShroudPart.tint(piece, ShroudConfig.DIMMED_COLOR)
	end
	table.insert(state.items, {
		piece = piece,
		index = #state.items + 1,
		grown = 0,
		lengthFactor = 1 + random:NextNumber(-LENGTH_JITTER, LENGTH_JITTER),
		radiusFactor = 1 + random:NextNumber(-RADIUS_JITTER, RADIUS_JITTER),
	})
end

local function poseItem(self: Pieces, ring: ShroudConfig.Ring, item: Item, pose: Pose, batch: ShroudPart.Batch)
	local length = ramp(ring.length, pose.intensity) * item.lengthFactor * item.grown * pose.lengthFactor
	local height = ring.heightStuds
	local climb = ring.climbStuds
	if climb then
		local trip = (item.index * CLIMB_SHARE + self.turned * (ring.climbPerSec or 1)) % 1
		height += ramp(climb, pose.intensity) * trip
		-- Grows out of the floor and is gone by the top.
		length *= math.sqrt(math.sin(math.pi * trip))
	end
	local phase = item.index * GOLDEN_ANGLE
	height += ring.bobStuds * math.sin(math.pi * 2 * BOB_HZ * self.clock + phase)

	local angle = phase + self.turned * math.rad(ring.orbitDegPerSec)
	local radius = ramp(ring.radius, pose.intensity) * item.radiusFactor * pose.radiusFactor
	local tumble = self.turned * math.rad(ring.tumbleDegPerSec) + phase
	local cframe = CFrame.new(pose.foot)
		* CFrame.Angles(0, angle, 0)
		* CFrame.new(radius, height, 0)
		* CFrame.Angles(0, 0, -math.rad(ring.leanDeg))
	if ring.tumbleDegPerSec ~= 0 then
		cframe *= CFrame.Angles(tumble, tumble, 0)
	end
	local transparency = if self.dimmed then math.max(self.transparency, DIMMED_TRANSPARENCY) else self.transparency
	ShroudPart.pose(item.piece, batch, cframe, length, ring.standing, transparency, self.clock)
end

function ShroudPieces.step(self: Pieces, dt: number, pose: Pose, batch: ShroudPart.Batch)
	local speed = 1 + (FULL_SPEED_FACTOR - 1) * pose.intensity
	if self.dimmed then
		speed = DIMMED_SPEED_FACTOR
	elseif pose.straining then
		speed *= STRAIN_SPEED_FACTOR
	end
	self.clock += dt
	self.turned += dt * speed

	for _, state in self.rings do
		local wanted = math.round(ramp(state.ring.count, pose.intensity) * self.countScale)
		while #state.items < wanted do
			local before = #state.items
			addItem(self, state)
			if #state.items == before then
				break
			end
		end
		for index = #state.items, 1, -1 do
			local item = state.items[index]
			local toward = if item.index <= wanted then 1 else -1
			item.grown = math.clamp(item.grown + toward * dt / GROW_SEC, 0, 1)
			if toward < 0 and item.grown == 0 then
				ShroudPart.destroy(item.piece)
				table.remove(state.items, index)
			else
				poseItem(self, state.ring, item, pose, batch)
			end
		end
	end
end

-- Grey and nearly still, for a charge that would not go out on release.
function ShroudPieces.setDimmed(self: Pieces, dimmed: boolean)
	self.dimmed = dimmed
	for _, state in self.rings do
		for _, item in state.items do
			ShroudPart.tint(item.piece, if dimmed then ShroudConfig.DIMMED_COLOR else nil)
		end
	end
end

function ShroudPieces.destroy(self: Pieces)
	for _, state in self.rings do
		for _, item in state.items do
			ShroudPart.destroy(item.piece)
		end
		table.clear(state.items)
	end
end

return ShroudPieces
