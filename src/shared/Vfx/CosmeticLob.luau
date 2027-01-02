--!strict

----------------------------------------------------------------------
-- CosmeticLob — the *seen* lob: pods in flight and where they will land.
----------------------------------------------------------------------
-- Per landing, a small neon pod is thrown over the arrival point, hangs there
-- and drops straight onto it (SlamPath, as the boss's own leap). A ring marker
-- on the ground fills up to the landing radius exactly as the pod arrives
-- (CosmeticRing), then both are removed.
-- The server only describes the lob (VfxBroadcast.lob); every client draws
-- it. Geometry and Parts only: this module requires neither the Skills nor
-- the Boss layer, like CosmeticProjectile beside it.
--
-- The pod's position is a pure function of server time,
-- `workspace:GetServerTimeNow()` (never os.clock, which differs per VM), so
-- it arrives exactly at `arriveAt` whatever the latency. A payload that
-- arrives late starts part-way along the path; one that arrives after
-- `arriveAt` draws nothing.
--
-- This is gameplay information, so it is drawn with Reduced effects on too.
-- Only the Trail is dropped then.
--
-- Everything is client-local, CanCollide / CanQuery / CanTouch false (letter
-- block taps raycast into the world; nothing here may block a ray), and
-- cleans itself up.
----------------------------------------------------------------------

local Debris = game:GetService("Debris")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local CosmeticRing = require(ReplicatedStorage.Shared.Vfx.CosmeticRing)
local Settings = require(ReplicatedStorage.Shared.Settings)
local SlamPath = require(ReplicatedStorage.Shared.Core.SlamPath)
local makeInert = require(ReplicatedStorage.Shared.Vfx.makeInert)

local CosmeticLob = {}

local CosmeticLobConstants = {
	POD_DIAMETER_STUDS = 2,
	POD_NAME = "CosmeticLobPod",
	TRAIL_WIDTH_STUDS = 1.6,
	TRAIL_LIFETIME_SEC = 0.45,
	TRAIL_LIGHT_EMISSION = 0.65,
	-- Leak guard on the Debris fallback, past the arrival.
	CLEANUP_GRACE_SEC = 1,
}
local K = CosmeticLobConstants

-- The path of every pod (SlamPath), whatever the distance.
CosmeticLob.SHAPE = {
	-- As high as a player sees at the landing: it comes down within a few studs of
	-- them, and from 8 up the hang and the drop are above the frame (measured
	-- 2027-01-01).
	heightStuds = 7,
	riseShare = 0.67,
	-- 0.2 s of the Brain's 1.5: quicker than gravity from this height.
	fallShare = 0.13,
} :: SlamPath.Shape

export type LobLanding = {
	-- Where the pod arrives (the hover position).
	arrival: Vector3,
	-- The ground point under it: the marker is centred here.
	ground: Vector3,
}

export type LobParams = {
	origin: Vector3,
	landings: { LobLanding },
	-- When the payload was sent, `workspace:GetServerTimeNow()` seconds.
	launchedAt: number,
	-- When the pods arrive, same clock.
	arriveAt: number,
	color: Color3,
	markerRadius: number,
}

local function buildPod(color: Color3, withTrail: boolean): Part
	local pod = Instance.new("Part")
	pod.Name = K.POD_NAME
	pod.Shape = Enum.PartType.Ball
	pod.Size = Vector3.one * K.POD_DIAMETER_STUDS
	pod.Material = Enum.Material.Neon
	pod.Color = color
	makeInert(pod, true)

	if withTrail then
		local half = K.TRAIL_WIDTH_STUDS * 0.5
		local top = Instance.new("Attachment")
		top.Position = Vector3.new(0, half, 0)
		top.Parent = pod
		local bottom = Instance.new("Attachment")
		bottom.Position = Vector3.new(0, -half, 0)
		bottom.Parent = pod

		local trail = Instance.new("Trail")
		trail.Attachment0 = top
		trail.Attachment1 = bottom
		trail.Color = ColorSequence.new(color)
		trail.Transparency = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 0),
			NumberSequenceKeypoint.new(1, 1),
		})
		trail.Lifetime = K.TRAIL_LIFETIME_SEC
		trail.LightEmission = K.TRAIL_LIGHT_EMISSION
		trail.LightInfluence = 0
		trail.FaceCamera = true
		trail.MinLength = 0
		trail.Parent = pod
	end
	return pod
end

-- Draw a lob. Returns immediately; everything cleans itself up. Draws nothing
-- when the arrival time has already passed.
function CosmeticLob.launch(params: LobParams)
	local duration = params.arriveAt - params.launchedAt
	if duration <= 0 or workspace:GetServerTimeNow() >= params.arriveAt then
		return
	end

	local withTrail = not Settings.isReducedVfx()
	local pods: { { pod: Part, origin: Vector3, arrival: Vector3 } } = {}
	local rings: { CosmeticRing.Ring } = {}
	-- A late payload starts part-way along the path, so the pod is placed
	-- before it is parented (no frame at the world origin, no stray trail).
	local startT = math.clamp((workspace:GetServerTimeNow() - params.launchedAt) / duration, 0, 1)
	for _, landing in params.landings do
		local pod = buildPod(params.color, withTrail)
		pod.CFrame = CFrame.new(SlamPath.at(CosmeticLob.SHAPE, params.origin, landing.arrival, startT))
		pod.Parent = workspace
		Debris:AddItem(pod, duration + K.CLEANUP_GRACE_SEC)
		table.insert(pods, { pod = pod, origin = params.origin, arrival = landing.arrival })

		local ring = CosmeticRing.warning(landing.ground, {
			radius = params.markerRadius,
			color = params.color,
		})
		ring.setFill(startT)
		Debris:AddItem(ring.part, duration + K.CLEANUP_GRACE_SEC)
		table.insert(rings, ring)
	end

	local connection: RBXScriptConnection
	local function finish()
		connection:Disconnect()
		for _, entry in pods do
			entry.pod:Destroy()
		end
		for _, ring in rings do
			ring.destroy()
		end
	end

	connection = RunService.Heartbeat:Connect(function()
		local now = workspace:GetServerTimeNow()
		if now >= params.arriveAt then
			finish()
			return
		end
		local t = math.clamp((now - params.launchedAt) / duration, 0, 1)
		for _, entry in pods do
			entry.pod.CFrame = CFrame.new(SlamPath.at(CosmeticLob.SHAPE, entry.origin, entry.arrival, t))
		end
		for _, ring in rings do
			ring.setFill(t)
		end
	end)
end

return CosmeticLob
