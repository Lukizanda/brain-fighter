----------------------------------------------------------------------
-- Loose props: the cones and dumbbells players can kick and spells can throw.
-- Run it last, after any file that rebuilds the lobby furniture or the island's
-- floor scatter. Running it again changes nothing.
--
-- Groups each prop's parts into a Model of its own with the tag the client's
-- LooseProps looks for. The stacked cones stay scenery: they share a collision
-- box. Parts stay anchored and do not collide; the client makes the body.
----------------------------------------------------------------------
local CollectionService = game:GetService("CollectionService")

-- As in src/client/Arena/LoosePropConstants.
local TAG = "LooseProp"
local HEFT_ATTRIBUTE = "PropHeft"

local KINDS = {
	{ name = "LooseCone", prefix = "Cone_", core = "Cone_GymCone", heft = 1 },
	{ name = "LooseDumbbell", prefix = "Bell", core = "BellGrip", heft = 2.5 },
}
-- A part belongs to the core nearest it, and no further off than this.
local PIECE_REACH = 1.6
-- Cones whose middles are this near, seen from above, are one stack.
local STACK_REACH = 0.5

local FLAT = Vector3.new(1, 0, 1)

local function holders(): { Instance }
	local list = {}
	for _, child in workspace.LobbyArt.Lobby_Furniture:GetChildren() do
		if child.Name:match("^BayCones") or child.Name == "ConeStacks" then
			table.insert(list, child)
		end
	end
	for _, child in workspace.IslandReviewArt.Gym_SetPieces:GetChildren() do
		if child.Name:match("^Scatter_") then
			table.insert(list, child)
		end
	end
	return list
end

local function isStacked(core: BasePart, cores: { BasePart }): boolean
	for _, other in cores do
		if other ~= core and ((other.Position - core.Position) * FLAT).Magnitude < STACK_REACH then
			return true
		end
	end
	return false
end

local counts = {}
for _, holder in holders() do
	for _, kind in KINDS do
		local cores, parts = {}, {}
		for _, part in holder:GetChildren() do
			if part:IsA("BasePart") and part.Name:sub(1, #kind.prefix) == kind.prefix then
				table.insert(parts, part)
				if part.Name == kind.core then
					table.insert(cores, part)
				end
			end
		end
		local models = {}
		for _, core in cores do
			if not isStacked(core, cores) then
				local model = Instance.new("Model")
				model.Name = kind.name
				-- Its parts reach a client together.
				model.ModelStreamingMode = Enum.ModelStreamingMode.Atomic
				model:SetAttribute(HEFT_ATTRIBUTE, kind.heft)
				models[core] = model
			end
		end
		for _, part in parts do
			local nearest, gap = nil, PIECE_REACH
			for _, core in cores do
				local distance = (core.Position - part.Position).Magnitude
				if distance < gap then
					nearest, gap = core, distance
				end
			end
			local model = nearest and models[nearest]
			if model then
				-- A box would leave a fallen cone's tip in the air.
				if part:IsA("MeshPart") then
					part.CollisionFidelity = Enum.CollisionFidelity.Hull
				end
				part.Parent = model
			end
		end
		for core, model in models do
			model.PrimaryPart = core
			model.Parent = holder
			CollectionService:AddTag(model, TAG)
			counts[kind.name] = (counts[kind.name] or 0) + 1
		end
	end
end

local made = {}
for name, count in counts do
	table.insert(made, name .. " " .. count)
end
return string.format("made: %s; loose props in the world: %d", table.concat(made, ", "), #CollectionService:GetTagged(TAG))
