--!strict

----------------------------------------------------------------------
-- PootuniaBomb
----------------------------------------------------------------------
-- One bomb a Pootunia lobs, from the moment it leaves the plant until the
-- stink cloud it leaves is gone. See wiki/design/pvp-spells.md § Pootunia.
--
-- It lands on the floor under where its target stood when it was fired; it
-- neither leads nor follows. The blast is that circle and nothing else: no
-- shot flies through the world, so cover does not stop it and neither does a
-- low ceiling, and it damages neither cover nor plants.
--
-- The cloud fills the same circle and hurts on a beat of its own for each rig:
-- the first a beat after the blast for whoever that hit, and at once for whoever
-- walks in. Walking out and back in does not start a new one.
--
-- It outlives its plant, and a caster who falls. It goes, blast or cloud, when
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
-- Beats added up on a clock this large do not land on the cloud's end exactly.
local BEAT_SLACK_SEC = 0.001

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
	cloudSec: number,
	cloudTickSec: number,
	-- Every rig in the caster's arena, and whom of them the caster may hit.
	hittables: () -> { Hittable },
	mayHit: (h: Hittable) -> boolean,
	-- The blast's damage, on one rig, and one beat of the cloud's.
	applyBlast: (humanoid: Humanoid) -> (),
	applyCloud: (humanoid: Humanoid) -> (),
}

-- A bomb as someone standing where it lands sees it. `landed`: it is a cloud
-- now.
export type Threat = { bomb: BasePart, centre: Vector3, radius: number, landed: boolean }

type Live = {
	source: Instance?,
	arenaId: string?,
	centre: Vector3,
	radius: number,
	landed: boolean,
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

-- The bomb coming down on `root`, or the cloud it stands in, unless `rig` fired it. For the duel bot,
-- which cannot see a circle.
function PootuniaBomb.threatTo(rig: Instance, root: BasePart): Threat?
	for marker, bomb in live do
		if bomb.source ~= rig and reaches(bomb.centre, bomb.radius, root) then
			return { bomb = marker, centre = bomb.centre, radius = bomb.radius, landed = bomb.landed }
		end
	end
	return nil
end

-- Every circle that would hurt `rig`: the clouds on the ground and where the
-- bombs in the air will land.
function PootuniaBomb.circlesFor(rig: Instance): { Threat }
	local circles: { Threat } = {}
	for marker, bomb in live do
		if bomb.source ~= rig then
			table.insert(circles, { bomb = marker, centre = bomb.centre, radius = bomb.radius, landed = bomb.landed })
		end
	end
	return circles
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
	local cloudEndsAt = landsAt + launch.cloudSec

	local marker = Instance.new("Part")
	marker.Name = C.BOMB_MARKER_NAME
	marker.Size = Vector3.one
	marker.Transparency = 1
	marker.Position = centre
	makeInert(marker, true)
	marker:SetAttribute(C.BombAttribute.FROM, launch.from)
	marker:SetAttribute(C.BombAttribute.FIRED_AT, launch.firedAt)
	marker:SetAttribute(C.BombAttribute.LANDS_AT, landsAt)
	marker:SetAttribute(C.BombAttribute.CLOUD_ENDS_AT, cloudEndsAt)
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

	local this: Live = {
		source = source,
		arenaId = launch.arenaId,
		centre = centre,
		radius = launch.radius,
		landed = false,
		finish = finish,
	}
	-- When the cloud next hurts each rig it has met.
	local nextBeatAt: { [Humanoid]: number } = {}

	-- The blast, once, and then the cloud: everyone inside whose beat is due.
	local function hurt(now: number)
		local apply: (humanoid: Humanoid) -> () = if this.landed then launch.applyCloud else launch.applyBlast
		-- A slow frame does not move the beats.
		local at = if this.landed then now else landsAt
		this.landed = true
		for _, h in launch.hittables() do
			-- A hit can end the round, and with it this bomb.
			if ended then
				return
			end
			local dueAt = nextBeatAt[h.hum] or at
			if at < dueAt - BEAT_SLACK_SEC or h.isPlant or h.hum.Health <= 0
				or not launch.mayHit(h) or not reaches(centre, launch.radius + widthBeyondAPerson(h), h.hrp) then
				continue
			end
			nextBeatAt[h.hum] = (if at - dueAt < launch.cloudTickSec then dueAt else at) + launch.cloudTickSec
			apply(h.hum)
		end
	end

	connection = RunService.Heartbeat:Connect(function()
		if not marker.Parent then
			finish("removed")
		elseif source and (not source:IsDescendantOf(workspace) or Hittables.arenaOfSource(source) ~= launch.arenaId) then
			finish("its caster left")
		else
			local now = workspace:GetServerTimeNow()
			if now >= landsAt then
				-- The last beat falls on the cloud's end.
				hurt(math.min(now, cloudEndsAt))
			end
			if now >= cloudEndsAt then
				finish("over")
			end
		end
	end)
	live[marker] = this
	marker.Parent = workspace
	return marker
end

return PootuniaBomb
