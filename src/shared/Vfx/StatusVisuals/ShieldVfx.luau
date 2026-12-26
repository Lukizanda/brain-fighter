--!strict

----------------------------------------------------------------------
-- ShieldVfx — persistent status visual for the absorb-shield effect.
----------------------------------------------------------------------
-- Same lane as FreezeVfx (see that file's header for the burst-vs-
-- persistent split): welded geometry that lives for as long as a status
-- is active, not a fire-and-forget particle burst.
--
-- A faceted glass shell: a faint ForceField ball (it keeps the echo of the
-- spawn-protection ForceField), twenty thin panes, and a strut along every
-- edge. The struts are the rim that reads on a cream wall; the panes are
-- faint enough to see out through. All of it thins as the pool drains, and a
-- pool of more than one Shield tap has thicker, paler struts.
--
-- Driven entirely by the `_shield` character attribute, from
-- client/Vfx/ShieldVfxController. Nothing here reads or writes gameplay
-- state — not even to size itself: SkillBuffs grants the pool,
-- DamageModifierRegistry drains it, and the controller passes the shell
-- diameter in.
----------------------------------------------------------------------

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService      = game:GetService("TweenService")

local LoopSound   = require(ReplicatedStorage.Shared.Vfx.LoopSound)
local VfxConfig   = require(ReplicatedStorage.Shared.Vfx.VfxConfig)
local spawnEffect = require(ReplicatedStorage.Shared.Vfx.spawnEffect)

-- Sparkle burst played when the pool is emptied. Carries the break SFX
-- too — it's a normal EFFECTS entry, so the sound rides along with it.
local BREAK_EFFECT_ID = "shield_break"

local BUBBLE_COLOR = VfxConfig.COLORS.blue.glow
local STRUT_COLOR = Color3.fromRGB(40, 118, 255)
-- Neighbouring panes differ, so the shell reads as facets.
local PANE_COLORS = {
	Color3.fromRGB(150, 218, 255),
	Color3.fromRGB(72, 156, 255),
	Color3.fromRGB(222, 245, 255),
}

-- The panes' corners sit this far out relative to the gameplay sphere, so
-- the flat faces between them are not far inside it.
local VERTEX_RADIUS_SCALE = 1.05
local PANE_THICKNESS = 0.05
local STRUT_THICKNESS = 0.16

-- Geometry is passed in, not read from here and not read from SkillBuffs
-- either (refactor chunk 10): the sphere drawn here has to be the same
-- sphere SkillDelivery stops projectiles against, and a local copy of that
-- number would drift the moment one side was tuned. The caller owns the
-- gameplay fact and hands it over — see `diameterStuds` on `update`.

-- Opacity is the shield's health bar — the only readout the player gets
-- for a pool that has no HUD element. A full shield has a hard rim, a
-- nearly-spent one is barely there. The panes stay see-through throughout:
-- the player has to be able to see out of it.
type Opacity = { ball: number, pane: number, strut: number }

local FULL: Opacity = { ball = 0.55, pane = 0.8, strut = 0.05 }
local EMPTY: Opacity = { ball = 0.95, pane = 0.96, strut = 0.72 }
-- Brief solid pop when the pool takes a hit, so absorption is legible even
-- for chip damage that barely moves the ramp.
local FLARE: Opacity = { ball = 0.15, pane = 0.45, strut = 0 }
local HIDDEN: Opacity = { ball = 1, pane = 1, strut = 1 }

-- The same ramp for a viewer who has to aim out through the shell. The
-- caller says when (`seeThrough`): a full shell still shows its edges, and
-- still thins as the pool drains.
local CLEAR_FULL: Opacity = { ball = 0.9, pane = 0.96, strut = 0.76 }
local CLEAR_EMPTY: Opacity = { ball = 0.98, pane = 0.99, strut = 0.93 }
local CLEAR_FLARE: Opacity = { ball = 0.6, pane = 0.82, strut = 0.4 }

-- Bends the ramp between full and empty. Below 1 the shell keeps its body
-- through the early hits and then thins hard over the last sliver, so a
-- bubble that's one hit from popping looks like it.
local DEPLETION_CURVE = 0.7

-- The struts of a pool worth `strength` taps: this much thicker per tap past
-- the first, and STRUT_COLOR turning to STRONG_STRUT_COLOR, up to
-- MAX_STRENGTH. The bubble never grows: it is the size of the gameplay shell.
local STRUT_GROWTH_PER_TAP = 0.7
local MAX_STRENGTH = 4
local STRONG_STRUT_COLOR = Color3.fromRGB(214, 242, 255)

