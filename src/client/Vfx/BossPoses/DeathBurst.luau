--!strict

----------------------------------------------------------------------
-- DeathBurst
----------------------------------------------------------------------
-- Everything that flies out of the boss as it dies: letters, light through
-- the cracks, lumps of brain, its cap, sounds. Ceremony says when and where.
-- All of it is client-only and outlives the boss, so the corpse may go at any
-- time after the burst.
--
-- One Heartbeat moves every flying piece, and only while there are any. The
-- letters are labels hung from one still part, so thirty of them cost no
-- moving parts. Reduced effects halves the counts and drops the shafts, the
-- flash and the lights.
----------------------------------------------------------------------

local Debris = game:GetService("Debris")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")

local BrainBody = require(ReplicatedStorage.Shared.Boss.BrainBody)
local Colors = require(ReplicatedStorage.Shared.Core.Colors)
local Settings = require(ReplicatedStorage.Shared.Settings)
local VfxConfig = require(ReplicatedStorage.Shared.Vfx.VfxConfig)
local makeInert = require(ReplicatedStorage.Shared.Vfx.makeInert)
local playVfxAt = require(script.Parent.Parent.playVfxAt)
local C = require(script.Parent.DeathBurstConstants)
local CeremonyConstants = require(script.Parent.CeremonyConstants)

local TAU = 2 * math.pi

-- Moves one piece to `age`; false once it is done.
type Flier = { age: number, step: (age: number, dt: number) -> boolean, clear: () -> () }

export type Rays = {
	-- `heaves`: how many heaves have begun.
	update: (position: CFrame, heaves: number, dt: number) -> (),
	destroy: () -> (),
}

local DeathBurst = {}

local random = Random.new()
local fliers: { Flier } = {}
local heartbeat: RBXScriptConnection? = nil

-- ---------------------------------------------------------------
-- Shared helpers
-- ---------------------------------------------------------------

local function fxFolder(): Folder
	local folder = workspace:FindFirstChild(CeremonyConstants.FX_FOLDER_NAME)
	if folder and folder:IsA("Folder") then
		return folder
	end
	local made = Instance.new("Folder")
	made.Name = CeremonyConstants.FX_FOLDER_NAME
	made.Parent = workspace
	return made
end

local function newPart(size: Vector3, at: CFrame): Part
	local part = makeInert(Instance.new("Part"), true)
	part.TopSurface = Enum.SurfaceType.Smooth
	part.BottomSurface = Enum.SurfaceType.Smooth
	part.Size = size
	part.CFrame = at
	return part
end

local function newAnchor(at: CFrame, size: Vector3?): Part
	local part = newPart(size or Vector3.one, at)
	part.Transparency = 1
	part.Parent = fxFolder()
	return part
end

-- A count, less with Reduced effects.
local function thinned(count: number): number
	return if Settings.isReducedVfx() then math.ceil(count * VfxConfig.PERF.reducedVfxEmitScale) else count
end

local function stepFliers(dt: number)
	for index = #fliers, 1, -1 do
		local flier = fliers[index]
		flier.age += dt
		local ok, going = pcall(flier.step, flier.age, dt)
		if not ok or not going then
			flier.clear()
			table.remove(fliers, index)
		end
	end
	if #fliers == 0 and heartbeat then
		heartbeat:Disconnect()
		heartbeat = nil
	end
end

local function launch(flier: Flier)
	table.insert(fliers, flier)
	flier.step(0, 0)
	if not heartbeat then
		heartbeat = RunService.Heartbeat:Connect(stepFliers)
	end
end

-- 1, then down to 0 over the last `shrinkSec` of `life`.
local function shrinkAt(age: number, life: number, shrinkSec: number): number
	return math.clamp((life - age) / shrinkSec, 0, 1)
end

-- The floor under `position`, past the boss and the players.
function DeathBurst.floorUnder(position: Vector3, boss: Model): number
	local ignore: { Instance } = { boss }
	for _, player in Players:GetPlayers() do
		if player.Character then
			table.insert(ignore, player.Character)
		end
	end
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = ignore
	params.RespectCanCollide = true
	local hit = workspace:Raycast(position, -Vector3.yAxis * C.FLOOR_PROBE_STUDS, params)
	return if hit then hit.Position.Y else position.Y - C.FLOOR_FALLBACK_STUDS
end

function DeathBurst.playSound(effectId: string, position: Vector3)
	playVfxAt(effectId, CFrame.new(position))
