--!strict

----------------------------------------------------------------------
-- BlockAim
----------------------------------------------------------------------
-- Which letter block the pointer means. Hover and tap both ask here, so
-- what glows is always what a click pops.
--
-- A block straight under the pointer wins. Failing that, the nearest one
-- within BlockTapConfig.SNAP_SCREEN_FRACTION of it is taken (sticky aim):
-- letter orbs are much smaller on screen than the cubes they replaced. The
-- margin is on screen and not in studs, because it is the far, small orbs
-- that are hard to hit.
--
-- Snapping only ever picks a block the player could have clicked: in
-- reach and in plain sight. It stands aside for a scramble-puzzle letter,
-- which BombTapController owns.
--
-- The camera can sit behind a wall and look through it (Camera/SeeThrough).
-- What it looks through, on its own side of the player, does not stop a tap.
----------------------------------------------------------------------

local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local BlockShoot = require(ReplicatedStorage.Shared.BlockShoot)
local BlockTapConfig = require(ReplicatedStorage.Shared.BlockShoot.BlockTapConfig)
local LetterBlocks = require(ReplicatedStorage.Shared.LetterBlocks)
local SeeThrough = require(script.Parent.Camera.SeeThrough)
local BombClientConstants = require(script.Parent.Vfx.BombClientConstants)

local BODY_NAME = "Cube"
local HALF = 0.5
-- At least this transparent counts as looked through.
local SEE_THROUGH_TRANSPARENCY = 0.25
local MAX_PIERCED = 16
local DIRECT_PROBE_STUDS = BlockShoot.MAX_RAYCAST_DISTANCE * BlockTapConfig.HOVER_PROBE_MULTIPLIER

local BlockAim = {}

export type Aim = {
	block: Model,
	-- Camera to block, in studs.
	distance: number,
}

type Candidate = { block: Model, body: BasePart, gap: number, distance: number }

local function paramsFor(character: Model): RaycastParams
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = { character }
	return params
end

local function isSeeThrough(part: BasePart): boolean
	return part.Transparency >= SEE_THROUGH_TRANSPARENCY or SeeThrough.get():isFaded(part)
end

-- A raycast that goes on through see-through parts nearer to the camera than
-- the player is. Finds nothing when solid-looking art covers that stretch: a
-- letter the player cannot see is not one they can tap.
local function castPastNearWalls(camera: Camera, character: Model, origin: Vector3, reach: Vector3): RaycastResult?
	local params = paramsFor(character)
	local look = camera.CFrame.LookVector
	local eye = camera.CFrame.Position
	local playerDepth = (camera.Focus.Position - eye):Dot(look)
	local pierced = false
	for _ = 1, MAX_PIERCED do
		local result = workspace:Raycast(origin, reach, params)
		if not result then
			return nil
		end
		local part = result.Instance :: BasePart
		local depth = (result.Position - eye):Dot(look)
		if depth >= playerDepth or BlockShoot.findLetterBlock(part) or not isSeeThrough(part) then
			if not pierced then
				return result
			end
			local toResult = result.Position - origin
			local nearShare = math.clamp(playerDepth / math.max(depth, playerDepth), 0, 1)
			return if SeeThrough.get():isHidden(origin, origin + toResult * nearShare) then nil else result
		end
		params:AddToFilter(part)
		pierced = true
	end
	return nil
end

-- Puzzle letters can be tapped through walls, so this looks for them alone.
local function pointsAtPuzzleLetter(ray: Ray): boolean
	local folder = workspace:FindFirstChild(BombClientConstants.CLIENT_FOLDER_NAME)
	if not folder then
		return false
	end
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Include
	params.FilterDescendantsInstances = { folder }
	return workspace:Raycast(ray.Origin, ray.Direction * BlockShoot.MAX_RAYCAST_DISTANCE, params) ~= nil
end

local function inPlainSight(camera: Camera, character: Model, origin: Vector3, candidate: Candidate): boolean
	local toBody = candidate.body.Position - origin
	local result = castPastNearWalls(camera, character, origin, toBody)
	return result ~= nil and result.Instance:IsDescendantOf(candidate.block)
end

local function snap(camera: Camera, character: Model, point: Vector2, held: Model?): Aim?
	local origin = camera.CFrame.Position
	local viewportHeight = camera.ViewportSize.Y
	local margin = viewportHeight * BlockTapConfig.SNAP_SCREEN_FRACTION
	local holdBonus = viewportHeight * BlockTapConfig.SNAP_HOLD_SCREEN_FRACTION
	local pixelsPerStudAtOne = viewportHeight * HALF / math.tan(math.rad(camera.FieldOfView) * HALF)

	local candidates: { Candidate } = {}
	for _, instance in CollectionService:GetTagged(LetterBlocks.TAG) do
		local body = instance:FindFirstChild(BODY_NAME)
		if not (instance:IsA("Model") and body and body:IsA("BasePart")) then
			continue
		end
		local screen, onScreen = camera:WorldToViewportPoint(body.Position)
		local distance = (body.Position - origin).Magnitude
		if not onScreen or distance > BlockShoot.MAX_RAYCAST_DISTANCE then
			continue
		end
		local radius = body.Size.X * HALF * pixelsPerStudAtOne / screen.Z
		local gap = (Vector2.new(screen.X, screen.Y) - point).Magnitude - radius
		-- The block already lit is let go a little later than it was caught,
		-- so the glow does not flicker between two neighbours.
		if instance == held then
			gap -= holdBonus
		end
		if gap <= margin then
			table.insert(candidates, { block = instance, body = body, gap = gap, distance = distance })
		end
	end

	table.sort(candidates, function(a: Candidate, b: Candidate): boolean
		return a.gap < b.gap
	end)
	for _, candidate in candidates do
		if inPlainSight(camera, character, origin, candidate) then
			return { block = candidate.block, distance = candidate.distance }
		end
	end
	return nil
end

-- `point` is in viewport space (GetMouseLocation, or input.Position plus the
-- GUI inset). `held` is the block that is lit now, if any.
--
-- A block straight under the pointer is returned even when it is past tap
-- reach, so the caller can say "too far" instead of nothing; check
-- `distance`. A snap never goes past reach.
function BlockAim.pick(camera: Camera, character: Model, point: Vector2, held: Model?): Aim?
	local ray = camera:ViewportPointToRay(point.X, point.Y)
	local result = castPastNearWalls(camera, character, ray.Origin, ray.Direction * DIRECT_PROBE_STUDS)
	local direct = result and BlockShoot.findLetterBlock(result.Instance)
	if direct and result then
		return { block = direct, distance = result.Distance }
	end
	if pointsAtPuzzleLetter(ray) then
		return nil
	end
	return snap(camera, character, point, held)
end

return BlockAim
