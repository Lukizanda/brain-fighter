--!strict

----------------------------------------------------------------------
-- ChargingWallVfx
----------------------------------------------------------------------
-- Draws a Charging Wall from the moment its direction locks: the lane on the
-- floor, the shake, and the slab travelling. BarrierCrumbleController owns a
-- barrier's appearance and is the only caller.
--
-- The server moves the real slab, which a client would see step. So the real
-- one is hidden here (LocalTransparencyModifier, which never replicates) and
-- a local copy runs on the shared clock from the attributes ChargingWall
-- published. The copy collides with nothing and decides nothing.
----------------------------------------------------------------------

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local C = require(ReplicatedStorage.Shared.Skills.ChargingWallConstants)
local SkillVisuals = require(ReplicatedStorage.Shared.Skills.SkillVisuals)
local makeInert = require(ReplicatedStorage.Shared.Vfx.makeInert)

local HIDDEN = 1

type Drawn = {
	slab: BasePart,
	copy: Part,
	lane: Part,
	standing: CFrame,
	turned: CFrame,
	direction: Vector3,
	right: Vector3,
	speed: number,
	reach: number,
	launchAt: number,
	shakeSec: number,
	sinceTrail: number,
}

local ChargingWallVfx = {}

local drawn: { [BasePart]: Drawn } = {}
local watching: { [BasePart]: RBXScriptConnection } = {}

local function localPart(name: string, size: Vector3, cframe: CFrame): Part
	local part = Instance.new("Part")
	part.Name = name
	part.Size = size
	part.CFrame = cframe
	makeInert(part, true)
	return part
end

local function start(slab: BasePart)
	local launchAt = slab:GetAttribute(C.Attribute.LAUNCH_AT)
	if drawn[slab] or typeof(launchAt) ~= "number" then
		return
	end
	local direction = slab:GetAttribute(C.Attribute.DIRECTION) :: Vector3
	local reach = slab:GetAttribute(C.Attribute.REACH) :: number
	local standing = slab.CFrame
	local facing = if direction:Dot(standing.LookVector) < 0 then -direction else direction

	local copy = localPart("ChargingWallCopy", slab.Size, standing)
	copy.Color = slab.Color
	copy.Material = slab.Material
	-- It stands in for the slab, which casts one.
	copy.CastShadow = true
	copy.Parent = workspace
	-- The cracks go with the slab that is seen.
	for _, child in slab:GetChildren() do
		if child:IsA("SurfaceGui") then
			child.Parent = copy
		end
	end
	slab.LocalTransparencyModifier = HIDDEN

	local floorY = standing.Position.Y - slab.Size.Y / 2 + C.LANE_LIFT_STUDS
	local laneStart = Vector3.new(standing.Position.X, floorY, standing.Position.Z)
	local lane = localPart(
		"ChargingWallLane",
		Vector3.new(slab.Size.X, C.LANE_THICKNESS_STUDS, reach),
		CFrame.lookAlong(laneStart + direction * reach / 2, direction)
	)
	lane.Color = C.LANE_COLOR
	lane.Material = Enum.Material.Neon
	lane.Transparency = C.LANE_TRANSPARENCY
	lane.Parent = workspace

	drawn[slab] = {
		slab = slab,
		copy = copy,
		lane = lane,
		standing = standing,
		turned = CFrame.lookAlong(standing.Position, facing),
		direction = direction,
		right = direction:Cross(Vector3.yAxis),
		speed = slab:GetAttribute(C.Attribute.SPEED) :: number,
		reach = reach,
		launchAt = launchAt,
		shakeSec = slab:GetAttribute(C.Attribute.SHAKE_SEC) :: number,
		sinceTrail = 0,
	}
end

-- Follow `slab`; nothing is drawn until its direction locks, and for a plain
-- Stone Wall it never does.
function ChargingWallVfx.watch(slab: BasePart)
	if watching[slab] then
		return
	end
	watching[slab] = slab:GetAttributeChangedSignal(C.Attribute.LAUNCH_AT):Connect(function()
		start(slab)
	end)
	start(slab)
end

function ChargingWallVfx.step(dt: number)
	local now = workspace:GetServerTimeNow()
	for _, wall in drawn do
		local sinceLaunch = now - wall.launchAt
		if sinceLaunch < 0 then
			-- Shaking harder as the moment comes.
			local progress = math.clamp(1 + sinceLaunch / wall.shakeSec, 0, 1)
			local shake = math.sin(now * C.SHAKE_RAD_PER_SEC) * C.SHAKE_STUDS * progress
			wall.copy.CFrame = wall.standing:Lerp(wall.turned, progress) + wall.right * shake
			continue
		end
		wall.copy.CFrame = wall.turned + wall.direction * math.min(wall.speed * sinceLaunch, wall.reach)
		wall.sinceTrail += dt
		if wall.sinceTrail >= C.TRAIL_INTERVAL_SEC then
			wall.sinceTrail = 0
			local foot = wall.copy.Position - Vector3.yAxis * wall.copy.Size.Y / 2
			SkillVisuals.spawnEffectAtPoint(foot, C.Vfx.TRAIL)
		end
	end
end

-- The slab is gone. Clears the drawing and returns where it was last seen,
-- or nil when it had never started to move.
function ChargingWallVfx.release(slab: BasePart): CFrame?
	local connection = watching[slab]
	if connection then
		connection:Disconnect()
		watching[slab] = nil
	end
	local wall = drawn[slab]
	if not wall then
		return nil
	end
	drawn[slab] = nil
	local last = wall.copy.CFrame
	wall.copy:Destroy()
	wall.lane:Destroy()
	return last
end

return ChargingWallVfx
