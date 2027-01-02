--!strict

----------------------------------------------------------------------
-- LooseProps
----------------------------------------------------------------------
-- Level props (cones, dumbbells) that get kicked over and blown about.
--
-- Scenery only, and each client has its own. To the server a prop is an
-- anchored part nothing collides with, so a cone never stops a shot, the boss,
-- the bot or a player. The first push swaps it, on this client, for a copy that
-- follows an invisible body; lying still, the body is anchored again and costs
-- nothing. Two players can see the same cone lie in different places.
--
-- Why two: the floor a body lies on is the level's invisible box, and the boards
-- drawn over it are a little higher. The copy is drawn that much above the body.
--
-- This module owns the props and their copies. LoosePropController tells it
-- what pushes them.
----------------------------------------------------------------------

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")

local C = require(script.Parent.LoosePropConstants)

type Prop = {
	model: Model,
	home: Vector3,
	-- Half its width, for a kick.
	reach: number,
	heft: number,
	-- From the first push until it goes home: what is simulated (`body` is the
	-- heaviest part of `frame`), what is drawn, and how far above it.
	body: BasePart?,
	frame: Model?,
	copy: Model?,
	lift: number,
	-- The original's parts hidden under it, and how they looked.
	hidden: { [BasePart]: number },
	-- Simulating now.
	isLoose: boolean,
	stillFor: number,
	restedAt: number,
	kickedAt: number,
}

local UP = Vector3.yAxis
local FLAT = Vector3.new(1, 0, 1)

local props: { [Instance]: Prop } = {}
local random = Random.new()
local folder: Folder? = nil
local sinceTidy = 0

local LooseProps = {}

local function bodyFolder(): Folder
	local existing = folder
	if existing and existing.Parent then
		return existing
	end
	local made = Instance.new("Folder")
	made.Name = C.FOLDER_NAME
	made.Parent = workspace
	folder = made
	return made
end

local function partsOf(model: Model): { BasePart }
	local parts: { BasePart } = {}
	for _, descendant in model:GetDescendants() do
		if descendant:IsA("BasePart") then
			table.insert(parts, descendant)
		end
	end
	return parts
end

local function volume(part: BasePart): number
	return part.Size.X * part.Size.Y * part.Size.Z
end

local function positionOf(prop: Prop): Vector3
	local body = prop.body
	return if body then body.Position else prop.home
end

-- The local character walks through it: a Humanoid would step up onto a cone.
local function passThroughLocalCharacter(body: BasePart, frame: Model)
	local character = Players.LocalPlayer.Character
	if not character then
		return
	end
	for _, limb in character:GetChildren() do
		if limb:IsA("BasePart") and limb.CanCollide then
			for _, part in partsOf(frame) do
				local pass = Instance.new("NoCollisionConstraint")
				pass.Part0 = part
				pass.Part1 = limb
				pass.Parent = body
			end
		end
	end
end

local function clearPasses(body: BasePart)
	for _, child in body:GetChildren() do
		if child:IsA("NoCollisionConstraint") then
			child:Destroy()
		end
	end
end

-- How far the prop stands above the floor that will carry its body.
local function liftOf(prop: Prop): number
	local box, size = prop.model:GetBoundingBox()
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = { prop.model }
	params.RespectCanCollide = true
	local half = size.Y / 2
	local hit = workspace:Raycast(box.Position, -UP * (half + C.MAX_LIFT_STUDS), params)
	return if hit then math.max(hit.Distance - half, 0) else 0
end

-- Gives the prop its body and copy. nil while its parts are still streaming in.
local function embody(prop: Prop): BasePart?
	if prop.body then
		return prop.body
	end
	if #partsOf(prop.model) == 0 then
		return nil
	end
	prop.lift = liftOf(prop)
	local copy = prop.model:Clone()
	copy:RemoveTag(C.TAG)
	-- Both models turn about the same part. Without one a model's pivot does
	-- not follow its physics.
	copy.PrimaryPart = copy.PrimaryPart or partsOf(copy)[1]
	local frame = copy:Clone()
	frame.Name = C.FRAME_NAME
	local parts = partsOf(frame)
	local body = parts[1]
	for _, part in parts do
		if volume(part) > volume(body) then
			body = part
		end
	end
	for _, part in parts do
		part.Transparency = 1
		part.Massless = part ~= body
		part.CustomPhysicalProperties = C.PHYSICS
		if part ~= body then
			local weld = Instance.new("WeldConstraint")
			weld.Part0 = body
			weld.Part1 = part
			weld.Parent = body
		end
	end
	for _, part in partsOf(prop.model) do
		prop.hidden[part] = part.Transparency
		part.Transparency = 1
	end
	copy.Parent = bodyFolder()
	frame.Parent = bodyFolder()
	frame:PivotTo(frame:GetPivot() - UP * prop.lift)
	prop.body = body
	prop.frame = frame
	prop.copy = copy
	return body
