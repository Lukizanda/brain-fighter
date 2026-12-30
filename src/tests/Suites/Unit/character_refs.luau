--!strict

----------------------------------------------------------------------
-- character_refs — finding a rig's Humanoid and root part
----------------------------------------------------------------------
-- On a stand-in Model that is never parented, so nothing in the game sees it.
----------------------------------------------------------------------

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local CharacterRefs = require(ReplicatedStorage.Shared.Skills.CharacterRefs)

local ROOT_NAME = "HumanoidRootPart"
local SIGNAL_SETTLE_SEC = 0.1

type Ctx = { refsModel: Model?, refsConnections: { RBXScriptConnection }, refsGone: number }

return {
	name = "character_refs",

	setup = function(ctx: Ctx)
		ctx.refsModel = Instance.new("Model")
		ctx.refsConnections = {}
		ctx.refsGone = 0
	end,

	verify = function(ctx: Ctx): (boolean, string?)
		local model = ctx.refsModel :: Model
		if CharacterRefs.humanoidOf(model) ~= nil or CharacterRefs.rootOf(model) ~= nil then
			return false, "found a Humanoid or a root in an empty model"
		end
		if CharacterRefs.humanoidOf(nil) ~= nil or CharacterRefs.humanoidOf(Vector3.zero) ~= nil then
			return false, "found a Humanoid behind something that is no Instance"
		end
		if CharacterRefs.rootOf(nil) ~= nil then
			return false, "found a root on no model"
		end

		local impostor = Instance.new("Folder")
		impostor.Name = ROOT_NAME
		impostor.Parent = model
		if CharacterRefs.rootOf(model) ~= nil then
			return false, "took a Folder for the root part"
		end
		impostor:Destroy()

		local humanoid = Instance.new("Humanoid")
		humanoid.Parent = model
		local root = Instance.new("Part")
		root.Name = ROOT_NAME
		root.Parent = model
		if CharacterRefs.humanoidOf(model) ~= humanoid or CharacterRefs.humanoidOf(humanoid) ~= humanoid then
			return false, "a rig and its Humanoid do not both lead to the Humanoid"
		end
		if CharacterRefs.humanoidOf(root) ~= nil then
			return false, "found a Humanoid behind a bare part"
		end
		if CharacterRefs.rootOf(model) ~= root then
			return false, "did not find the root part"
		end

		ctx.refsConnections = CharacterRefs.onGone(humanoid, function()
			ctx.refsGone += 1
		end)
		task.wait(SIGNAL_SETTLE_SEC)
		if ctx.refsGone > 0 then
			return false, "onGone fired for a living Humanoid"
		end
		humanoid:Destroy()
		task.wait(SIGNAL_SETTLE_SEC)
		if ctx.refsGone == 0 then
			return false, "onGone did not fire for a destroyed Humanoid"
		end
		return true, nil
	end,

	teardown = function(ctx: Ctx)
		for _, connection in ctx.refsConnections do
			connection:Disconnect()
		end
		if ctx.refsModel then
			ctx.refsModel:Destroy()
		end
	end,
}
