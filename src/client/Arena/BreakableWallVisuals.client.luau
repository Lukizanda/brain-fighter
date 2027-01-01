--!strict

----------------------------------------------------------------------
-- BreakableWallVisuals
----------------------------------------------------------------------
-- Draws every part tagged "BreakableWall": the damage, the break,
-- and the regen telegraph. The server owns the wall's health and
-- collision and publishes `WallState` on the part
-- (server/Arena/BreakableWallService); this controller owns everything a
-- player sees and hears of it and is the only writer of the part's
-- Color and Transparency on this client. Server code never sets either.
--
-- Level art: a wall may carry art as BaseParts parented directly under it,
-- named `Deco_<n>` (takes the damage tint and every fade with the wall) or
-- `Seam_<n>` (a glow strip: fades with the wall, never tinted). They are
-- pieces of the wall's look, so this controller is the only writer of their
-- Color and Transparency too. With streaming a child can arrive after its
-- wall; it is drawn in the wall's current state when it does.
--
-- Cover has to say that it is being used up. Three layers, from WallHealth:
--   every hit    the whole wall flashes and shakes, chunks fly off the
--                viewer's side
--   damaged      it turns steadily redder, then smokes and sparks
--   failing      critical, or one strong shot from breaking: it throbs red,
--                and shudders while the viewer is beside it
-- The shake moves the art children, which do not collide, and a copy of the
-- wall's own body if that shows; the wall stays where the server has it.
--
-- The break is a burst plus hide, and the regen a faint pulsing ghost before
-- the wall re-seals.
-- The sounds and bursts are VfxConfig.EFFECTS entries, so a real art pass
-- is a config change.
--
-- Late joiners and re-streamed walls: a wall seen for the first time is
-- drawn in whatever state it is already in, silently. Only a transition
-- observed live plays a sound or burst.
--
-- Fossil letters: a wall carrying a server-published `FossilLetter` also
-- draws that letter on its broad faces while cracked or critical (see
-- "Fossil glyph" below); this controller owns that glyph too.
--
-- Reduced effects (Settings) is honoured the way spawnEffect honours it:
-- bursts and sounds are spawnEffect's to scale; this controller drops the
-- shake, the throb, the ghost pulse and the re-seal fade, which are motion for its own sake.
----------------------------------------------------------------------

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")

local BreakableWallConstants = require(ReplicatedStorage.Shared.Arena.BreakableWallConstants)
local Colors = require(ReplicatedStorage.Shared.Core.Colors)
local FossilConstants = require(ReplicatedStorage.Shared.BlockSpawner.FossilConstants)
local HudTheme = require(ReplicatedStorage.Shared.Hud.HudTheme)
local Logger = require(ReplicatedStorage.Shared.Core.Logger)
local Settings = require(ReplicatedStorage.Shared.Settings)
local SkillVisuals = require(ReplicatedStorage.Shared.Skills.SkillVisuals)
local VfxConfig = require(ReplicatedStorage.Shared.Vfx.VfxConfig)
local Wildcard = require(ReplicatedStorage.Shared.Wildcard)

local log = Logger.new("BreakableWallVisuals")

local C = BreakableWallConstants
local State = C.State
local Fossil = FossilConstants
local Glyph = FossilConstants.Glyph

-- One visible piece of a wall: the tagged part itself, or an art child.
type Piece = {
	part: BasePart,
	baseColor: Color3,
	baseTransparency: number,
	tinted: boolean, -- false for seams: they keep their colour
	tween: Tween?,
	restCFrame: CFrame?, -- where it belongs, while it is shaking
}

