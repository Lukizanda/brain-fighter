-- Greybox pass: the ridge beside the three sealed gates (2027-01-01).
--
-- Not art: GAMEPLAY parts. The ring of walls has one gap at each exit, a stretch
-- of ridge 7 studs wide, so that a player shut out by a re-sealed gate can climb
-- back in. At 12 studs high it let players out as well: a jump onto it, or from
-- it onto the gate's top, skipped the gate. Flame Cloak's jump lands on
-- anything up to 14 studs over the ground it starts from.
--
-- For Stones, Spit and Overhang this makes that stretch RIDGE_TOP high, in its
-- inner part only, and puts a stair of three steps outside it. The first step
-- (Ledge_Return_<Exit>_1) stays as it was. The second is made higher and set
-- square to the ridge, and a third stands where the ridge's outer part was.
-- Every rise is under 6 studs, for a plain jump of 7.2.
--
-- A higher ridge is not enough by itself: the wall tops beside it are 16 to 18
-- studs high, a boosted player can get up there, and 22 is a short hop from 18.
-- So near each gate nobody can stand on them: an invisible Fall_Collider fills
-- the strip in front of the ring's own invisible wall, flush with the wall's
-- face, and another closes the air over the gate (the doorway itself is clear).
--
-- The ridge part keeps its name, its attributes and its inner face, so the boss
-- arena's other passes see the same part, only taller. A re-run finds the parts
-- by their `GateRidge` attribute and gives the same result.
-- Run: return require(game.ServerStorage.LevelArtRun:Clone())("greybox/gate_ridges.luau")
-- then gym/dress/gate_ridges.luau for the art, then greybox/reach_check.luau.
local ChangeHistoryService = game:GetService("ChangeHistoryService")

local V3 = Vector3.new

local PASS = "Greybox_GateRidges"
local ATTR_PASS = "GreyboxPass"
local ATTR_EXIT = "GateRidge" -- on the ridge part: which exit it belongs to

local EXITS = { "Stones", "Spit", "Overhang" }

-- Studs over the arena floor.
local RIDGE_TOP = 22
local SECOND_TOP = 10.5
local THIRD_TOP = 16.2

-- Studs out from the ridge's inner face.
local RIDGE_DEPTH = 4
local THIRD_DEPTH = 4.2
local SECOND_DEPTH = 4.5

local STEP_WIDTH = 6.8 -- a hair inside the gap, which is 7
-- The filled strip: every wall top within reach of a boosted jump and dash.
local FILL_RANGE = 50 -- studs from the gate to the nearest point of the wall
local FILL_MIN_TOP = 12 -- lower ridge parts are benches: players may stand on them
local FILL_TOP = 70 -- as high as the ring's own wall
local FILL_NAME = "Fall_Collider"

local OLD_TOP = 12 -- the ridge part as the first build left it
local FIND_RANGE = 12 -- studs from the second step to the ridge part, flat
local FLAT = V3(1, 0, 1)

local report: { string } = {}

local function ridgeFor(island: Instance, exit: string, step: BasePart): BasePart
	local best, bestDist = nil, FIND_RANGE
	for _, part in island:GetChildren() do
		if part:IsA("BasePart") and part.Name == "Ridge_Segment" then
			if part:GetAttribute(ATTR_EXIT) == exit then
				return part
			end
			local dist = ((part.Position - step.Position) * FLAT).Magnitude
			if math.abs(part.Size.Y - OLD_TOP) < 0.1 and dist < bestDist then
				best, bestDist = part, dist
			end
		end
	end
	return assert(best, "no low ridge beside " .. exit)
end

local function fill(island: Instance, over: BasePart, size: Vector3, offset: Vector3)
	local part = Instance.new("Part")
	part.Name = FILL_NAME
	part.Anchored = true
	part.CanTouch = false
	part.CastShadow = false
	part.Transparency = 1
	part.TopSurface = Enum.SurfaceType.Smooth
	part.BottomSurface = Enum.SurfaceType.Smooth
	part.Size = size
	part.CFrame = over.CFrame * CFrame.new(offset)
	part:SetAttribute(ATTR_PASS, PASS)
	part:SetAttribute("ArenaId", over:GetAttribute("ArenaId"))
	part.Parent = island
end

