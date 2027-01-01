-- Dress pass: the wall bay and the climb-back steps beside the three gates, in
-- the school hall's timber and cream. A finishing step of gym/dress/hall.luau:
-- the parts are the hall's (ArtPass = Gym_Hall) and the art goes in its folder,
-- but the hall's corner posts are up to 6 studs wide and would fill a bay that
-- is 7. Here the bay shows whole, and the posts stop at its ends.
-- Run greybox/gate_ridges.luau first; run this again after every hall.luau:
-- return require(game.ServerStorage.LevelArtRun:Clone())("gym/dress/gate_ridges.luau")
-- Deterministic, and safe to run twice.
local ChangeHistoryService = game:GetService("ChangeHistoryService")
local ART = require(game.ServerStorage.LevelArtPrelude:Clone())

local PASS = "Gym_Hall"
local KIT = "Kit_GymHall"
local V3 = Vector3.new

local EXITS = { "Stones", "Spit", "Overhang" }
local ATTR_EXIT = "GateRidge" -- set by greybox/gate_ridges.luau
local POST_GAP = 0.05 -- between a post and the bay's end
local POST_MIN = 0.5 -- a thinner sliver of post is taken out
local BAY_REACH = 1 -- posts this far beyond the bay's faces still count
local SAME_SPOT = 1 -- studs, flat: art that stands on a part

local PLINTH_MAX = 15 -- studs: a taller step is built of two

local report: { string } = {}

-- Half the length of `part` along `axis`.
local function halfAlong(part: BasePart, axis: Vector3): number
	local cf, size = part.CFrame, part.Size
	return (math.abs(cf.XVector:Dot(axis)) * size.X + math.abs(cf.YVector:Dot(axis)) * size.Y
		+ math.abs(cf.ZVector:Dot(axis)) * size.Z) / 2
end

-- Cut one block of a post back to the nearer end of the bay.
local function cutBlock(block: BasePart, bay: BasePart)
	local axis = bay.CFrame.ZVector
	local depth = bay.CFrame.XVector
	local at = block.Position - bay.Position
	local halfBay = bay.Size.Z / 2 + POST_GAP
	local half = halfAlong(block, axis)
	local z = at:Dot(axis)
	if math.abs(at:Dot(depth)) > bay.Size.X / 2 + halfAlong(block, depth) + BAY_REACH or math.abs(z) - half >= halfBay then
		return
	end
	local side = if z >= 0 then 1 else -1
	local over = halfBay - (math.abs(z) - half)
	if block.Size.Z - over < POST_MIN then
		block:Destroy()
		return
	end
	-- posts stand square to a neighbour a few degrees off: their length is their Z
	local along = block.CFrame.ZVector
	block.Size -= V3(0, 0, over)
	block.CFrame += along * math.sign(along:Dot(axis)) * side * over / 2
end

-- The tall step is two plinths, one on the other: one stretched that far would
-- have courses twice as thick as the steps beside it.
local function dressStep(step: BasePart)
	local plinths = if step.Size.Y > PLINTH_MAX then 2 else 1
	local height = step.Size.Y / plinths
	for i = 1, plinths do
		local up = -step.Size.Y / 2 + height * (i - 0.5)
		ART.place(PASS, KIT, "Ledge_Return", step, {
			name = step.Name,
			at = step.CFrame * CFrame.new(0, up, 0),
			size = V3(step.Size.X, height, step.Size.Z),
		})
	end
end

local function run()
	local folder = ART.dressFolder(PASS)
	local island = ART.island()
	for _, exit in EXITS do
		local bay: BasePart
		for _, part in ART.greybox("Ridge_Segment") do
			if part:GetAttribute(ATTR_EXIT) == exit then
				bay = part
			end
		end
		assert(bay, "run greybox/gate_ridges.luau first: no ridge for " .. exit)
		local steps = {}
		for i = 2, 3 do
			table.insert(steps, island:FindFirstChild("Ledge_Return_" .. exit .. "_" .. i) :: BasePart)
		end
		assert(#steps == 2, "no steps for " .. exit)

		-- what an earlier pass stood on these parts
		for _, model in folder:GetChildren() do
			local ref = model:IsA("Model") and model.PrimaryPart
			local stepModel = false
			for _, step in steps do
				stepModel = stepModel or model:GetAttribute("ArtFor") == step.Name
			end
			local onBay = ref and model.Name:match("^Ridge_") and ((ref.Position - bay.Position) * V3(1, 0, 1)).Magnitude <= SAME_SPOT + bay.Size.X / 2
			if stepModel or onBay then
				model:Destroy()
			end
		end

		ART.place(PASS, KIT, "Ridge_Mass_Small", bay, { name = "Ridge_Gate_" .. exit })
		for _, step in steps do
			dressStep(step)
		end
		local cut = 0
		for _, model in folder:GetChildren() do
			if model.Name:match("^Post_") then
				for _, block in model:GetChildren() do
					local before = block.Size
					cutBlock(block, bay)
					if not block.Parent or block.Size ~= before then
						cut += 1
					end
				end
				if #model:GetChildren() == 0 then
					model:Destroy()
				end
			end
		end
		table.insert(report, string.format("%s: bay and two steps dressed, %d post blocks cut back", exit, cut))
	end
end

local recording = ChangeHistoryService:TryBeginRecording("Gym_GateRidges")
local ok, err = pcall(run)
if recording then
	ChangeHistoryService:FinishRecording(
		recording,
		if ok then Enum.FinishRecordingOperation.Commit else Enum.FinishRecordingOperation.Cancel
	)
end
assert(ok, err)
return "Gym_GateRidges\n" .. table.concat(report, "\n")
