--!strict

----------------------------------------------------------------------
-- LineOfSight
----------------------------------------------------------------------
-- The one sight test for instant spells: the server's cast check and the
-- caster's prediction both call it, so they cannot disagree on the rule.
-- Pure: reads the world, writes nothing.
--
-- Rays run from the caster's Head to the target's Head, root, top and two
-- flanks (of its jointed body, as seen from the caster). One clear ray is
-- enough, so a target leaning out of cover, or a huge boss showing over a
-- low wall, is hittable.
--
-- Blocks: any visible, collidable part or terrain — cover, walls, floors,
-- breakable walls, and Stone Walls including the caster's own (as they stop
-- the caster's projectiles).
-- Does not block: any rig with a Humanoid (both ends and bystanders),
-- letter blocks, fully transparent parts (a player cannot be told "Blocked"
-- by something they cannot see) unless marked `BlocksSight`, which is how
-- a box hidden under art still counts as cover, parts that do not collide (effects, spawn
-- volumes, death zones) and water.
----------------------------------------------------------------------

local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local LetterBlocks = require(ReplicatedStorage.Shared.LetterBlocks)
local SkillConstants = require(ReplicatedStorage.Shared.Skills.SkillConstants)
local SpellRegistry = require(ReplicatedStorage.Shared.SpellRegistry)

local LineOfSight = {}

-- Only an instant spell aimed at an enemy needs sight. A projectile is
-- stopped by walls on its own; a self or placement spell has no target.
function LineOfSight.requiresSight(spec: SpellRegistry.Spec): boolean
	return spec.skill.delivery == "instant" and SpellRegistry.needsEnemyTarget(spec)
end

local function partPosition(model: Model, name: string): Vector3?
	local part = model:FindFirstChild(name)
	return if part and part:IsA("BasePart") then part.Position else nil
end

local function eyeOf(model: Model): Vector3
	local head = partPosition(model, "Head")
	if head then
		return head
	end
	local root = partPosition(model, "HumanoidRootPart") or model:GetPivot().Position
	return root + Vector3.new(0, SkillConstants.SIGHT_EYE_OFFSET_STUDS, 0)
end

-- The child's CFrame under `parent` at the joint's rest pose, or nil when
-- `joint` does not hang a part from `parent`.
local function restChild(joint: Instance, parent: BasePart, parentCFrame: CFrame): (BasePart?, CFrame?)
	local parentOffset: CFrame, childOffset: CFrame, child: Instance?
	if joint:IsA("Motor6D") then
		if joint.Part0 == parent then
			child, parentOffset, childOffset = joint.Part1, joint.C0, joint.C1
		elseif joint.Part1 == parent then
			child, parentOffset, childOffset = joint.Part0, joint.C1, joint.C0
		else
			return nil, nil
		end
	elseif joint:IsA("AnimationConstraint") then
		local a, b = joint.Attachment0, joint.Attachment1
		if not a or not b then
			return nil, nil
		end
		if a.Parent == parent then
			child, parentOffset, childOffset = b.Parent, a.CFrame, b.CFrame
		elseif b.Parent == parent then
			child, parentOffset, childOffset = a.Parent, b.CFrame, a.CFrame
		else
			return nil, nil
		end
	else
		return nil, nil
	end
	if not child or not child:IsA("BasePart") then
		return nil, nil
	end
	return child, parentCFrame * parentOffset * childOffset:Inverse()
end