local FLARE_IN_TIME      = 0.06
local FLARE_OUT_TIME     = 0.22

local EXPAND_TIME   = 0.35
local COLLAPSE_TIME = 0.25
local FADE_TIME     = 0.20
-- A break: the shell is gone almost at once and `shield_break` throws the
-- panes outward in its place.
local BREAK_TIME    = 0.08

local SPAWN_DIAMETER = 0.2

type ActiveBubble = {
	bubble: Part,
	panes: { BasePart },
	struts: { BasePart },
	-- The pool in Shield taps, supplied by the caller.
	strength: number,
	seeThrough: boolean,
	-- The hum, looping for as long as the bubble is up.
	hum: Sound,
}

local _active: { [Model]: ActiveBubble } = {}

-- Solid from one tap up; past that the struts carry the rest.
local function opacityFor(strength: number, seeThrough: boolean): Opacity
	local alpha = math.clamp(strength, 0, 1) ^ DEPLETION_CURVE
	local function ramp(empty: number, full: number): number
		return empty + (full - empty) * alpha
	end
	local full = if seeThrough then CLEAR_FULL else FULL
	local empty = if seeThrough then CLEAR_EMPTY else EMPTY
	return {
		ball = ramp(empty.ball, full.ball),
		pane = ramp(empty.pane, full.pane),
		strut = ramp(empty.strut, full.strut),
	}
end

-- The twelve corners of an icosahedron of the given radius.
local function corners(radius: number): { Vector3 }
	local golden = (1 + math.sqrt(5)) / 2
	local out: { Vector3 } = {}
	for _, a in { -1, 1 } do
		for _, b in { -golden, golden } do
			table.insert(out, Vector3.new(0, a, b).Unit * radius)
			table.insert(out, Vector3.new(a, b, 0).Unit * radius)
			table.insert(out, Vector3.new(b, 0, a).Unit * radius)
		end
	end
	return out
end

-- Welds one piece of the shell to `root` at `offset`. Cosmetic in every
-- way the bubble is: see the notes on its properties in `start`.
local function addPiece(
	bubble: Part,
	root: BasePart,
	part: BasePart,
	offset: CFrame,
	color: Color3
): BasePart
	part.Material     = Enum.Material.SmoothPlastic
	part.Color        = color
	part.Transparency = 1
	part.CFrame       = root.CFrame * offset
	part.Anchored     = false
	part.CanCollide   = false
	part.CanQuery     = false
	part.CanTouch     = false
	part.CastShadow   = false
	part.Massless     = true
	-- A child of the bubble, so destroying the bubble takes the shell.
	part.Parent       = bubble

	local weld = Instance.new("WeldConstraint")
	weld.Part0  = part
	weld.Part1  = root
	weld.Parent = part
	return part
end

-- A triangle of glass, as the two right-angled wedges that make one.
local function addPane(
	bubble: Part,
	root: BasePart,
	a: Vector3,
	b: Vector3,
	c: Vector3,
	color: Color3,
	panes: { BasePart }
)
	local ab, ac, bc = b - a, c - a, c - b
	-- `bc` must be the longest side.
	if ab:Dot(ab) > ac:Dot(ac) and ab:Dot(ab) > bc:Dot(bc) then
		c, a = a, c
	elseif ac:Dot(ac) > bc:Dot(bc) then
		a, b = b, a
	end
	ab, ac, bc = b - a, c - a, c - b

	local right = ac:Cross(ab).Unit
	local up = bc:Cross(right).Unit
	local back = bc.Unit
	local height = math.abs(ab:Dot(up))

	local halves = {
		{ length = math.abs(ab:Dot(back)), cframe = CFrame.fromMatrix((a + b) / 2, right, up, back) },
		{ length = math.abs(ac:Dot(back)), cframe = CFrame.fromMatrix((a + c) / 2, -right, up, -back) },
	}
	for _, half in halves do
		local wedge = Instance.new("WedgePart")
		wedge.Name = "ShieldPane"
		wedge.Size = Vector3.new(PANE_THICKNESS, height, half.length)
		table.insert(panes, addPiece(bubble, root, wedge, half.cframe, color))
	end
end

