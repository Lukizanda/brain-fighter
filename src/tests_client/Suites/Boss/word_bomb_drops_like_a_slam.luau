--!strict

----------------------------------------------------------------------
-- word_bomb_drops_like_a_slam — the boss's word bomb is thrown, not floated
----------------------------------------------------------------------
-- Launches a real lob and follows its pod to the landing: fast off the boss,
-- over the spot before it falls, straight down, fastest at the floor, and gone
-- on time.
--
-- NOT covered: whether it looks heavy, or stays in the player's view.
----------------------------------------------------------------------

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local POD_NAME = "CosmeticLobPod"
-- Far from every arena, so no other lob is mistaken for this one.
local ORIGIN = Vector3.new(0, 3000, 0)
local ARRIVAL = Vector3.new(70, 2995, 0)
local NEAR_STUDS = 200
local MARKER_RADIUS_STUDS = 3
local TOLERANCE_STUDS = 0.1
local GONE_WITHIN_SEC = 0.5

return {
	name = "word_bomb_drops_like_a_slam",

	run = function()
		local CosmeticLob = require(ReplicatedStorage.Shared.Vfx.CosmeticLob) :: any
		local SlamPath = require(ReplicatedStorage.Shared.Core.SlamPath) :: any
		local spec = require(ReplicatedStorage.Shared.Boss.BossConfig).BOSS_TYPES.Brain :: any
		local flight = spec.bombFlightSec

		local shape = CosmeticLob.SHAPE
		local fallsAt = 1 - shape.fallShare
		assert(shape.fallShare < shape.riseShare and shape.fallShare + shape.riseShare < 1, "it does not hang, or falls slower than it rose")
		assert((SlamPath.at(shape, ORIGIN, ARRIVAL, 0) - ORIGIN).Magnitude < TOLERANCE_STUDS, "it does not leave from the boss")
		assert((SlamPath.at(shape, ORIGIN, ARRIVAL, 1) - ARRIVAL).Magnitude < TOLERANCE_STUDS, "it does not land on its spot")
		assert(SlamPath.travel(shape, fallsAt / 2) > 0.5, "it does not launch fast")

		local launchedAt = workspace:GetServerTimeNow()
		CosmeticLob.launch({
			origin = ORIGIN,
			landings = { { arrival = ARRIVAL, ground = ARRIVAL } },
			launchedAt = launchedAt,
			arriveAt = launchedAt + flight,
			color = Color3.new(1, 1, 1),
			markerRadius = MARKER_RADIUS_STUDS,
		})
		local pod: BasePart? = nil
		for _, child in workspace:GetChildren() do
			if child.Name == POD_NAME and child:IsA("BasePart") and (child.Position - ORIGIN).Magnitude < NEAR_STUDS then
				pod = child
			end
		end
		assert(pod, "no pod was drawn")

		-- The hang may still drift the last studs across; the drop may not.
		local hangY = ARRIVAL.Y + shape.heightStuds
		local hung = false
		local falling = 0
		while pod.Parent and workspace:GetServerTimeNow() < launchedAt + flight + GONE_WITHIN_SEC do
			local at = pod.Position
			hung = hung or at.Y >= hangY - TOLERANCE_STUDS
			if hung and at.Y < hangY - TOLERANCE_STUDS * 2 then
				falling += 1
				assert(math.abs(at.X - ARRIVAL.X) < TOLERANCE_STUDS, string.format("it is %.1f studs off its spot as it falls", ARRIVAL.X - at.X))
			end
			RunService.Heartbeat:Wait()
		end
		assert(pod.Parent == nil, "the pod is still there after it landed")
		assert(hung, "it did not reach its height")
		assert(falling > 0, "it was never seen falling")
	end,
}
