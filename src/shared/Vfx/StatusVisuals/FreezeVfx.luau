--!strict

----------------------------------------------------------------------
-- FreezeVfx — persistent status visual for the freeze and chill effects.
----------------------------------------------------------------------
-- Lives in the "status visual" lane, separate from the burst-VFX path
-- through VfxConfig + VfxController.spawnEffect. See
-- wiki/systems/SkillPipeline.md § "VFX layers".
--
-- Burst-vs-persistent split: bursts are fire-and-forget particles
-- (cast/impact). Status visuals are welded geometry that persists for
-- the duration of an active status. They share the same color source
-- (VfxConfig.COLORS) but use a different runtime because the
-- ParticleEmitter pipeline doesn't carry "weld parts to limbs for N
-- seconds" semantics.
--
-- Two looks, told apart at a glance: "frozen" encases every limb in jagged
-- ice blocks with a pale rim round the whole shape; "chilled" is a thin frost
-- on the legs and a cold tint over the body, which stays readable as a player
-- who can still act.
--
-- CLIENT ONLY, and driven by the `_frozen` attribute rather than called
-- from the freeze handler. `client/Vfx/FreezeVfxController` is the sole
-- caller; nothing else should invoke start/stop directly.
--
-- This used to run on whichever VM applied the effect, which meant a
-- player-cast freeze built one set of shards on the server (replicating
-- down) and another on the caster's client, welded to the same limbs.
-- It looked *almost* right — two identical ice shells overlapping — which
-- is why it survived so long. Welded Parts and tweens do replicate, so
-- unlike a ParticleEmitter burst this was never invisible; it was double.
----------------------------------------------------------------------

local Debris            = game:GetService("Debris")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService        = game:GetService("RunService")
local TweenService      = game:GetService("TweenService")

local Logger    = require(ReplicatedStorage.Shared.Core.Logger)
local VfxConfig = require(ReplicatedStorage.Shared.Vfx.VfxConfig)

local log = Logger.new("FreezeVfx")

-- Per-limb shards are emitted on every visible BasePart of the character.
-- Rig-agnostic by design: R15 players, the Patroller-based bosses, and the
-- custom BossBrain rig all share this path. The previous hardcoded R15 limb
-- list silently produced zero shards on BossBrain (no "Head"/"UpperTorso"),
-- which is why bosses looked un-encased.
local MIN_PART_VOLUME = 0.5      -- studs³; filter out attachment-only stubs
-- The largest parts get ice, up to this many. Above an R15 rig's limb count;
-- it is there for the Brain, whose folds are some 160 parts.
local MAX_ICE_PARTS = 24

local OVERSIZE       = 1.7
-- Deeper than the blue ward palette: pale ice vanished on the gym's cream
-- walls. The pale rim is what carries the shape on a dark one.
local ICE_COLOR      = Color3.fromRGB(34, 112, 236)
local TRANSPARENCY   = 0.25
local RIM_COLOR      = Color3.fromRGB(226, 248, 255)
local EXPAND_TIME    = 0.4
local COLLAPSE_TIME  = 0.2
local ROT_RANGE_XZ   = math.rad(35)

-- Chill: a close-fitting coat on the legs. Only a duelist is ever chilled
-- and every duelist is R15, so the limbs can be named.
local CHILL_LIMBS: { [string]: true } = {
	LeftUpperLeg = true, LeftLowerLeg = true, LeftFoot = true,
	RightUpperLeg = true, RightLowerLeg = true, RightFoot = true,
}
local CHILL_OVERSIZE = 1.2
local CHILL_TRANSPARENCY = 0.2
local CHILL_TINT_TRANSPARENCY = 0.6

-- Melt: each piece cracks loose, slides down and thins to a drip as it
-- fades. Started a little apart so the ice comes off in pieces.
local MELT_TIME = 0.7
local MELT_STAGGER_SEC = 0.2
local MELT_DROP_STUDS = 2.5
-- Share of its size a piece ends at: thin across, stretched down.
local MELT_END_SCALE = Vector3.new(0.15, 0.6, 0.15)

export type Look = "frozen" | "chilled"

-- `shell` holds the frozen look's ice so one Highlight can outline all of it.
type Active = { look: Look, parts: { Part }, tint: Highlight?, shell: Model?, rim: Highlight? }

local _active: { [Humanoid]: Active } = {}

local function makeExpandTween(p: Part, targetSize: Vector3): Tween
	return TweenService:Create(
		p,
		TweenInfo.new(EXPAND_TIME, Enum.EasingStyle.Back, Enum.EasingDirection.Out),
		{ Size = targetSize }
	)
end

local function makeCollapseTween(p: Part): Tween
	return TweenService:Create(
		p,
		TweenInfo.new(COLLAPSE_TIME, Enum.EasingStyle.Quad, Enum.EasingDirection.In),
		{ Size = Vector3.new(0, 0, 0) }
	)
end

-- A shell of ice around `limb`, growing in. `turn` skews it off the limb's
-- own axes.
local function spawnIce(
	limb: BasePart,
	oversize: number,
	transparency: number,
	turn: CFrame,
	parent: Instance
): Part
	local icePart = Instance.new("Part")
	icePart.Name        = "IceShard"
	icePart.Material    = Enum.Material.Ice
	icePart.Color       = ICE_COLOR
	icePart.Transparency = transparency
	icePart.CanCollide  = false
	icePart.Anchored    = false
	icePart.CastShadow  = false
	icePart.Size        = Vector3.new(0.1, 0.1, 0.1)
	icePart.CFrame      = limb.CFrame * turn
	icePart.Parent      = parent

	local weld = Instance.new("WeldConstraint")
	weld.Part0  = icePart
	weld.Part1  = limb
	weld.Parent = icePart

	makeExpandTween(icePart, limb.Size * oversize):Play()
	return icePart
