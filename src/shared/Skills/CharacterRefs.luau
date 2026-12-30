--!strict

----------------------------------------------------------------------
-- CharacterRefs
----------------------------------------------------------------------
-- The parts of a rig other code keeps asking for: the Humanoid behind a skill
-- target, the HumanoidRootPart of a model, and the moment a Humanoid is gone.
--
-- Requires nothing, so any layer that handles a rig can use it.
----------------------------------------------------------------------

local ROOT_NAME = "HumanoidRootPart"

local CharacterRefs = {}

-- The Humanoid behind a skill target, which is a Humanoid, a Model holding
-- one, or anything else a caller aimed at (nil for those).
function CharacterRefs.humanoidOf(target: any): Humanoid?
	if typeof(target) ~= "Instance" then
		return nil
	end
	local inst = target :: Instance
	if inst:IsA("Humanoid") then
		return inst
	end
	if inst:IsA("Model") then
		return inst:FindFirstChildOfClass("Humanoid")
	end
	return nil
end

-- The rig's HumanoidRootPart. nil for no model, for a rig without one (still
-- streaming in, or torn apart), and for a child of that name that is no part.
function CharacterRefs.rootOf(model: Instance?): BasePart?
	local root = model and model:FindFirstChild(ROOT_NAME)
	return if root and root:IsA("BasePart") then root else nil
end

-- Is this rig in the world and standing? False for nil and for a rig with no
-- Humanoid.
function CharacterRefs.isAlive(model: Instance?): boolean
	if not model or not model:IsDescendantOf(workspace) then
		return false
	end
	local humanoid = model:FindFirstChildOfClass("Humanoid")
	return humanoid ~= nil and humanoid.Health > 0
end

-- Calls `onGone` when `humanoid` dies or is destroyed. HealthChanged backs up
-- Died, which never fires on partial or synthetic rigs, so one death can call
-- it more than once: `onGone` must be idempotent, and it disconnects the
-- returned connections.
function CharacterRefs.onGone(humanoid: Humanoid, onGone: () -> ()): { RBXScriptConnection }
	return {
		humanoid.Died:Connect(onGone),
		humanoid.HealthChanged:Connect(function(health: number)
			if health <= 0 then
				onGone()
			end
		end),
		humanoid.Destroying:Connect(onGone),
	}
end

return CharacterRefs
