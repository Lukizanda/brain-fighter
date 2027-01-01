--!strict

----------------------------------------------------------------------
-- Shove
----------------------------------------------------------------------
-- Pushing a body along the floor (Shield's shockwave in a duel).
--
-- The server decides who is pushed, which way and how far (`push`). Whoever
-- simulates the body then moves it (`apply`): a player's own client, told over
-- the ShoveCharacter remote, or the server for a rig it owns (the duel bot).
-- The remote only goes server to client, so no client can push anyone.
--
-- The drive is a LinearVelocity with unlimited force, as a dash is: a Humanoid
-- brakes away a velocity that is merely written. `apply` measures the path from
-- where the body is now, so it stops short of walls and ledges.
----------------------------------------------------------------------

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local BotDuelTags = require(ReplicatedStorage.Shared.BotDuel.BotDuelTags)
local Logger = require(ReplicatedStorage.Shared.Core.Logger)
local Arena = require(ReplicatedStorage.Shared.GameMode.Arena)
local BroadcastAudience = require(ReplicatedStorage.Shared.GameMode.BroadcastAudience)
local Modes = require(ReplicatedStorage.Shared.GameMode.Modes)
local LetterBlocks = require(ReplicatedStorage.Shared.LetterBlocks)
local CharacterRefs = require(ReplicatedStorage.Shared.Skills.CharacterRefs)
local Hittables = require(ReplicatedStorage.Shared.Skills.Hittables)
local LineOfSight = require(ReplicatedStorage.Shared.Skills.LineOfSight)
local C = require(ReplicatedStorage.Shared.Skills.ShoveConstants)
local SkillConstants = require(ReplicatedStorage.Shared.Skills.SkillConstants)
local TargetRules = require(ReplicatedStorage.Shared.Skills.TargetRules)

local log = Logger.new("Shove")

local Shove = {}

-- Ends the push a root is under.
local live: { [BasePart]: () -> () } = {}

local function flat(v: Vector3): Vector3
	return Vector3.new(v.X, 0, v.Z)
end

-- Everything a push may pass through: bodies and letter blocks.
local function pathParams(character: Model): RaycastParams
	local ignore: { Instance } = { character }
	for _, player in Players:GetPlayers() do
		if player.Character then
			table.insert(ignore, player.Character)
		end
	end
	for _, tag in SkillConstants.DAMAGEABLE_TAGS do
		for _, rig in CollectionService:GetTagged(tag) do
			table.insert(ignore, rig)
		end
	end
	for _, rig in CollectionService:GetTagged(BotDuelTags.RIG_TAG) do
		table.insert(ignore, rig)
	end
	for _, block in CollectionService:GetTagged(LetterBlocks.TAG) do
		table.insert(ignore, block)
	end
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = ignore
	params.IgnoreWater = true
	params.RespectCanCollide = true
	return params
end

-- How much of `studs` along `direction` (flat, unit) the body can travel:
-- short of anything solid, and never past the last spot with a floor.
function Shove.clearDistance(character: Model, direction: Vector3, studs: number): number
	local root = CharacterRefs.rootOf(character)
	local humanoid = character:FindFirstChildOfClass("Humanoid")
	if not root or not humanoid then
		return 0
	end
	local params = pathParams(character)
	local side = direction:Cross(Vector3.yAxis)
	local clear = studs
	for _, across in { -C.BODY_HALF_WIDTH_STUDS, 0, C.BODY_HALF_WIDTH_STUDS } do
		for _, down in { 0, C.LOW_RAY_DROP_STUDS } do
			local from = root.Position + side * across - Vector3.yAxis * down
			local hit = workspace:Raycast(from, direction * (studs + C.WALL_GAP_STUDS), params)
			if hit then
				clear = math.min(clear, math.max(0, (hit.Position - from).Magnitude - C.WALL_GAP_STUDS))
			end
		end
	end

	local probe = -Vector3.yAxis * (humanoid.HipHeight + root.Size.Y / 2 + C.FLOOR_DROP_STUDS)
	local floored = 0
	while floored < clear do
		local nextSpot = math.min(floored + C.FLOOR_STEP_STUDS, clear)
		if not workspace:Raycast(root.Position + direction * nextSpot, probe, params) then
			return floored
		end
		floored = nextSpot
	end
	return clear
end

-- Move a body this VM simulates. A held (anchored) or dead one stays put.
function Shove.apply(character: Model, direction: Vector3, studs: number)
	local root = CharacterRefs.rootOf(character)
	local humanoid = character:FindFirstChildOfClass("Humanoid")
	local heading = flat(direction)
	if not root or not humanoid or humanoid.Health <= 0 or root.Anchored or not (heading.Magnitude > 0) then
		return
	end
	heading = heading.Unit

	local previous = live[root]
	if previous then
		previous()
	end
	local distance = Shove.clearDistance(character, heading, math.min(studs, C.MAX_STUDS))
	if not (distance > 0) then
		return
	end

	local function dropDash(child: Instance)
		if child.Name == C.DASH_DRIVE_NAME and child:IsA("LinearVelocity") then
			child.Enabled = false
		end
	end
	for _, child in root:GetChildren() do
		dropDash(child)
	end
	local dashWatch = root.ChildAdded:Connect(dropDash)

	local attachment = Instance.new("Attachment")
	attachment.Name = C.DRIVE_NAME
	attachment.Parent = root
	local drive = Instance.new("LinearVelocity")
	drive.Name = C.DRIVE_NAME
	drive.Attachment0 = attachment
	drive.RelativeTo = Enum.ActuatorRelativeTo.World
	-- Plane: X and Z only, so gravity and the floor still hold the body.
	drive.VelocityConstraintMode = Enum.VelocityConstraintMode.Plane
	drive.PrimaryTangentAxis = Vector3.xAxis
	drive.SecondaryTangentAxis = Vector3.zAxis
	drive.PlaneVelocity = Vector2.new(heading.X, heading.Z) * C.SPEED_STUDS_PER_SEC
	drive.MaxForce = math.huge
	drive.Parent = root

	local start = root.Position
	local timeLeft = distance / C.SPEED_STUDS_PER_SEC * C.TIME_SLACK
	local connection: RBXScriptConnection? = nil
	local function finish()
		if live[root] ~= finish then
			return
		end
		live[root] = nil
		if connection then
			connection:Disconnect()
		end
		dashWatch:Disconnect()
		drive:Destroy()
		attachment:Destroy()
		-- No slide past the measured spot.
		if root.Parent and not root.Anchored then
			root.AssemblyLinearVelocity = Vector3.new(0, root.AssemblyLinearVelocity.Y, 0)
		end
	end
	live[root] = finish
	connection = RunService.Heartbeat:Connect(function(dt: number)
		timeLeft -= dt
		local travelled = (root.Position - start):Dot(heading)
		local left = distance - travelled
		if timeLeft <= 0 or left <= C.ARRIVED_STUDS or humanoid.Health <= 0 or not root.Parent then
			finish()
			return
		end
		-- The last step is only as long as what is left, however slow the frames.
		local speed = math.min(C.SPEED_STUDS_PER_SEC, left / dt)
		drive.PlaneVelocity = Vector2.new(heading.X, heading.Z) * speed
	end)
end

local function remote(): RemoteEvent
	return (ReplicatedStorage.Shared.Skills :: any).Remotes[C.REMOTE_NAME]
end

-- Server: hand a decided push to whoever simulates the body.
function Shove.deliver(character: Model, direction: Vector3, studs: number)
	local player = Players:GetPlayerFromCharacter(character)
	if player then
		remote():FireClient(player, direction, studs)
	else
		Shove.apply(character, direction, studs)
	end
end

-- Server: push every opponent of `source` within `reachStuds` that it can see,
-- straight away from it. `isOpponentRig` says which rigs are fighters at all.
-- Returns how many were pushed.
function Shove.push(
	source: Model,
	reachStuds: number,
	pushStuds: number,
	isOpponentRig: (Humanoid) -> boolean
): number
	local root = CharacterRefs.rootOf(source)
	if not root then
		return 0
	end
	local arenaId = Hittables.arenaOfSource(source) or Arena.DEFAULT_ID
	local sourceIsPlayer = Players:GetPlayerFromCharacter(source) ~= nil
	local allowsPvP = Modes.allowsPvP(arenaId)
	local pushed = 0
	for _, h in Hittables.collect(BroadcastAudience.forArena(arenaId), arenaId) do
		if h.model == source or h.hum.Health <= 0 or not isOpponentRig(h.hum) then
			continue
		end
		local bothPlayers = sourceIsPlayer and h.player ~= nil
		if not TargetRules.mayTarget(arenaId, Hittables.arenaOfSource(h.model), bothPlayers, allowsPvP) then
			continue
		end
		local offset = h.hrp.Position - root.Position
		if offset.Magnitude > reachStuds or not LineOfSight.canSee(source, h.model) then
			continue
		end
		local away = flat(offset)
		if not (away.Magnitude > 0) then
			away = flat(root.CFrame.LookVector)
		end
		Shove.deliver(h.model, away.Unit, pushStuds)
		pushed += 1
		log:info(("pushed %s from %.1f studs"):format(h.model.Name, offset.Magnitude))
	end
	return pushed
end

return Shove