end

local function setLoose(prop: Prop, body: BasePart, frame: Model, isLoose: boolean)
	prop.isLoose = isLoose
	prop.stillFor = 0
	if not isLoose then
		prop.restedAt = os.clock()
	end
	for _, part in partsOf(frame) do
		part.CanCollide = isLoose
		part.Anchored = not isLoose
	end
	clearPasses(body)
	if isLoose then
		passThroughLocalCharacter(body, frame)
	end
end

local function sendHome(prop: Prop)
	if prop.copy then
		prop.copy:Destroy()
	end
	if prop.frame then
		prop.frame:Destroy()
	end
	prop.copy = nil
	prop.frame = nil
	prop.body = nil
	prop.isLoose = false
	for part, transparency in prop.hidden do
		part.Transparency = transparency
	end
	table.clear(prop.hidden)
end

local function capped(vector: Vector3, most: number): Vector3
	return if vector.Magnitude > most then vector.Unit * most else vector
end

-- Adds `velocity` to the prop, over its heft, and topples it that way.
local function push(prop: Prop, velocity: Vector3)
	local body = embody(prop)
	local frame = prop.frame
	if not body or not frame then
		return
	end
	if not prop.isLoose then
		setLoose(prop, body, frame, true)
	end
	prop.stillFor = 0
	local given = velocity / prop.heft
	local topple = UP:Cross(given * FLAT) * C.TOPPLE_PER_SPEED
	local twist = UP * random:NextNumber(-C.TWIST_MAX, C.TWIST_MAX) / prop.heft
	body.AssemblyLinearVelocity = capped(body.AssemblyLinearVelocity + given, C.MAX_SPEED)
	body.AssemblyAngularVelocity = capped(body.AssemblyAngularVelocity + topple + twist, C.MAX_SPIN)
end

-- Level and one long; any way at all when there is nothing to go by.
local function heading(offset: Vector3): Vector3
	local level = offset * FLAT
	if level.Magnitude > 0.01 then
		return level.Unit
	end
	local angle = random:NextNumber(0, 2 * math.pi)
	return Vector3.new(math.cos(angle), 0, math.sin(angle))
end

----------------------------------------------------------------------
-- What moves them
----------------------------------------------------------------------

-- A burst at `center`: everything within `radius` flies away from it.
function LooseProps.blast(center: Vector3, radius: number, speed: number)
	for _, prop in props do
		local offset = positionOf(prop) - center
		local distance = offset.Magnitude
		if distance > radius then
			continue
		end
		local share = 1 - (1 - C.BLAST_EDGE_SHARE) * distance / radius
		push(prop, (heading(offset) + UP * C.BLAST_LIFT) * speed * share)
	end
end

-- A wind round `center`.
function LooseProps.gust(center: Vector3, radius: number)
	for _, prop in props do
		local offset = positionOf(prop) - center
		if offset.Magnitude <= radius then
			push(prop, UP:Cross(heading(offset)) * C.GUST_SPEED + UP * C.GUST_LIFT)
		end
	end
end