-- Over the whole gate; over the inner half of each tall ridge part near it.
local function closeTops(island: Instance, gate: BasePart, centre: Vector3, done: { [BasePart]: boolean }): number
	local function height(part: BasePart): number
		return centre.Y + FILL_TOP - (part.Position.Y + part.Size.Y / 2)
	end
	local h = height(gate)
	fill(island, gate, V3(gate.Size.X, h, gate.Size.Z), V3(0, (gate.Size.Y + h) / 2, 0))
	local count = 0
	for _, part in island:GetChildren() do
		if part.Name ~= "Ridge_Segment" or done[part] or part:GetAttribute(ATTR_EXIT) then
			continue
		end
		local l = part.CFrame:PointToObjectSpace(gate.Position)
		local half = part.Size / 2
		local gap = V3(math.max(math.abs(l.X) - half.X, 0), 0, math.max(math.abs(l.Z) - half.Z, 0)).Magnitude
		if part.Position.Y + half.Y - centre.Y > FILL_MIN_TOP and gap < FILL_RANGE then
			done[part] = true
			local inward = math.sign(part.CFrame:PointToObjectSpace(centre).X)
			h = height(part)
			fill(island, part, V3(half.X, h, part.Size.Z), V3(inward * half.X / 2, half.Y + h / 2, 0))
			count += 1
		end
	end
	return count
end

local function run()
	local island = workspace.Arena.IslandReview
	local floor = island:GetAttribute("FloorY")
	local centre = V3(island:GetAttribute("CenterX"), floor, island:GetAttribute("CenterZ"))

	for _, part in island:GetChildren() do
		if part.Name == FILL_NAME and part:GetAttribute(ATTR_PASS) == PASS then
			part:Destroy()
		end
	end
	for _, exit in EXITS do
		local second = island:FindFirstChild("Ledge_Return_" .. exit .. "_2") :: BasePart
		local ridge = ridgeFor(island, exit, second)
		local bottom = second.Position.Y - second.Size.Y / 2 - floor

		-- The ridge's own frame on the floor, X pointing out of the arena.
		local out = ridge.CFrame.XVector
		if out:Dot(ridge.Position - centre) < 0 then
			out = -out
		end
		local inner = ridge.Position - out * ridge.Size.X / 2
		local face = CFrame.fromMatrix(V3(inner.X, floor, inner.Z), out, Vector3.yAxis)
		local function place(part: BasePart, from: number, depth: number, low: number, top: number, width: number)
			part.Size = V3(depth, top - low, width)
			part.CFrame = face * CFrame.new(from + depth / 2, (low + top) / 2, 0)
		end

		local third = island:FindFirstChild("Ledge_Return_" .. exit .. "_3") :: BasePart
		if not third then
			third = second:Clone()
			third.Name = "Ledge_Return_" .. exit .. "_3"
			third.Parent = island
		end
		ridge:SetAttribute(ATTR_EXIT, exit)
		for _, part in { ridge, second, third } do
			part:SetAttribute(ATTR_PASS, PASS)
		end
		place(ridge, 0, RIDGE_DEPTH, 0, RIDGE_TOP, ridge.Size.Z)
		place(third, RIDGE_DEPTH, THIRD_DEPTH, bottom, THIRD_TOP, STEP_WIDTH)
		place(second, RIDGE_DEPTH + THIRD_DEPTH, SECOND_DEPTH, bottom, SECOND_TOP, STEP_WIDTH)
		table.insert(report, string.format("%s: ridge +%g, steps +%g and +%g at (%.0f, %.0f)", exit, RIDGE_TOP,
			SECOND_TOP, THIRD_TOP, ridge.Position.X, ridge.Position.Z))
	end
	-- After every ridge is marked, so that none of the three is filled.
	local done = {}
	for _, exit in EXITS do
		local gate = island:FindFirstChild("Gate_" .. exit) :: BasePart
		table.insert(report, string.format("%s: %d wall tops closed", exit, closeTops(island, gate, centre, done)))
	end
end

local recording = ChangeHistoryService:TryBeginRecording(PASS)
local ok, err = pcall(run)
if recording then
	ChangeHistoryService:FinishRecording(
		recording,
		if ok then Enum.FinishRecordingOperation.Commit else Enum.FinishRecordingOperation.Cancel
	)
end
assert(ok, err)
return PASS .. "\n" .. table.concat(report, "\n")