type Watched = {
	part: BasePart,
	-- pieces[1] is the tagged part; the rest are its art children.
	pieces: { Piece },
	-- What the wall currently shows, kept so a late art child can match it.
	tintFraction: number,
	transparency: number,
	lastState: string,
	stateConn: RBXScriptConnection,
	childConns: { RBXScriptConnection },
	-- Fossil letter changes (a new round re-rolls it) redraw a showing glyph.
	fossilConns: { RBXScriptConnection },
	-- One SurfaceGui per broad face while the glyph shows.
	glyphGuis: { SurfaceGui },
	telegraphThread: thread?,
	health: number,
	failing: boolean,
	hitAt: number, -- os.clock of the flash and shake now playing
	flash: number, -- 0..1, how much of the hit flash is showing
	flashing: boolean, -- the current shake came with a flash
	shake: number, -- strength of the current shake; 1 is a hit on a fresh wall
	throb: number, -- 0..1, how far up a failing wall's throb is
	bodyCopy: BasePart?, -- stands in for the wall's own body while it shakes
	smoulder: { ParticleEmitter },
	effectAt: number, -- os.clock of the last chunks and sound
}

local watched: { [BasePart]: Watched } = {}

-- Walls shaking, flashing or throbbing; empty almost always.
local reacting: { [Watched]: true } = {}

local function stateOf(part: BasePart): string
	local value = part:GetAttribute(C.Published.State)
	return if type(value) == "string" then value else State.Intact
end

-- A piece never shows more solid than it was authored: a half-clear seam
-- stays half-clear on an intact wall and goes with the wall when it fades.
local function pieceTransparency(piece: Piece, wallTransparency: number): number
	return math.max(piece.baseTransparency, wallTransparency)
end

local function cancelTweens(w: Watched)
	for _, piece in w.pieces do
		if piece.tween then
			piece.tween:Cancel()
			piece.tween = nil
		end
	end
end

-- A tinted piece's colour: the damage tint, with the hit flash over it.
local function paint(w: Watched, piece: Piece)
	if piece.tinted then
		piece.part.Color = piece.baseColor
			:Lerp(C.DAMAGE_TINT_COLOR, w.tintFraction + (C.Failing.THROB_MAX - w.tintFraction) * w.throb)
			:Lerp(C.Hit.FLASH_COLOR, w.flash * C.Hit.FLASH_FRACTION)
	end
end

local function paintAll(w: Watched)
	for _, piece in w.pieces do
		paint(w, piece)
	end
end

-- Push every tinted piece `fraction` of the way to the damage colour.
local function setTint(w: Watched, fraction: number)
	w.tintFraction = fraction
	paintAll(w)
end

local function setTransparency(w: Watched, transparency: number)
	w.transparency = transparency
	for _, piece in w.pieces do
		piece.part.Transparency = pieceTransparency(piece, transparency)
	end
end

local function stopMotion(w: Watched)
	cancelTweens(w)
	if w.telegraphThread then
		pcall(task.cancel, w.telegraphThread)
		w.telegraphThread = nil
	end
end