end

-- ---------------------------------------------------------------
-- Letters
-- ---------------------------------------------------------------

local function newLetter(anchor: BasePart, color: Color3): (BillboardGui, TextLabel)
	local gui = Instance.new("BillboardGui")
	gui.Name = "FreedLetter"
	gui.Adornee = anchor
	gui.LightInfluence = 0
	gui.MaxDistance = C.LETTER_MAX_DISTANCE
	local label = Instance.new("TextLabel")
	label.BackgroundTransparency = 1
	label.AnchorPoint = Vector2.new(0.5, 0.5)
	label.Position = UDim2.fromScale(0.5, 0.5)
	label.Size = UDim2.fromScale(1, 1)
	label.Font = C.LETTER_FONT
	label.TextScaled = true
	label.TextColor3 = color
	local at = random:NextInteger(1, #C.LETTERS)
	label.Text = string.sub(C.LETTERS, at, at)
	label.AutoLocalize = false
	local stroke = Instance.new("UIStroke")
	stroke.Color = C.LETTER_STROKE_COLOR
	stroke.Thickness = C.LETTER_STROKE_THICKNESS
	stroke.Parent = label
	label.Parent = gui
	gui.Parent = anchor
	return gui, label
end

-- `count` letters thrown out of `position` at up to `speed`.
function DeathBurst.spillLetters(position: Vector3, count: number, speed: number, floorY: number)
	local total = thinned(count)
	local anchor = newAnchor(CFrame.new(position))
	local lowest = floorY - position.Y
	local left = total
	for i = 1, total do
		local color = Colors.tint(Colors.TILE_COLORS[(i - 1) % #Colors.TILE_COLORS + 1])
		local gui, label = newLetter(anchor, color)
		local size = random:NextNumber(C.LETTER_SIZE_MIN, C.LETTER_SIZE_MAX)
		local life = random:NextNumber(C.LETTER_LIFE_MIN, C.LETTER_LIFE_MAX)
		-- Evenly round, so no side is bare.
		local angle = (i + random:NextNumber(-0.4, 0.4)) / total * TAU
		local direction = Vector3.new(math.cos(angle), random:NextNumber(0.15, 1) * C.LETTER_UP, math.sin(angle)).Unit
		local velocity = direction * speed * random:NextNumber(C.LETTER_SPEED_SPREAD, 1)
		local phase = random:NextNumber(0, TAU)
		local spinSide = if i % 2 == 0 then 1 else -1

		launch({
			age = 0,
			step = function(age: number): boolean
				-- Thrown, slowed by the air (the closed form of v' = -kv), then
				-- drifting down.
				local thrown = velocity * (1 - math.exp(-C.LETTER_DRAG * age)) / C.LETTER_DRAG
				local drift = 1 - math.exp(-C.LETTER_DRAG * age)
				local swing = age * C.LETTER_SWAY_HZ * TAU + phase
				local offset = thrown
					+ Vector3.new(math.sin(swing) * C.LETTER_SWAY_STUDS * drift, -C.LETTER_FALL_SPEED * drift * age, 0)
				gui.StudsOffsetWorldSpace = Vector3.new(offset.X, math.max(offset.Y, lowest + size / 2), offset.Z)
				local grown = math.min(age / C.LETTER_POP_SEC, 1)
				local shown = size * grown * shrinkAt(age, life, C.LETTER_SHRINK_SEC)
				gui.Size = UDim2.fromScale(shown, shown)
				-- Spins as it is thrown, then rocks.
				local spin = (1 - math.min(age / C.LETTER_SPIN_SEC, 1)) ^ 2 * C.LETTER_SPIN_DEG * spinSide
				label.Rotation = spin + math.cos(swing) * C.LETTER_TILT_DEG * drift
				return age < life
			end,
			clear = function()
				gui:Destroy()
				left -= 1
				if left == 0 then
					anchor:Destroy()
				end
			end,
		})
	end
end

-- ---------------------------------------------------------------
-- Light through the cracks
-- ---------------------------------------------------------------

function DeathBurst.newRays(): Rays?
	if Settings.isReducedVfx() then
		return nil
	end
	local anchor = newAnchor(CFrame.identity)
	local centre = Instance.new("Attachment")
	centre.Parent = anchor
	local shafts = {}
	for _, spec in C.RAYS do
		local tip = Instance.new("Attachment")
		tip.Parent = anchor
		local beam = Instance.new("Beam")
		beam.Attachment0 = centre
		beam.Attachment1 = tip
		beam.FaceCamera = true
		beam.LightEmission = C.RAY_LIGHT_EMISSION
		beam.LightInfluence = 0
		beam.Segments = 1
		beam.Color = ColorSequence.new(C.RAY_COLOR)
		beam.Transparency = NumberSequence.new(C.RAY_TRANSPARENCY, 1)
		beam.Width0 = C.RAY_WIDTH_START
		beam.Width1 = C.RAY_WIDTH_END
		beam.Enabled = false
		beam.Parent = anchor
		table.insert(shafts, { beam = beam, tip = tip, heave = spec.heave, toward = spec.toward.Unit, grown = 0 })
	end
	local turn = 0
	return {
		update = function(position: CFrame, heaves: number, dt: number)
			turn += C.RAY_TURN_RADIANS_PER_SEC * dt
			anchor.CFrame = position * CFrame.Angles(0, turn, 0)
			for _, shaft in shafts do
				if heaves >= shaft.heave then
					shaft.grown = math.min(shaft.grown + dt / C.RAY_GROW_SEC, 1)
					shaft.tip.Position = shaft.toward * C.RAY_LENGTH * shaft.grown
					shaft.beam.Enabled = true
				end
			end
		end,
		destroy = function()
			anchor:Destroy()
		end,
	}
end

-- ---------------------------------------------------------------
-- Falling things
-- ---------------------------------------------------------------

type Body = { position: Vector3, velocity: Vector3, resting: boolean }

-- Falls and bounces; `height` is how far above the floor its middle stops.
local function fall(body: Body, floorY: number, height: number, dt: number)
	if body.resting then
		return
	end
	body.velocity -= Vector3.yAxis * C.GRAVITY * dt
	body.position += body.velocity * dt
	local lowest = floorY + height
	if body.position.Y < lowest and body.velocity.Y < 0 then
		body.position = Vector3.new(body.position.X, lowest, body.position.Z)
		local up = -body.velocity.Y * C.BOUNCE
		if up < C.BOUNCE_MIN_SPEED then
			body.resting = true
			body.velocity = Vector3.zero
		else
			body.velocity = Vector3.new(body.velocity.X * C.BOUNCE_GRIP, up, body.velocity.Z * C.BOUNCE_GRIP)
		end
	end
end

local function throwLumps(position: Vector3, floorY: number, color: Color3)
	local folder = fxFolder()
	for i = 1, thinned(C.LUMP_COUNT) do
		local size = random:NextNumber(C.LUMP_SIZE_MIN, C.LUMP_SIZE_MAX)
		local lumpColor = if i % 2 == 0 then color else color:Lerp(Color3.new(1, 1, 1), C.LUMP_LIGHTEN)
		local part, mesh = BrainBody.newEllipsoid("Lump", Vector3.new(size, size * C.LUMP_FLATNESS, size * C.LUMP_LENGTH), lumpColor, folder)
		part.Anchored = true
		local angle = i / C.LUMP_COUNT * TAU + random:NextNumber(-0.3, 0.3)
		local speed = C.LUMP_SPEED * random:NextNumber(0.4, 1)
		local body: Body = {
			position = position,
			velocity = Vector3.new(math.cos(angle) * speed, C.LUMP_LIFT * random:NextNumber(0.3, 1.4), math.sin(angle) * speed),
			resting = false,
		}
		local axis = random:NextUnitVector()
		local turn = random:NextNumber(C.LUMP_TURN_MIN, C.LUMP_TURN_MAX)
		local angleNow = 0
		launch({
			age = 0,
			step = function(age: number, dt: number): boolean
				fall(body, floorY, size * C.LUMP_FLATNESS / 2, dt)
				if not body.resting then
					angleNow += turn * dt
				end
				part.CFrame = CFrame.new(body.position) * CFrame.fromAxisAngle(axis, angleNow)
				mesh.Scale = Vector3.one * shrinkAt(age, C.LUMP_LIFE_SEC, C.LUMP_SHRINK_SEC)
				return age < C.LUMP_LIFE_SEC
			end,
			clear = function()
				part:Destroy()
			end,
		})
	end
end

-- Copies of the cap's pieces and where each sits in the cap, whose frame is
-- its board's.
local function copyCap(body: { BasePart }): (Model?, CFrame?, { { part: BasePart, offset: CFrame } })
	local sources: { [string]: BasePart } = {}
	for _, part in body do
		sources[part.Name] = part
	end
	local board = sources[C.CAP_BOARD]
	if not board then
		return nil, nil, {}
	end
	local cap = Instance.new("Model")
	cap.Name = "FallenCap"
	local pieces = {}
	for _, name in C.CAP_PIECES do
		local source = sources[name]
		if source then
			local copy = source:Clone()
			copy:ClearAllChildren()
			makeInert(copy, true)
			copy.Parent = cap
			table.insert(pieces, { part = copy, offset = board.CFrame:ToObjectSpace(source.CFrame) })
		end
	end
	return cap, board.CFrame, pieces
end

local function throwCap(body: { BasePart }, floorY: number)
	local cap, from, pieces = copyCap(body)
	if not cap or not from then
		return
	end
	local flight: Body = { position = from.Position, velocity = C.CAP_DRIFT + Vector3.yAxis * C.CAP_UP_SPEED, resting = false }
	-- It turns over as it flies and lies level, right side up, when it lands.
	local height = math.max(from.Position.Y - floorY - C.CAP_REST_HEIGHT, 0)
	local airSec = (C.CAP_UP_SPEED + math.sqrt(C.CAP_UP_SPEED ^ 2 + 2 * C.GRAVITY * height)) / C.GRAVITY
	local level = CFrame.lookAlong(Vector3.zero, Vector3.new(from.LookVector.X, 0, from.LookVector.Z))
	local sizes = {}
	for i, piece in pieces do
		sizes[i] = piece.part.Size
	end
	cap.Parent = fxFolder()
	local landed = false
	launch({
		age = 0,
		step = function(age: number, dt: number): boolean
			fall(flight, floorY, C.CAP_REST_HEIGHT, dt)
			local k = math.min(age / airSec, 1)
			if k >= 1 and not landed then
				landed = true
				DeathBurst.playSound("boss_death_cap", flight.position)
			end
			-- After landing it rocks on its rim with each bounce.
			local rock = if k >= 1 and not flight.resting then math.sin((age - airSec) * C.CAP_ROCK_RATE) * C.CAP_ROCK_RADIANS else 0
			local at = CFrame.new(flight.position)
				* level
				* CFrame.fromAxisAngle(C.CAP_SPIN_AXIS.Unit, k * C.CAP_SPIN_TURNS * TAU)
				* CFrame.Angles(rock, 0, rock / 2)
			local shown = shrinkAt(age, C.CAP_LIFE_SEC, C.CAP_SHRINK_SEC)
			for i, piece in pieces do
				piece.part.CFrame = at * CFrame.new(piece.offset.Position * shown) * piece.offset.Rotation
				if shown < 1 then
					piece.part.Size = sizes[i] * math.max(shown, 0.01)
				end
			end
			return age < C.CAP_LIFE_SEC
		end,
		clear = function()
			cap:Destroy()
		end,
	})
end

-- ---------------------------------------------------------------
-- The blast
-- ---------------------------------------------------------------

local function newEmitter(parent: BasePart, lifetime: number, speed: number, drag: number): ParticleEmitter
	local emitter = Instance.new("ParticleEmitter")
	emitter.Enabled = false
	emitter.Lifetime = NumberRange.new(lifetime * 0.5, lifetime)
	emitter.Speed = NumberRange.new(speed * 0.35, speed)
	emitter.Drag = drag
	emitter.Parent = parent
	return emitter
end

local function throwSparks(position: Vector3)
	local anchor = newAnchor(CFrame.new(position))
	local sparks = newEmitter(anchor, C.SPARK_LIFETIME, C.SPARK_SPEED, C.SPARK_DRAG)
	sparks.Color = ColorSequence.new(C.FLASH_COLOR)
	sparks.LightEmission = 1
	sparks.SpreadAngle = Vector2.new(180, 180)
	sparks.Size = NumberSequence.new(C.SPARK_SIZE, 0)
	sparks:Emit(thinned(C.SPARK_COUNT))
	if not Settings.isReducedVfx() and VfxConfig.PERF.allowLights then
		local light = Instance.new("PointLight")
		light.Color = C.FLASH_COLOR
		light.Range = C.LIGHT_RANGE
		light.Brightness = C.LIGHT_BRIGHTNESS
		light.Parent = anchor
		TweenService:Create(light, TweenInfo.new(C.LIGHT_SEC, Enum.EasingStyle.Quad), { Brightness = 0 }):Play()
	end
	Debris:AddItem(anchor, C.FX_LIFETIME_SEC)
end

local function throwDust(ground: Vector3)
	local anchor = newAnchor(CFrame.new(ground), C.DUST_AREA)
	local dust = newEmitter(anchor, C.DUST_LIFETIME, C.DUST_SPEED, C.DUST_DRAG)
	dust.Texture = C.DUST_TEXTURE
	dust.Color = ColorSequence.new(C.DUST_COLOR)
	dust.Shape = Enum.ParticleEmitterShape.Cylinder
	dust.ShapeStyle = Enum.ParticleEmitterShapeStyle.Surface
	dust.Rotation = NumberRange.new(0, 360)
	dust.Size = NumberSequence.new(C.DUST_SIZE_START, C.DUST_SIZE_END)
	dust.Transparency = NumberSequence.new(C.DUST_TRANSPARENCY, 1)
	dust:Emit(thinned(C.DUST_COUNT))
	Debris:AddItem(anchor, C.FX_LIFETIME_SEC)
end

local function flash(position: Vector3)
	local ball = newPart(Vector3.one * C.FLASH_DIAMETER_START, CFrame.new(position))
	ball.Shape = Enum.PartType.Ball
	ball.Material = Enum.Material.Neon
	ball.Color = C.FLASH_COLOR
	ball.Transparency = 0.1
	ball.Parent = fxFolder()
	TweenService:Create(ball, TweenInfo.new(C.FLASH_SEC, Enum.EasingStyle.Quint, Enum.EasingDirection.Out),
		{ Size = Vector3.one * C.FLASH_DIAMETER_END }):Play()
	TweenService:Create(ball, TweenInfo.new(C.FLASH_SEC, Enum.EasingStyle.Quad, Enum.EasingDirection.In),
		{ Transparency = 1 }):Play()
	Debris:AddItem(ball, C.FLASH_SEC)
end

-- A ring that runs out along the floor.
local function groundRing(ground: Vector3)
	local sheet = newPart(Vector3.new(C.RING_DIAMETER_START, 0.1, C.RING_DIAMETER_START),
		CFrame.new(ground + Vector3.yAxis * C.RING_CLEARANCE_STUDS))
	sheet.Transparency = 1
	local gui = Instance.new("SurfaceGui")
	gui.Face = Enum.NormalId.Top
	gui.SizingMode = Enum.SurfaceGuiSizingMode.FixedSize
	gui.CanvasSize = Vector2.one * C.RING_CANVAS_PX
	gui.LightInfluence = 0
	gui.Adornee = sheet
	gui.Parent = sheet
	local outline = Instance.new("Frame")
	outline.BackgroundTransparency = 1
	outline.Position = UDim2.fromOffset(C.RING_STROKE_PX, C.RING_STROKE_PX)
	outline.Size = UDim2.new(1, -C.RING_STROKE_PX * 2, 1, -C.RING_STROKE_PX * 2)
	outline.Parent = gui
	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0.5, 0)
	corner.Parent = outline
	local stroke = Instance.new("UIStroke")
	stroke.Color = C.RING_COLOR
	stroke.Thickness = C.RING_STROKE_PX
	stroke.Parent = outline
	sheet.Parent = fxFolder()
	TweenService:Create(sheet, TweenInfo.new(C.RING_SEC, Enum.EasingStyle.Quart, Enum.EasingDirection.Out),
		{ Size = Vector3.new(C.RING_DIAMETER_END, 0.1, C.RING_DIAMETER_END) }):Play()
	TweenService:Create(stroke, TweenInfo.new(C.RING_SEC, Enum.EasingStyle.Quad, Enum.EasingDirection.In),
		{ Transparency = 1 }):Play()
	Debris:AddItem(sheet, C.RING_SEC)
end

-- Everything at once. `body`: the parts that draw the boss, for its cap.
function DeathBurst.burst(position: Vector3, floorY: number, color: Color3, body: { BasePart })
	local ground = Vector3.new(position.X, floorY, position.Z)
	if not Settings.isReducedVfx() then
		flash(position)
	end
	groundRing(ground)
	throwSparks(position)
	throwDust(ground)
	throwLumps(position, floorY, color)
	DeathBurst.spillLetters(position, C.BURST_LETTER_COUNT, C.BURST_LETTER_SPEED, floorY)
	throwCap(body, floorY)
end

return DeathBurst
