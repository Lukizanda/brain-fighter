--!strict

----------------------------------------------------------------------
-- PootuniaBomb
----------------------------------------------------------------------
-- One bomb a Pootunia lobs, from the moment it leaves the plant until it
-- lands. See wiki/design/pvp-spells.md § Pootunia.
--
-- It lands on the floor under where its target stood when it was fired; it
-- neither leads nor follows. The blast is that circle and nothing else: no
-- shot flies through the world, so cover does not stop it and neither does a
-- low ceiling, and it damages neither cover nor plants.
--
-- It outlives its plant, and a caster who falls. It goes without a blast when
-- the caster leaves or the round is over.
--
-- Server only; Skills/Pootunia is the caller. Each client draws a bomb from
-- its marker part (the contract is in client/Vfx/PootuniaVfx).
----------------------------------------------------------------------

local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local C = require(ReplicatedStorage.Shared.Vfx.PootuniaConstants)
local Hittables = require(ReplicatedStorage.Shared.Skills.Hittables)
local Logger = require(ReplicatedStorage.Shared.Core.Logger)
local SkillConstants = require(ReplicatedStorage.Shared.Skills.SkillConstants)
local groundUnder = require(ReplicatedStorage.Shared.Skills.groundUnder)
local makeInert = require(ReplicatedStorage.Shared.Vfx.makeInert)

local log = Logger.new("PootuniaBomb")

local GROUND_PROBE_STUDS = 60
-- The blast reaches from this far under its floor to this far over it: a jump
-- is no way out, another storey is.
local BLAST_BELOW_STUDS = 6
local BLAST_ABOVE_STUDS = 14

type Hittable = Hittables.Hittable

export type Launch = {
	source: Instance?,
	arenaId: string?,
	ownerId: number,
	from: Vector3,
	-- Where the target stands now.
	target: Vector3,
	radius: number,
	-- The plant's SHOT_AT for this bomb, a frame ago at most.
	firedAt: number,
	flightSec: number,
	-- Every rig in the caster's arena, and whom of them the caster may hit.
	hittables: () -> { Hittable },
	mayHit: (h: Hittable) -> boolean,
	-- The bomb's damage, on one rig.
	applyBlast: (humanoid: Humanoid) -> (),
}

-- A bomb as someone standing where it lands sees it.
export type Threat = { bomb: BasePart, centre: Vector3, radius: number }

type Live = {
	source: Instance?,
	arenaId: string?,
	centre: Vector3,
	radius: number,
	finish: (why: string) -> (),
}

local PootuniaBomb = {}

local live: { [BasePart]: Live } = {}

local function reaches(centre: Vector3, radius: number, root: BasePart): boolean
	local offset = root.Position - centre
	return Vector3.new(offset.X, 0, offset.Z).Magnitude <= radius
		and offset.Y >= -BLAST_BELOW_STUDS
		and offset.Y <= BLAST_ABOVE_STUDS
end

-- A person is hit when their middle is in the circle. A boss is many times as
-- wide, so it is hit when the circle touches its body.
local function widthBeyondAPerson(h: Hittable): number
	return if CollectionService:HasTag(h.model, SkillConstants.BOSS_TAG) then h.model:GetExtentsSize().X / 2 else 0
end

-- The bomb coming down on `root`, unless `rig` fired it. For the duel bot,
-- which cannot see a circle.
function PootuniaBomb.threatTo(rig: Instance, root: BasePart): Threat?
	for marker, bomb in live do
		if bomb.source ~= rig and reaches(bomb.centre, bomb.radius, root) then
			return { bomb = marker, centre = bomb.centre, radius = bomb.radius }
		end
	end
	return nil
end

-- Removes every bomb in an arena whose round or arena is over.
function PootuniaBomb.endArena(arenaId: string)
	local ending: { Live } = {}
	for _, bomb in live do
		if bomb.arenaId == arenaId then
			table.insert(ending, bomb)
		end
	end
	for _, bomb in ending do
		bomb.finish("its round is over")
	end
end

function PootuniaBomb.launch(launch: Launch): BasePart
	local source = launch.source
	local centre = groundUnder(launch.target, launch.hittables(), GROUND_PROBE_STUDS)
	local landsAt = launch.firedAt + launch.flightSec

	local marker = Instance.new("Part")
	marker.Name = C.BOMB_MARKER_NAME
	marker.Size = Vector3.one
	marker.Transparency = 1
	marker.Position = centre
	makeInert(marker, true)
	marker:SetAttribute(C.BombAttribute.FROM, launch.from)
	marker:SetAttribute(C.BombAttribute.FIRED_AT, launch.firedAt)
	marker:SetAttribute(C.BombAttribute.LANDS_AT, landsAt)
	marker:SetAttribute(C.BombAttribute.RADIUS, launch.radius)
	marker:SetAttribute(C.BombAttribute.OWNER_ID, launch.ownerId)
	CollectionService:AddTag(marker, C.BOMB_TAG)

	local connection: RBXScriptConnection? = nil
	local ended = false
	local function finish(why: string)
		if ended then
			return
		end
		ended = true
		live[marker] = nil
		if connection then
			connection:Disconnect()
		end
		marker:Destroy()
		log:info("bomb ended: " .. why)
	end

	local function land()
		local struck: { [Humanoid]: true } = {}
		for _, h in launch.hittables() do
			-- A hit can end the round, and with it this bomb.
			if ended then
				return
			end
			if struck[h.hum] or h.isPlant or h.hum.Health <= 0
				or not launch.mayHit(h) or not reaches(centre, launch.radius + widthBeyondAPerson(h), h.hrp) then
				continue
			end
			struck[h.hum] = true
			launch.applyBlast(h.hum)
		end
		finish("landed")
	end

	connection = RunService.Heartbeat:Connect(function()
		if not marker.Parent then
			finish("removed")
		elseif source and (not source:IsDescendantOf(workspace) or Hittables.arenaOfSource(source) ~= launch.arenaId) then
			finish("its caster left")
		elseif workspace:GetServerTimeNow() >= landsAt then
			land()
		end
	end)
	live[marker] = { source = source, arenaId = launch.arenaId, centre = centre, radius = launch.radius, finish = finish }
	marker.Parent = workspace
	return marker
end

return PootuniaBomb
