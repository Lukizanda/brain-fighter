--!strict

----------------------------------------------------------------------
-- PootuniaSeedVfx
----------------------------------------------------------------------
-- The throw a Pootunia grows from: its caster's arm swings and a seed flies
-- from their hand to the spot. Looks only, for the moment between the cast and
-- the sprout. PootuniaVfx is the only caller and grows the plant as it lands.
--
-- The seed leaves as the hand comes up. The swing is played by the caster's own client, and replicates from there.
----------------------------------------------------------------------

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local C = require(ReplicatedStorage.Shared.Vfx.PootuniaConstants)
local Settings = require(ReplicatedStorage.Shared.Settings)

local PootuniaRig = require(script.Parent.PootuniaRig)
local addFlightTrail = require(script.Parent.addFlightTrail)

local MODEL_NAME = "PootuniaSeedVfx"
local HAND_NAME = "RightHand"
local TURN = math.pi * 2

export type Seed = {
	step: (now: number) -> (),
	destroy: () -> (),
}

local PootuniaSeedVfx = {}

-- One track for each Animator: every load adds another to it.
local throws: { [Animator]: AnimationTrack } = setmetatable({}, { __mode = "k" }) :: any

local function loadThrow(animator: Animator): AnimationTrack
	local animation = Instance.new("Animation")
	animation.AnimationId = C.THROW_ANIMATION_ID
	local track = animator:LoadAnimation(animation)
	track.Priority = Enum.AnimationPriority.Action
	track.Looped = false
	throws[animator] = track
	return track
end

local function swingArm(character: Model)
	local animator = character:FindFirstChildWhichIsA("Animator", true)
	if not animator then
		return
	end
	local track: AnimationTrack = throws[animator] or loadThrow(animator)
	track:Play(C.THROW_FADE_SEC, 1, C.THROW_SPEED)
	track.TimePosition = C.THROW_FROM_SEC
end

-- Where a seed is, `t` of the way from `from` to `to`.
function PootuniaSeedVfx.pathAt(from: Vector3, to: Vector3, t: number): Vector3
	return from:Lerp(to, t) + Vector3.yAxis * (4 * C.SEED_RISE_STUDS * t * (1 - t))
end

-- A throw that starts now and lands on `floor` at `landsAt`. `ownerId` is its
-- caster's; `from` is where it starts when they have no hand to be seen.
function PootuniaSeedVfx.throw(ownerId: number?, from: Vector3?, floor: Vector3, landsAt: number, isRival: boolean): Seed?
	local owner = if ownerId then Players:GetPlayerByUserId(ownerId) else nil
	local character = owner and owner.Character
	local hand = character and character:FindFirstChild(HAND_NAME)
	-- Nil only when there is nowhere to throw from.
	local function handAt(): Vector3?
		return if hand and hand:IsA("BasePart") then hand.Position else from
	end
	local start = handAt()
	if not start then
		return nil
	end
	if character and owner == Players.LocalPlayer then
		swingArm(character)
	end

	local leavesAt = workspace:GetServerTimeNow() + C.THROW_RELEASE_SEC
	local seed = PootuniaRig.newSeed(isRival, MODEL_NAME)
	local trailed = Settings.isReducedVfx()
	return {
		step = function(now: number)
			if now < leavesAt then
				return
			end
			if not seed.model.Parent then
				-- Where the swing has brought it.
				start = handAt() or start
			end
			local t = math.clamp((now - leavesAt) / (landsAt - leavesAt), 0, 1)
			seed.pose(
				CFrame.new(PootuniaSeedVfx.pathAt(start, floor, t)) * CFrame.Angles(-t * C.SEED_TUMBLES * TURN, 0, 0),
				C.SEED_SCALE
			)
			if not seed.model.Parent then
				seed.model.Parent = workspace
			end
			if not trailed then
				trailed = true
				addFlightTrail(seed.model, C.SEED_TRAIL_COLOR, C.SEED_TRAIL_WIDTH_STUDS, C.SEED_TRAIL_SEC)
			end
		end,
		destroy = seed.destroy,
	}
end

return PootuniaSeedVfx