-- World-aligned bounds of the rig's body: the root and every part hung from
-- it by animation joints, each at its rest pose.
--
-- Deliberately not "every visible part". The server and the caster's client
-- must measure the same body, and the client adds parts of its own under a
-- rig (slam shadow, ward plates) and poses it locally; neither makes an
-- animation joint or moves a joint's rest offsets.
local function bodyBounds(model: Model): (Vector3?, Vector3?)
	local root = model:FindFirstChild("HumanoidRootPart") or model.PrimaryPart
	if not root or not root:IsA("BasePart") then
		return nil, nil
	end
	local joints: { Instance } = {}
	for _, item in model:GetDescendants() do
		if item:IsA("Motor6D") or item:IsA("AnimationConstraint") then
			table.insert(joints, item)
		end
	end

	local low: Vector3? = nil
	local high: Vector3? = nil
	local placed: { [BasePart]: CFrame } = { [root] = root.CFrame }
	local queue: { BasePart } = { root }
	local index = 1
	while queue[index] do
		local part = queue[index]
		index += 1
		local cf, size = placed[part], part.Size
		local half = (cf.RightVector:Abs() * size.X
			+ cf.UpVector:Abs() * size.Y
			+ cf.LookVector:Abs() * size.Z) / 2
		local partLow, partHigh = cf.Position - half, cf.Position + half
		low = if low then low:Min(partLow) else partLow
		high = if high then high:Max(partHigh) else partHigh

		for _, joint in joints do
			local child, childCFrame = restChild(joint, part, cf)
			if child and childCFrame and not placed[child] then
				placed[child] = childCFrame
				table.insert(queue, child)
			end
		end
	end
	return low, high
end

local function samplePoints(origin: Vector3, target: Model): { Vector3 }
	local points: { Vector3 } = {
		partPosition(target, "Head") or target:GetPivot().Position,
		partPosition(target, "HumanoidRootPart") or target:GetPivot().Position,
	}
	local low, high = bodyBounds(target)
	if not low or not high then
		return points
	end
	local centre = (low + high) / 2
	local half = (high - low) / 2 * SkillConstants.SIGHT_BODY_INSET
	table.insert(points, centre + Vector3.new(0, half.Y, 0))

	local toward = Vector3.new(centre.X - origin.X, 0, centre.Z - origin.Z)
	if toward.Magnitude > 0 then
		local right = toward.Unit:Cross(Vector3.yAxis)
		local reach = math.abs(right.X) * half.X + math.abs(right.Z) * half.Z
		table.insert(points, centre + right * reach)
		table.insert(points, centre - right * reach)
	end
	return points
end

local function passesThrough(part: BasePart): boolean
	if part.Transparency >= 1 and part:GetAttribute(SkillConstants.BLOCKS_SIGHT_ATTRIBUTE) ~= true then
		return true
	end
	local model = part:FindFirstAncestorOfClass("Model")
	while model do
		if model:FindFirstChildOfClass("Humanoid") or CollectionService:HasTag(model, LetterBlocks.TAG) then
			return true
		end
		model = model:FindFirstAncestorOfClass("Model")
	end
	return CollectionService:HasTag(part, LetterBlocks.TAG)
end

local function isClear(origin: Vector3, point: Vector3, params: RaycastParams): boolean
	for _ = 1, SkillConstants.SIGHT_MAX_PASS_THROUGH do
		local hit = workspace:Raycast(origin, point - origin, params)
		if not hit then
			return true
		end
		local part = hit.Instance :: BasePart
		if part:IsA("Terrain") or not passesThrough(part) then
			return false
		end
		params:AddToFilter(part)
	end
	return false
end

local function sightParams(ignore: { Instance }): RaycastParams
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = ignore
	params.RespectCanCollide = true
	params.IgnoreWater = true
	return params
end

-- Is the line from `eye` to `point` clear, by the same rule as `canSee`?
function LineOfSight.canSeePoint(eye: Vector3, point: Vector3): boolean
	return isClear(eye, point, sightParams({}))
end

-- Can `caster` see `target`?
function LineOfSight.canSee(caster: Model, target: Model): boolean
	local params = sightParams({ caster, target })
	local origin = eyeOf(caster)
	for _, point in samplePoints(origin, target) do
		if isClear(origin, point, params) then
			return true
		end
	end
	return false
end

return LineOfSight