local function fadeTo(w: Watched, transparency: number, seconds: number, info: TweenInfo?)
	cancelTweens(w)
	if seconds <= 0 and not info then
		setTransparency(w, transparency)
		return
	end
	w.transparency = transparency
	local tweenInfo = info or TweenInfo.new(seconds, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
	for _, piece in w.pieces do
		local tween = TweenService:Create(
			piece.part,
			tweenInfo,
			{ Transparency = pieceTransparency(piece, transparency) }
		)
		piece.tween = tween
		tween:Play()
	end
end

-- The ghost of a wall that is about to re-seal. A pulse unless the viewer
-- asked for reduced effects, in which case a steady ghost.
local function showGhost(w: Watched)
	if w.lastState ~= State.Broken or not w.part.Parent then
		return
	end
	w.telegraphThread = nil
	if Settings.isReducedVfx() then
		fadeTo(w, C.GHOST_TRANSPARENCY, 0)
		return
	end
	setTransparency(w, C.GHOST_TRANSPARENCY + C.GHOST_PULSE_DEPTH)
	fadeTo(w, C.GHOST_TRANSPARENCY - C.GHOST_PULSE_DEPTH, 0, TweenInfo.new(
		C.GHOST_PULSE_SEC,
		Enum.EasingStyle.Sine,
		Enum.EasingDirection.InOut,
		-1,
		true
	))
end

local function scheduleTelegraph(w: Watched)
	local regenSec = w.part:GetAttribute(C.Authored.RegenSec)
	if type(regenSec) ~= "number" or regenSec <= 0 then
		return
	end
	-- Counted from now, when this client saw the break. The server may re-seal a
	-- touch earlier or (while a character overlaps) later than this
	-- estimate; the ghost simply shows until the state changes.
	local wait = math.max(0, regenSec - C.REGEN_TELEGRAPH_LEAD_SEC)
	w.telegraphThread = task.delay(wait, showGhost, w)
end

----------------------------------------------------------------------
-- Fossil glyph
----------------------------------------------------------------------
-- A wall with a `FossilLetter` (published by the server's FossilWatcher)
-- shows that letter on its two broad faces while it is cracked or critical:
-- the crack opens onto the letter. Intact walls show nothing, and a broken
-- one has already freed its letter as a block. The server draws none of it.

local function clearGlyph(w: Watched)
	for _, gui in w.glyphGuis do
		gui:Destroy()
	end
	table.clear(w.glyphGuis)
end

-- The two faces of the wall's thinnest horizontal axis: a wall 20 wide and
-- 2 thick shows on front and back, not on its 2-stud ends. (A rock that is
-- roughly square gets two of its four sides; either reads.)
local function broadFaces(part: BasePart): (Enum.NormalId, Enum.NormalId, number, number)
	local size = part.Size
	if size.X < size.Z then
		return Enum.NormalId.Right, Enum.NormalId.Left, size.Z, size.Y
	end
	return Enum.NormalId.Front, Enum.NormalId.Back, size.X, size.Y
end

local function showGlyph(w: Watched)
	clearGlyph(w)
	local letter = w.part:GetAttribute(Fossil.LETTER_ATTRIBUTE)
	local color = w.part:GetAttribute(Fossil.COLOR_ATTRIBUTE)
	if type(letter) ~= "string" or type(color) ~= "string" then
		return
	end

	local tint = Colors.tint(color):Lerp(Color3.new(1, 1, 1), Glyph.LIGHTEN)
	local faceA, faceB, faceWidth, faceHeight = broadFaces(w.part)
	for _, face in { faceA, faceB } do
		local gui = Instance.new("SurfaceGui")
		gui.Name = Glyph.GUI_NAME
		gui.Face = face
		gui.Adornee = w.part
		gui.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
		gui.PixelsPerStud = Glyph.PIXELS_PER_STUD
		gui.LightInfluence = 0
		gui.ResetOnSpawn = false

		local label = Instance.new("TextLabel")
		label.BackgroundTransparency = 1
		label.AnchorPoint = Vector2.new(0.5, 0.5)
		label.Position = UDim2.fromScale(0.5, 0.5)
		-- A square, as tall as the face allows, so the letter is not stretched.
		local side = math.min(faceWidth, faceHeight) * Glyph.SIZE_FRACTION * Glyph.PIXELS_PER_STUD
		label.Size = UDim2.fromOffset(side, side)
		label.TextScaled = true
		label.Font = HudTheme.FONT.DISPLAY
		label.Text = Wildcard.toDisplay(letter)
		label.AutoLocalize = false
		label.TextColor3 = tint
		label.TextTransparency = Glyph.TEXT_TRANSPARENCY
		label.Parent = gui

		local stroke = Instance.new("UIStroke")
		stroke.Thickness = Glyph.STROKE_THICKNESS
		stroke.Color = Glyph.STROKE_COLOR
		stroke.Parent = label

		gui.Parent = w.part
		table.insert(w.glyphGuis, gui)
	end
end

local function updateGlyph(w: Watched, state: string)
	if state == State.Cracked or state == State.Critical then
		showGlyph(w)
	else
		clearGlyph(w)
	end
end

----------------------------------------------------------------------
-- Hits
----------------------------------------------------------------------

local function putBack(piece: Piece)
	if piece.restCFrame then
		piece.part.CFrame = piece.restCFrame
		piece.restCFrame = nil
	end
end

local function endShake(w: Watched)
	w.shake = 0
	for _, piece in w.pieces do
		putBack(piece)
	end
	if w.bodyCopy then
		w.bodyCopy:Destroy()
		w.bodyCopy = nil
		w.part.Transparency = pieceTransparency(w.pieces[1], w.transparency)
	end
end

local function settle(w: Watched)
	reacting[w] = nil
	w.flash = 0
	w.throb = 0
	endShake(w)
	paintAll(w)
end

-- A wall whose own body shows needs the copy; the duel's are clear boxes.
local function bodyCopyOf(w: Watched): BasePart?
	if w.bodyCopy then
		return w.bodyCopy
	end
	if w.pieces[1].baseTransparency >= C.BODY_HIDDEN_TRANSPARENCY then
		return nil
	end
	-- Without children. Its tags and attributes would make it a wall too.
	local copy = Instance.fromExisting(w.part) :: BasePart
	for _, tag in copy:GetTags() do
		copy:RemoveTag(tag)
	end
	for name in copy:GetAttributes() do
		copy:SetAttribute(name, nil)
	end
	copy.Name = C.BODY_COPY_NAME
	copy.CanCollide = false
	copy.CanQuery = false
	copy.CanTouch = false
	copy.Parent = w.part
	w.bodyCopy = copy
	return copy
end

local function react(w: Watched, strength: number, flashing: boolean)
	w.hitAt = os.clock()
	w.flashing = flashing
	w.flash = if flashing then 1 else 0
	w.shake = if Settings.isReducedVfx() then 0 else strength
	reacting[w] = true
end

-- The whole wall as one loose object: it slides a little and rocks on its
-- base. `left` runs 1 to 0 over the shake.
local function shakeBy(w: Watched, now: number, left: number)
	local wall = w.part
	local strength = w.shake * left * left
	local phase = now * C.Hit.SHAKE_HZ * math.pi * 2
	-- Two rates that do not line up, so it jolts about rather than swinging.
	local swayX, swayZ = math.sin(phase), math.sin(phase * 1.37 + 1)
	local lean = C.Hit.ROCK_STUDS * strength / wall.Size.Y
	local base = wall.CFrame * CFrame.new(0, -wall.Size.Y / 2, 0)
	local moved = base
		* CFrame.new(swayX * C.Hit.SLIDE_STUDS * strength, 0, swayZ * C.Hit.SLIDE_STUDS * strength)
		* CFrame.Angles(swayZ * lean, 0, -swayX * lean)
		* base:Inverse()
	-- pieces[1] is the wall itself, which collides, so its copy moves instead.
	for index = 2, #w.pieces do
		local piece = w.pieces[index]
		local rest = piece.restCFrame or piece.part.CFrame
		piece.restCFrame = rest
		piece.part.CFrame = moved * rest
	end
	local copy = bodyCopyOf(w)
	if copy then
		copy.CFrame = moved * wall.CFrame
		copy.Color = wall.Color
		copy.Transparency = pieceTransparency(w.pieces[1], w.transparency)
		wall.Transparency = C.BODY_HIDDEN_TRANSPARENCY
	end
end

local function stepReactions()
	local now = os.clock()
	for w in reacting do
		local age = now - w.hitAt
		w.flash = if w.flashing then math.max(0, 1 - age / C.Hit.FLASH_SEC) else 0
		local throbs = w.failing and not Settings.isReducedVfx()
		w.throb = if throbs then (1 - math.cos(now / C.Failing.THROB_SEC * math.pi * 2)) / 2 else 0
		paintAll(w)
		if age < C.Hit.SHAKE_SEC then
			if w.shake > 0 then
				shakeBy(w, now, 1 - age / C.Hit.SHAKE_SEC)
			end
		elseif throbs then
			if w.shake > 0 then
				endShake(w)
			end
		else
			settle(w)
		end
	end
end

local function viewerPosition(): Vector3
	local character = Players.LocalPlayer.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	if root and root:IsA("BasePart") then
		return root.Position
	end
	return (workspace.CurrentCamera :: Camera).CFrame.Position
end

-- The point of the wall nearest the viewer, and how far away it is.
local function nearestToViewer(part: BasePart): (Vector3, number)
	local viewer = viewerPosition()
	local half = part.Size / 2
	local point = part.CFrame * part.CFrame:PointToObjectSpace(viewer):Max(-half):Min(half)
	return point, (viewer - point).Magnitude
end

-- On the viewer's side: a player behind cover cannot see the side being hit.
local function playOnViewerSide(w: Watched, effectId: string)
	local point, distance = nearestToViewer(w.part)
	if distance > 0 then
		point += (viewerPosition() - point).Unit * math.min(C.Hit.EFFECT_PROUD_STUDS, distance)
	end
	w.effectAt = os.clock()
	SkillVisuals.spawnEffectAtPoint(point, effectId)
end

local function positiveAttribute(part: BasePart, name: string): number?
	local value = part:GetAttribute(name)
	return if type(value) == "number" and value > 0 then value else nil
end

-- Smoke and sparks off a worn wall, more as it nears its end and in full once
-- it is failing (duel cover fails at half health).
local function setSmoulder(w: Watched, damage: number)
	if damage <= 0 then
		for _, emitter in w.smoulder do
			emitter:Destroy()
		end
		table.clear(w.smoulder)
		return
	end
	if #w.smoulder == 0 then
		local templates = ReplicatedStorage:FindFirstChild("VfxTemplates")
		for _, spec in C.Smoulder do
			local template = templates and templates:FindFirstChild(spec.template)
			if not template or not template:IsA("ParticleEmitter") then
				log:warn(string.format("no emitter template %q", spec.template))
				continue
			end
			local emitter = template:Clone()
			emitter.Name = spec.name
			emitter.Color = spec.color
			emitter.Size = spec.size
			emitter:SetAttribute("From", spec.from)
			emitter:SetAttribute("MaxRate", spec.maxRate)
			-- From anywhere in the wall, rising.
			emitter.Shape = Enum.ParticleEmitterShape.Box
			emitter.ShapeStyle = Enum.ParticleEmitterShapeStyle.Volume
			emitter.EmissionDirection = Enum.NormalId.Top
			emitter.Parent = w.part
			table.insert(w.smoulder, emitter)
		end
	end
	local scale = if Settings.isReducedVfx() then VfxConfig.PERF.reducedVfxEmitScale else 1
	for _, emitter in w.smoulder do
		local from = emitter:GetAttribute("From") :: number
		local share = if w.failing then 1 else (damage - from) / (1 - from)
		emitter.Enabled = share >= 0
		emitter.Rate = (emitter:GetAttribute("MaxRate") :: number) * math.clamp(share, 0.25, 1) * scale
	end
end

-- Brings the colour, smoke and failing warning in line with the wall's
-- health. `live` is false for a wall first seen already damaged: no shake,
-- flash or sound.
local function updateDamage(w: Watched, live: boolean)
	local part = w.part
	local maxHealth = positiveAttribute(part, C.Authored.MaxHealth) or C.DEFAULT_MAX_HEALTH
	local published = part:GetAttribute(C.Published.Health)
	local health = if type(published) == "number" then published else maxHealth
	local state = stateOf(part)
	local hit = health < w.health
	local wasFailing = w.failing
	w.health = health

	if state == State.Broken or health >= maxHealth then
		w.failing = false
		setSmoulder(w, 0)
		setTint(w, 0)
		return
	end
	local lastShot = if part:GetAttribute(C.Authored.SpellDamage) == true then C.STRONGEST_SPELL_WALL_DAMAGE else 0
	w.failing = state == State.Critical or health <= lastShot
	local damage = 1 - health / maxHealth
	setSmoulder(w, damage)
	setTint(w, C.DAMAGE_TINT_MAX * damage ^ C.DAMAGE_TINT_CURVE)
	if w.failing then
		reacting[w] = true -- for the throb
	end

	if not (live and hit) then
		return
	end
	react(w, 1 + C.Hit.WORN_SHAKE_BONUS * damage, true)
	if w.failing and not wasFailing then
		playOnViewerSide(w, C.Vfx.Failing)
	elseif os.clock() - w.effectAt >= C.Hit.EFFECT_GAP_SEC then
		playOnViewerSide(w, C.Vfx.Hit)
	end
end

-- Only beside the viewer: a broken-up arena must not creak from all sides.
local function creakFailingWalls()
	for _, w in watched do
		if w.failing and os.clock() - w.effectAt >= C.Failing.BEAT_SEC / 2 then
			local _, distance = nearestToViewer(w.part)
			if distance <= C.Failing.RANGE_STUDS then
				react(w, C.Failing.SHAKE_FRACTION, false)
				playOnViewerSide(w, C.Vfx.Creak)
			end
		end
	end
end

local function draw(w: Watched, state: string, live: boolean)
	local previous = w.lastState
	w.lastState = state
	stopMotion(w)
	updateGlyph(w, state)
	local part = w.part

	updateDamage(w, live)

	if state == State.Broken then
		settle(w)
		setTransparency(w, C.BROKEN_TRANSPARENCY)
		if live then
			SkillVisuals.spawnEffectAtPoint(part.Position, C.Vfx.Break)
		end
		scheduleTelegraph(w)
		return
	end

	local transparency = 0

	if previous == State.Broken then
		-- Re-sealed. Dust where it closes, and a fade-in from the ghost
		-- rather than a pop.
		if live then
			SkillVisuals.spawnEffectAtPoint(part.Position, C.Vfx.Reseal)
		end
		if live and not Settings.isReducedVfx() then
			fadeTo(w, transparency, C.RESEAL_FADE_SEC)
		else
			setTransparency(w, transparency)
		end
		return
	end

	setTransparency(w, transparency)
	if live and state ~= State.Intact then
		SkillVisuals.spawnEffectAtPoint(part.Position, C.Vfx.Crack)
	end
end

----------------------------------------------------------------------
-- Art children
----------------------------------------------------------------------

local function isDeco(child: Instance): boolean
	return string.find(child.Name, C.Art.DECO_PATTERN) ~= nil
end

local function isArtChild(child: Instance): boolean
	return child:IsA("BasePart") and (isDeco(child) or string.find(child.Name, C.Art.SEAM_PATTERN) ~= nil)
end

local function newPiece(part: BasePart, tinted: boolean): Piece
	return {
		part = part,
		baseColor = part.Color,
		baseTransparency = part.Transparency,
		tinted = tinted,
	}
end

-- An art child seen for the first time takes the wall's current look at
-- once. If the wall is mid-fade or pulsing, the child joins the motion at
-- the next state change: a streamed-in rock does not start a tween of its own.
local function addArtChild(w: Watched, child: Instance)
	if not isArtChild(child) then
		return
	end
	local part = child :: BasePart
	for _, piece in w.pieces do
		if piece.part == part then
			return
		end
	end
	local piece = newPiece(part, isDeco(part))
	table.insert(w.pieces, piece)
	paint(w, piece)
	part.Transparency = pieceTransparency(piece, w.transparency)
end

-- pieces[1] is the wall itself and is never dropped here.
local function removeArtChild(w: Watched, child: Instance)
	for index = #w.pieces, 2, -1 do
		local piece = w.pieces[index]
		if piece.part == child then
			if piece.tween then
				piece.tween:Cancel()
			end
			putBack(piece)
			table.remove(w.pieces, index)
		end
	end
end

local function watch(instance: Instance)
	if not instance:IsA("BasePart") or watched[instance] then
		return
	end
	local part: BasePart = instance
	local w: Watched = {
		part = part,
		pieces = { newPiece(part, true) },
		tintFraction = 0,
		transparency = 0,
		lastState = State.Intact,
		stateConn = part:GetAttributeChangedSignal(C.Published.State):Connect(function()
			local current = watched[part]
			if not current then
				return
			end
			local state = stateOf(part)
			if state ~= current.lastState then
				draw(current, state, true)
			end
		end),
		childConns = {},
		fossilConns = {},
		glyphGuis = {},
		health = math.huge,
		failing = false,
		hitAt = 0,
		flash = 0,
		flashing = false,
		shake = 0,
		throb = 0,
		smoulder = {},
		effectAt = 0,
	}
	for _, child in part:GetChildren() do
		addArtChild(w, child)
	end
	table.insert(w.childConns, part.ChildAdded:Connect(function(child: Instance)
		local current = watched[part]
		if current then
			addArtChild(current, child)
		end
	end))
	table.insert(w.childConns, part.ChildRemoved:Connect(function(child: Instance)
		local current = watched[part]
		if current then
			removeArtChild(current, child)
		end
	end))
	table.insert(w.childConns, part:GetAttributeChangedSignal(C.Published.Health):Connect(function()
		local current = watched[part]
		if current then
			updateDamage(current, true)
		end
	end))
	-- A re-rolled (or late-replicated) letter redraws the glyph if the wall
	-- is in a state that shows it.
	for _, attribute in { Fossil.LETTER_ATTRIBUTE, Fossil.COLOR_ATTRIBUTE } do
		table.insert(w.fossilConns, part:GetAttributeChangedSignal(attribute):Connect(function()
			local current = watched[part]
			if current then
				updateGlyph(current, current.lastState)
			end
		end))
	end
	watched[part] = w

	local state = stateOf(part)
	if state ~= State.Intact then
		draw(w, state, false)
	else
		-- Worn, but not enough to have left the intact stage.
		updateDamage(w, false)
	end
end

local function unwatch(instance: Instance)
	local w = watched[instance :: BasePart]
	if not w then
		return
	end
	watched[instance :: BasePart] = nil
	w.stateConn:Disconnect()
	for _, connection in w.childConns do
		connection:Disconnect()
	end
	for _, connection in w.fossilConns do
		connection:Disconnect()
	end
	clearGlyph(w)
	stopMotion(w)
	settle(w)
	setSmoulder(w, 0)
	-- Put the authored look back: the part may be re-tagged or re-streamed.
	for _, piece in w.pieces do
		if piece.part.Parent then
			piece.part.Color = piece.baseColor
			piece.part.Transparency = piece.baseTransparency
		end
	end
end

CollectionService:GetInstanceAddedSignal(C.TAG):Connect(watch)
CollectionService:GetInstanceRemovedSignal(C.TAG):Connect(unwatch)
for _, instance in CollectionService:GetTagged(C.TAG) do
	watch(instance)
end

-- A showing fossil glyph takes the new letter colours at once, as the letter
-- blocks around it do.
Colors.paletteChanged:Connect(function()
	for _, w in watched do
		updateGlyph(w, w.lastState)
	end
end)

RunService.RenderStepped:Connect(stepReactions)
task.spawn(function()
	while true do
		task.wait(C.Failing.BEAT_SEC)
		creakFailingWalls()
	end
end)

log:info("ready")
