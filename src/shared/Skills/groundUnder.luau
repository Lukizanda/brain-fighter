--!strict

----------------------------------------------------------------------
-- groundUnder
----------------------------------------------------------------------
-- The floor under `position`, looked for at most `probeStuds` down: solid, and
-- neither one of the given rigs nor a letter block. `position` itself when
-- nothing is there. Starts at `position`, so a roof overhead is never the
-- floor.
----------------------------------------------------------------------

local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Hittables = require(ReplicatedStorage.Shared.Skills.Hittables)
local LetterBlocks = require(ReplicatedStorage.Shared.LetterBlocks)

local function groundUnder(position: Vector3, rigs: { Hittables.Hittable }, probeStuds: number): Vector3
	local ignore: { Instance } = CollectionService:GetTagged(LetterBlocks.TAG)
	for _, h in rigs do
		table.insert(ignore, h.model)
	end
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = ignore
	params.IgnoreWater = true
	-- Trigger volumes float above the floor.
	params.RespectCanCollide = true
	local hit = workspace:Raycast(position, -Vector3.yAxis * probeStuds, params)
	return if hit then hit.Position else position
end

return groundUnder