end

local function encase(character: Instance, shell: Model): { Part }
	local limbs: { BasePart } = {}
	for _, desc in character:GetDescendants() do
		if not desc:IsA("BasePart") then continue end
		local limb = desc :: BasePart
		if limb.Name == "HumanoidRootPart" then continue end
		-- Skip Accessory contents (hats, hair, handles) — they read as costume,
		-- not body, and would litter the encasement with floating shards.
		if limb:FindFirstAncestorOfClass("Accessory") or limb:GetAttribute(VfxConfig.COSTUME_ATTRIBUTE) then continue end
		local sz = limb.Size
		if sz.X * sz.Y * sz.Z < MIN_PART_VOLUME then continue end
		table.insert(limbs, limb)
	end
	table.sort(limbs, function(a: BasePart, b: BasePart): boolean
		return a.Size.X * a.Size.Y * a.Size.Z > b.Size.X * b.Size.Y * b.Size.Z
	end)

	local parts: { Part } = {}
	for i = 1, math.min(#limbs, MAX_ICE_PARTS) do
		local rx = (math.random() * 2 - 1) * ROT_RANGE_XZ
		local ry = math.random() * math.pi * 2
		local rz = (math.random() * 2 - 1) * ROT_RANGE_XZ
		table.insert(parts, spawnIce(limbs[i], OVERSIZE, TRANSPARENCY, CFrame.Angles(rx, ry, rz), shell))
	end
	return parts
end

local function frostLegs(character: Instance): { Part }
	local parts: { Part } = {}
	for _, limb in character:GetChildren() do
		if CHILL_LIMBS[limb.Name] and limb:IsA("BasePart") then
			table.insert(parts, spawnIce(limb, CHILL_OVERSIZE, CHILL_TRANSPARENCY, CFrame.identity, workspace))
		end
	end
	return parts
end

local function coldTint(character: Instance): Highlight
	local tint = Instance.new("Highlight")
	tint.Name                = "ChillTint"
	tint.FillColor           = ICE_COLOR
	tint.FillTransparency    = CHILL_TINT_TRANSPARENCY
	tint.OutlineTransparency = 1
	-- Not through walls: cover hides a chilled player.
	tint.DepthMode           = Enum.HighlightDepthMode.Occluded
	tint.Adornee             = character
	tint.Parent              = character
	return tint
end

local function outline(shell: Model): Highlight
	local rim = Instance.new("Highlight")
	rim.Name             = "IceRim"
	rim.FillTransparency = 1
	rim.OutlineColor     = RIM_COLOR
	-- Not through walls, as for the tint.
	rim.DepthMode        = Enum.HighlightDepthMode.Occluded
	rim.Adornee          = shell
	rim.Parent           = shell
	return rim
end

local function collapse(p: Part)
	makeCollapseTween(p):Play()
	Debris:AddItem(p, COLLAPSE_TIME)
end

local function drip(p: Part)
	local weld = p:FindFirstChildOfClass("WeldConstraint")
	if weld then weld:Destroy() end
	p.Anchored = true
	local delaySec = math.random() * MELT_STAGGER_SEC
	TweenService:Create(
		p,
		TweenInfo.new(MELT_TIME, Enum.EasingStyle.Quad, Enum.EasingDirection.In, 0, false, delaySec),
		{
			CFrame = p.CFrame.Rotation + p.Position - Vector3.yAxis * MELT_DROP_STUDS,
			Size = p.Size * MELT_END_SCALE,
			Transparency = 1,
		}
	):Play()
	Debris:AddItem(p, delaySec + MELT_TIME)
end

local FreezeVfx = {}

-- Put `look` on the rig, replacing the other one if it is up.
function FreezeVfx.start(humanoid: Humanoid, look: Look)
	-- Server shards would replicate down and land on top of the caster's
	-- own local set. Refuse rather than degrade, matching `spawnEffect`:
	-- the flag is the contract, and only clients render it.
	if RunService:IsServer() then
		log:warnThrottled("server_call", 5, string.format(
			"refused on the server — freeze shards are client-drawn from the " ..
			"`_frozen` attribute. Set the flag via SkillEffects instead.\n%s",
			debug.traceback()
		))
		return
	end
	local current = _active[humanoid]
	if current and current.look == look then return end
	FreezeVfx.stop(humanoid)

	local character = humanoid.Parent
	if not character then return end

	if look == "frozen" then
		local shell = Instance.new("Model")
		shell.Name = "IceShell"
		shell.Parent = workspace
		_active[humanoid] = { look = look, parts = encase(character, shell), shell = shell, rim = outline(shell) }
	else
		_active[humanoid] = { look = look, parts = frostLegs(character), tint = coldTint(character) }
	end
end

-- Take the ice off: a quick collapse, or the melt when `melting`.
function FreezeVfx.stop(humanoid: Humanoid, melting: boolean?)
	local active = _active[humanoid]
	if not active then return end
	_active[humanoid] = nil

	if active.tint then
		active.tint:Destroy()
	end
	for _, p in active.parts do
		if not p.Parent then continue end
		if melting then drip(p) else collapse(p) end
	end
	-- The rim goes at once; the shell after its last piece has left.
	if active.rim then
		active.rim:Destroy()
	end
	if active.shell then
		Debris:AddItem(active.shell, if melting then MELT_STAGGER_SEC + MELT_TIME else COLLAPSE_TIME)
	end
end

return FreezeVfx