-- A body `radius` wide with its feet at `feet`, moving at `velocity`.
function LooseProps.walkInto(feet: Vector3, radius: number, velocity: Vector3)
	local going = velocity * FLAT
	if going.Magnitude < C.KICK_MIN_SPEED then
		return
	end
	local now = os.clock()
	for _, prop in props do
		local offset = positionOf(prop) - feet
		if offset.Y < -C.KICK_BELOW_STUDS or offset.Y > C.KICK_ABOVE_STUDS then
			continue
		end
		local gap = (offset * FLAT).Magnitude - radius - prop.reach
		if gap > C.KICK_REACH_STUDS or now - prop.kickedAt < C.KICK_COOLDOWN_SEC then
			continue
		end
		local away = heading(offset)
		if going:Dot(away) < C.KICK_MIN_SPEED then
			continue
		end
		prop.kickedAt = now
		local direction = away:Lerp(going.Unit, C.KICK_FOLLOW).Unit
		local speed = math.min(going.Magnitude * C.KICK_SPEED_SHARE, C.KICK_MAX_SPEED)
		push(prop, (direction + UP * C.KICK_LIFT) * speed)
	end
end

----------------------------------------------------------------------
-- Every frame
----------------------------------------------------------------------

local function settle(prop: Prop, body: BasePart, frame: Model, dt: number)
	local velocity, spin = body.AssemblyLinearVelocity, body.AssemblyAngularVelocity
	local slide = math.exp(-C.SLIDE_DRAG * dt)
	body.AssemblyLinearVelocity = Vector3.new(velocity.X * slide, velocity.Y, velocity.Z * slide)
	body.AssemblyAngularVelocity = spin * math.exp(-C.SPIN_DRAG * dt)

	local isStill = velocity.Magnitude < C.SETTLE_SPEED and spin.Magnitude < C.SETTLE_SPIN
	prop.stillFor = if isStill then prop.stillFor + dt else 0
	if prop.stillFor >= C.SETTLE_SEC then
		setLoose(prop, body, frame, false)
	end
end

local function canGoHome(prop: Prop, body: BasePart, viewer: Vector3?): boolean
	if prop.isLoose or os.clock() - prop.restedAt < C.RESTORE_AFTER_SEC then
		return false
	end
	return viewer == nil
		or (viewer - body.Position).Magnitude > C.RESTORE_CLEAR_STUDS
			and (viewer - prop.home).Magnitude > C.RESTORE_CLEAR_STUDS
end

function LooseProps.step(dt: number)
	sinceTidy += dt
	local isTidying = sinceTidy >= C.TIDY_EVERY_SEC
	if isTidying then
		sinceTidy = 0
	end
	local character = Players.LocalPlayer.Character
	local viewer = if character then character:GetPivot().Position else nil
	for _, prop in props do
		local body, frame, copy = prop.body, prop.frame, prop.copy
		if not body or not frame or not copy then
			continue
		end
		-- The engine removes what falls out of the world.
		local isLost = not body:IsDescendantOf(workspace) or body.Position.Y < prop.home.Y - C.FALL_STUDS
		if isLost or (isTidying and canGoHome(prop, body, viewer)) then
			sendHome(prop)
		elseif prop.isLoose then
			settle(prop, body, frame, dt)
			copy:PivotTo(frame:GetPivot() + UP * prop.lift)
		end
	end
end

----------------------------------------------------------------------
-- Which props there are
----------------------------------------------------------------------

function LooseProps.add(model: Instance)
	-- A tag scan also finds the copies kept in storage.
	if props[model] or not model:IsA("Model") or not model:IsDescendantOf(workspace) then
		return
	end
	local heft = model:GetAttribute(C.HEFT_ATTRIBUTE)
	local box, size = model:GetBoundingBox()
	props[model] = {
		model = model,
		home = box.Position,
		reach = math.min(size.X, size.Z) / 2,
		heft = if type(heft) == "number" and heft > 0 then heft else 1,
		hidden = {},
		lift = 0,
		isLoose = false,
		stillFor = 0,
		restedAt = 0,
		kickedAt = 0,
	}
end

function LooseProps.remove(model: Instance)
	local prop = props[model]
	if prop then
		props[model] = nil
		sendHome(prop)
	end
end

function LooseProps.clear()
	for model in table.clone(props) do
		LooseProps.remove(model)
	end
end

-- The copy drawn in place of `model`, nil while it is in its place.
function LooseProps.copyOf(model: Model): Model?
	local prop = props[model]
	return if prop then prop.copy else nil
end

function LooseProps.isLoose(model: Model): boolean
	local prop = props[model]
	return prop ~= nil and prop.isLoose
end

function LooseProps.start()
	for _, model in CollectionService:GetTagged(C.TAG) do
		LooseProps.add(model)
	end
end

return LooseProps
