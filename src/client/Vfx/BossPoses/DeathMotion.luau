--!strict

----------------------------------------------------------------------
-- DeathMotion
----------------------------------------------------------------------
-- How the boss's body moves as it dies, as pure curves over the seconds since
-- its last hit, up to the burst. Ceremony turns them into a Pose.
--
-- It should read as something heavy giving way: knocked back, reeling, sagging,
-- then swelling in three heaves with a dip before each, and one hard squeeze
-- before it goes. Loose parts follow late. Same approach as WakeMotion, whose
-- curve it uses.
----------------------------------------------------------------------

local C = require(script.Parent.DeathMotionConstants)
local WakeMotion = require(script.Parent.WakeMotion)

local TAU = 2 * math.pi

local DeathMotion = {}

export type Sample = {
	lift: number,        -- studs above the rest pose
	scale: Vector3,      -- of the lobes
	pitch: number,       -- radians; negative nods forward
	roll: number,
	yaw: number,
	lobeOpen: number,
	eyesShut: number,
	-- How far the eyes have rolled from straight ahead: right, up (studs).
	eyeRoll: Vector2,
	coreLight: number,
	heat: number,        -- 0 to 1, how white-hot
	stemPitch: number,
	stemRoll: number,
	capLift: number,     -- studs the cap is off the head
	neuronLift: number,
	neuronRadius: number,
	neuronSpeed: number,
}

-- An uneven shiver: three rates that never line up, so no beat shows.
local function shiver(t: number): number
	local sum = 0
	for _, hz in C.SHIVER_HZ do
		sum += math.sin(t * hz * TAU)
	end
	return sum / #C.SHIVER_HZ
end

function DeathMotion.sample(t: number): Sample
	local valueAt = WakeMotion.valueAt
	local lift = valueAt(C.LIFT, t)
	local pitch = valueAt(C.PITCH, t)
	local roll = valueAt(C.ROLL, t)
	local swell = 1 + valueAt(C.SWELL, t)
	local squash = valueAt(C.SQUASH, t)
	local strain = valueAt(C.STRAIN, t) * shiver(t)
	local dizzy = valueAt(C.DIZZY, t) * C.DIZZY_RADIUS_STUDS
	local angle = t * C.DIZZY_HZ * TAU

	local stemLag = t - C.STEM_LAG_SEC
	local capFall = valueAt(C.LIFT, t - C.CAP_LAG_SEC) - lift

	return {
		lift = lift,
		scale = Vector3.new(1 + squash / 2, 1 - squash, 1 + squash / 2) * swell,
		pitch = pitch + strain,
		roll = roll + strain * C.STRAIN_ROLL_SHARE,
		yaw = valueAt(C.YAW, t),
		lobeOpen = math.max(valueAt(C.LOBE_OPEN, t), 0),
		eyesShut = math.clamp(valueAt(C.LIDS, t), 0, 1),
		eyeRoll = Vector2.new(math.cos(angle), math.sin(angle)) * dizzy,
		coreLight = valueAt(C.CORE_LIGHT, t),
		heat = math.clamp(valueAt(C.HEAT, t), 0, 1),
		stemPitch = (valueAt(C.PITCH, stemLag) - pitch) * C.STEM_GAIN,
		stemRoll = (valueAt(C.ROLL, stemLag) - roll) * C.STEM_GAIN,
		capLift = math.clamp(capFall * C.CAP_GAIN, 0, C.CAP_MAX_LIFT_STUDS),
		neuronLift = valueAt(C.LIFT, t - C.NEURON_LAG_SEC) - lift,
		neuronRadius = valueAt(C.NEURON_RADIUS, t),
		neuronSpeed = valueAt(C.NEURON_SPEED, t),
	}
end

return DeathMotion