-- The faceted shell round `root`: a pane per face and a strut per edge.
local function buildShell(bubble: Part, root: BasePart, radius: number): ({ BasePart }, { BasePart })
	local points = corners(radius)
	-- Corners are neighbours when they are one edge length apart.
	local edgeLength = math.huge
	for index = 2, #points do
		edgeLength = math.min(edgeLength, (points[index] - points[1]).Magnitude)
	end
	local function joined(i: number, j: number): boolean
		return (points[i] - points[j]).Magnitude < edgeLength * 1.01
	end

	local panes: { BasePart } = {}
	local struts: { BasePart } = {}
	local faces = 0
	for i = 1, #points do
		for j = i + 1, #points do
			if not joined(i, j) then continue end
			local strut = Instance.new("Part")
			strut.Name = "ShieldStrut"
			strut.Size = Vector3.new(STRUT_THICKNESS, STRUT_THICKNESS, (points[j] - points[i]).Magnitude)
			table.insert(struts, addPiece(
				bubble,
				root,
				strut,
				CFrame.lookAt((points[i] + points[j]) / 2, points[j]),
				STRUT_COLOR
			))
			for k = j + 1, #points do
				if joined(i, k) and joined(j, k) then
					faces += 1
					local color = PANE_COLORS[faces % #PANE_COLORS + 1]
					addPane(bubble, root, points[i], points[j], points[k], color, panes)
				end
			end
		end
	end
	return panes, struts
end

-- Tween every piece of the shell to `opacity`.
local function fadeTo(entry: ActiveBubble, opacity: Opacity, seconds: number)
	local info = TweenInfo.new(seconds, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
	TweenService:Create(entry.bubble, info, { Transparency = opacity.ball }):Play()
	for _, pane in entry.panes do
		TweenService:Create(pane, info, { Transparency = opacity.pane }):Play()
	end
	for _, strut in entry.struts do
		TweenService:Create(strut, info, { Transparency = opacity.strut }):Play()
	end
end

-- Thicken and pale the struts to `strength` taps.
local function thicken(entry: ActiveBubble, seconds: number)
	local extra = math.clamp(entry.strength, 1, MAX_STRENGTH) - 1
	local thickness = STRUT_THICKNESS * (1 + extra * STRUT_GROWTH_PER_TAP)
	local color = STRUT_COLOR:Lerp(STRONG_STRUT_COLOR, extra / (MAX_STRENGTH - 1))
	local info = TweenInfo.new(seconds, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
	for _, strut in entry.struts do
		TweenService:Create(strut, info, {
			Size = Vector3.new(thickness, thickness, strut.Size.Z),
			Color = color,
		}):Play()
	end
end

local function resolveRoot(character: Model): BasePart?
	local hrp = character:FindFirstChild("HumanoidRootPart")
	return if hrp and hrp:IsA("BasePart") then hrp :: BasePart else nil
end

local ShieldVfx = {}

-- Raise the bubble on `character`. No-op if one is already up — use
-- `update` to re-tune an existing bubble to a new pool value.
--
-- `strength` is the pool in Shield taps: 1 is one fresh Shield.
-- `diameterStuds` is the gameplay shell's diameter, supplied by the
-- caller: this module draws the shield, it does not define it.
-- `seeThrough` draws it faint, for a viewer looking out from inside.
function ShieldVfx.start(character: Model, strength: number, diameterStuds: number, seeThrough: boolean?)
	if _active[character] then return end

	local root = resolveRoot(character)
	if not root then return end

	local bubble = Instance.new("Part")
	bubble.Name         = "SpellShieldBubble"
	bubble.Shape        = Enum.PartType.Ball
	bubble.Material     = Enum.Material.ForceField
	bubble.Color        = BUBBLE_COLOR
	bubble.Transparency = 1
	bubble.Size         = Vector3.new(SPAWN_DIAMETER, SPAWN_DIAMETER, SPAWN_DIAMETER)
	-- Centred on the root, not on the rig's bounding-box centre, because
	-- that's where SkillDelivery centres the shell it tests against.
	bubble.CFrame       = root.CFrame
	bubble.Anchored     = false
	bubble.CanCollide   = false
	-- CanQuery off is load-bearing, not hygiene: spell targeting and the
	-- projectile raycasts sweep workspace, and a body-sized ball around
	-- the caster would swallow every one of their own shots.
	bubble.CanQuery     = false
	bubble.CanTouch     = false
	bubble.CastShadow   = false
	-- Welded to a live rig, so it must not add weight to the assembly.
	bubble.Massless     = true
	-- Parented to workspace rather than the character: FreezeVfx shards
	-- every BasePart under the character, and a bubble living in there
	-- would grow its own ice shell on a freeze.
	bubble.Parent       = workspace

	local weld = Instance.new("WeldConstraint")
	weld.Part0  = bubble
	weld.Part1  = root
	weld.Parent = bubble

	TweenService:Create(
		bubble,
		TweenInfo.new(EXPAND_TIME, Enum.EasingStyle.Back, Enum.EasingDirection.Out),
		{ Size = Vector3.new(diameterStuds, diameterStuds, diameterStuds) }
	):Play()

	-- On the root, not the bubble: the bubble is destroyed the moment the
	-- shield goes, and the hum has to fade rather than cut.
	local hum = LoopSound.start(root, VfxConfig.SFX.shieldHumLoop, VfxConfig.SFX.SHIELD_HUM_LOOP_VOLUME)

	local panes, struts = buildShell(bubble, root, diameterStuds / 2 * VERTEX_RADIUS_SCALE)
	local entry: ActiveBubble = {
		bubble = bubble,
		panes = panes,
		struts = struts,
		strength = strength,
		seeThrough = seeThrough == true,
		hum = hum,
	}
	_active[character] = entry
	-- The faces fill in while `impact_shield`'s panes snap round them.
	fadeTo(entry, opacityFor(strength, entry.seeThrough), EXPAND_TIME)
	thicken(entry, EXPAND_TIME)
end

-- Re-tune an existing bubble to a new pool value: thinner as the pool
-- drains, with a flare when it takes a hit or gains a tap. `faded` says a
-- decrease was time running out, which only thins it. Raises the bubble if
-- none is up.
function ShieldVfx.update(
	character: Model,
	strength: number,
	diameterStuds: number,
	seeThrough: boolean?,
	faded: boolean?
)
	local entry = _active[character]
	if not entry then
		ShieldVfx.start(character, strength, diameterStuds, seeThrough)
		return
	end
	if not entry.bubble.Parent then return end

	local flares = strength > entry.strength or (strength < entry.strength and not faded)
	entry.strength = strength

	local settled = opacityFor(strength, entry.seeThrough)
	thicken(entry, FADE_TIME)

	if flares then
		fadeTo(entry, if entry.seeThrough then CLEAR_FLARE else FLARE, FLARE_IN_TIME)
		task.delay(FLARE_IN_TIME, function()
			-- The bubble may have been popped by a killing blow during the flare.
			if _active[character] ~= entry or not entry.bubble.Parent then return end
			fadeTo(entry, settled, FLARE_OUT_TIME)
		end)
	else
		fadeTo(entry, settled, FADE_TIME)
	end
end

-- The shield failing under the last hit, as opposed to being cleared.
--
-- `stop` deflates quietly, which is right when the bubble is just
-- bookkeeping being torn down — a death, a despawn, a respawn. This one
-- is an event the player is meant to notice: the shell vanishes at once and
-- `shield_break` throws its panes outward from the holder's root (the break
-- SFX rides on the same EFFECTS entry).
--
-- Anchored to the root rather than to the bubble because the bubble is
-- about to be destroyed, and `spawnEffect` parents its emitters and its
-- sound to whatever anchor it's given — they'd be cut off mid-burst.
function ShieldVfx.shatter(character: Model)
	local entry = _active[character]
	if not entry then return end
	_active[character] = nil
	LoopSound.stop(entry.hum, BREAK_TIME)

	local bubble = entry.bubble
	if not bubble.Parent then return end

	local burst = VfxConfig.EFFECTS[BREAK_EFFECT_ID]
	local root  = resolveRoot(character)
	if burst and root then
		spawnEffect(burst, root)
	end

	fadeTo(entry, HIDDEN, BREAK_TIME)
	task.delay(BREAK_TIME, function()
		if bubble.Parent then bubble:Destroy() end
	end)
end

-- Collapse and destroy. Idempotent — the pool draining to zero, the
-- holder dying and the character despawning can all fire for one bubble.
function ShieldVfx.stop(character: Model)
	local entry = _active[character]
	if not entry then return end
	_active[character] = nil
	LoopSound.stop(entry.hum, COLLAPSE_TIME)

	local bubble = entry.bubble
	if not bubble.Parent then return end

	fadeTo(entry, HIDDEN, COLLAPSE_TIME)
	task.delay(COLLAPSE_TIME, function()
		if bubble.Parent then bubble:Destroy() end
	end)
end

-- Read-only probe for tests/diagnostics.
function ShieldVfx.isActive(character: Model): boolean
	return _active[character] ~= nil
end

return ShieldVfx
