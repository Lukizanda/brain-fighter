--!strict

----------------------------------------------------------------------
-- PootuniaBombVfx
----------------------------------------------------------------------
-- Draws one lobbed baby onion from its marker part: the flight, the circle on
-- the floor that fills until it lands, and the burst. PootuniaVfxController is
-- the only caller; the contract is at the top of PootuniaVfx.
--
-- The circle's outer edge is the exact blast, and it is drawn with Reduced
-- effects too: it is what tells a player to move. Everything is worked out from
-- the shared clock, so a marker that arrives late starts partway.
----------------------------------------------------------------------

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local C = require(ReplicatedStorage.Shared.Vfx.PootuniaConstants)
local CosmeticRing = require(ReplicatedStorage.Shared.Vfx.CosmeticRing)
local Settings = require(ReplicatedStorage.Shared.Settings)

local PootuniaRig = require(script.Parent.PootuniaRig)
local playVfxAt = require(script.Parent.playVfxAt)

local MODEL_NAME = "PootuniaBombVfx"
local TURN = math.pi * 2

export type Drawing = {
	-- False once nothing is left to draw; then call destroy.
	step: (now: number) -> boolean,
	-- The marker has gone: landed, or taken away early.
	leave: (now: number) -> (),
	destroy: () -> (),
}

local PootuniaBombVfx = {}

-- Where the bomb is, `t` of the way through its time. It slows down along the
-- floor, so it goes out flat and comes down steeply.
function PootuniaBombVfx.pathAt(from: Vector3, to: Vector3, t: number): Vector3
	local along = 1 - (1 - t) ^ C.BOMB_DRAG
	local line = Vector3.new(
		from.X + (to.X - from.X) * along,
		from.Y + (to.Y - from.Y) * t,
		from.Z + (to.Z - from.Z) * along
	)
	return line + Vector3.yAxis * (4 * C.BOMB_RISE_STUDS * t * (1 - t))
end

local function addTrail(model: Model)
	local body = model:FindFirstChildWhichIsA("BasePart")
	if not body then
		return
	end
	local ends: { Attachment } = {}
	for _, side in { 0.5, -0.5 } do
		local attachment = Instance.new("Attachment")
		attachment.Position = Vector3.xAxis * (side * C.BOMB_TRAIL_WIDTH_STUDS)
		attachment.Parent = body
		table.insert(ends, attachment)
	end
	local trail = Instance.new("Trail")
	trail.Attachment0 = ends[1]
	trail.Attachment1 = ends[2]
	trail.Color = ColorSequence.new(C.BOMB_TRAIL_COLOR)
	trail.Transparency = NumberSequence.new(0.35, 1)
	trail.Lifetime = C.BOMB_TRAIL_SEC
	trail.LightInfluence = 0
	trail.FaceCamera = true
	trail.Parent = body
end

-- `isRival`: thrown by the other side of a duel, so it can hurt this player.
-- nil for a marker without its attributes, or one that landed a while ago.
function PootuniaBombVfx.draw(marker: BasePart, isRival: boolean): Drawing?
	local from = marker:GetAttribute(C.BombAttribute.FROM)
	local firedAt = marker:GetAttribute(C.BombAttribute.FIRED_AT)
	local landsAt = marker:GetAttribute(C.BombAttribute.LANDS_AT)
	local radius = marker:GetAttribute(C.BombAttribute.RADIUS)
	if typeof(from) ~= "Vector3" or type(firedAt) ~= "number" or type(landsAt) ~= "number" or type(radius) ~= "number"
		or landsAt <= firedAt or workspace:GetServerTimeNow() > landsAt + C.BOMB_NEWS_SEC then
		return nil
	end
	local ground = marker.Position
	local landing = ground + Vector3.yAxis * C.BOMB_LAND_HEIGHT_STUDS
	local ahead = Vector3.new(ground.X - from.X, 0, ground.Z - from.Z)
	local facing = if ahead.Magnitude > 0 then CFrame.lookAlong(Vector3.zero, ahead) else CFrame.identity

	local style = if isRival then C.DangerRing else C.OwnSideRing
	local ring = CosmeticRing.new(ground + Vector3.yAxis * C.BOMB_RING_LIFT_STUDS, {
		radius = radius,
		color = style.color,
		fillColor = style.fillColor,
		strokeStuds = style.strokeStuds,
		outlineTransparency = style.outlineTransparency,
		fillTransparency = style.fillTransparency,
	})
	local baby = PootuniaRig.newBaby(isRival, MODEL_NAME)
	ring.part.Parent = baby.model

	local over = false
	local trailed = Settings.isReducedVfx()

	local function step(now: number): boolean
		if over then
			return false
		end
		if now >= landsAt then
			over = true
			playVfxAt(C.Vfx.BOMB_BURST, CFrame.new(landing))
			return false
		end
		local t = math.clamp((now - firedAt) / (landsAt - firedAt), 0, 1)
		ring.setFill(t)
		local grown = math.clamp((now - firedAt) / C.BOMB_GROW_SEC, 0, 1)
		baby.pose(
			CFrame.new(PootuniaBombVfx.pathAt(from, landing, t))
				* facing
				* CFrame.Angles(-t * C.BOMB_TUMBLES * TURN, 0, 0),
			C.BOMB_GROW_FROM + (1 - C.BOMB_GROW_FROM) * grown
		)
		if not baby.model.Parent then
			baby.model.Parent = workspace
		end
		if not trailed then
			-- Once it is in place, or the trail starts at the world's middle.
			trailed = true
			addTrail(baby.model)
		end
		return true
	end

	return {
		step = step,
		leave = function(now: number)
			if now < landsAt - C.BOMB_EARLY_SEC then
				over = true
			end
		end,
		destroy = function()
			ring.destroy()
			baby.destroy()
		end,
	}
end

return PootuniaBombVfx
