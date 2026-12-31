--!strict

----------------------------------------------------------------------
-- WakeMotion
----------------------------------------------------------------------
-- How the boss's body moves as it wakes, as pure curves over time (seconds
-- since its eyes first open; negative while it still sleeps). Ceremony turns
-- them into a Pose.
--
-- It should read as heavy: a snort, a push up that is not enough, a slump into
-- a crouch, then a leap and a slam that ripples through it. So:
--   - every channel is one continuous curve, from the sleeping pose to rest
--   - it gathers before it leaps, falls faster than it rose, and overshoots
--   - loose parts (lobes, stem, cap, neurons) follow the body late
----------------------------------------------------------------------

local C = require(script.Parent.WakeMotionConstants)

local WakeMotion = {}

export type Key = { at: number, value: number }

export type Sample = {
	lift: number,       -- studs above the rest pose
	squash: number,     -- fraction flatter (negative = stretched)
	pitch: number,      -- radians; negative nods forward
	roll: number,
	lobeOpen: number,   -- radians
	eyesShut: number,
	coreLight: number,  -- multiplies the core's light
	stemPitch: number,
	stemRoll: number,
	capLift: number,    -- studs the cap is off the head
	neuronLift: number,
}

-- The slope a curve passes through key `i` with: level at a peak or a dip, so
-- it never swings past a key, and at the ends.
local function slopeAt(track: { Key }, i: number): number
	local before, key, after = track[i - 1], track[i], track[i + 1]
	if not before or not after then
		return 0
	end
	local slopeIn = (key.value - before.value) / (key.at - before.at)
	local slopeOut = (after.value - key.value) / (after.at - key.at)
	if slopeIn * slopeOut <= 0 then
		return 0
	end
	return 2 * slopeIn * slopeOut / (slopeIn + slopeOut)
end

-- The value of a track at `t`: a smooth curve through its keys, held at the
-- first and last.
function WakeMotion.valueAt(track: { Key }, t: number): number
	if t <= track[1].at then
		return track[1].value
	end
	for i = 2, #track do
		local a, b = track[i - 1], track[i]
		if t < b.at then
			local span = b.at - a.at
			local k = (t - a.at) / span
			local k2, k3 = k * k, k * k * k
			return (2 * k3 - 3 * k2 + 1) * a.value
				+ (k3 - 2 * k2 + k) * span * slopeAt(track, i - 1)
				+ (3 * k2 - 2 * k3) * b.value
				+ (k3 - k2) * span * slopeAt(track, i)
		end
	end
	return track[#track].value
end

-- An uneven shiver: three rates that never line up, so no beat shows.
local function shiver(t: number): number
	local sum = 0
	for _, hz in C.SHIVER_HZ do
		sum += math.sin(t * hz * 2 * math.pi)
	end
	return sum / #C.SHIVER_HZ
end

function WakeMotion.sample(t: number): Sample
	local valueAt = WakeMotion.valueAt
	local lift = valueAt(C.LIFT, t)
	local pitch = valueAt(C.PITCH, t)
	local roll = valueAt(C.ROLL, t)
	local strain = valueAt(C.STRAIN, t) * shiver(t)

	-- How far behind the body its loose parts are.
	local stemLag = t - C.STEM_LAG_SEC
	local neuronLag = t - C.NEURON_LAG_SEC
	local capFall = valueAt(C.LIFT, t - C.CAP_LAG_SEC) - lift

	return {
		lift = lift,
		squash = valueAt(C.SQUASH, t),
		pitch = pitch + strain,
		roll = roll + strain * C.STRAIN_ROLL_SHARE,
		lobeOpen = math.max(valueAt(C.LOBE_OPEN, t), 0),
		eyesShut = math.clamp(valueAt(C.LIDS, t), 0, 1),
		coreLight = valueAt(C.CORE_LIGHT, t),
		stemPitch = valueAt(C.STEM_TUCK, t) + (valueAt(C.PITCH, stemLag) - pitch) * C.STEM_GAIN,
		stemRoll = (valueAt(C.ROLL, stemLag) - roll) * C.STEM_GAIN,
		capLift = math.clamp(capFall * C.CAP_GAIN, 0, C.CAP_MAX_LIFT_STUDS),
		neuronLift = valueAt(C.LIFT, neuronLag) - lift,
	}
end

return WakeMotion
