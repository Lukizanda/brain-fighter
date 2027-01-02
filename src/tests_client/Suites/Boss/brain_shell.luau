--!strict

----------------------------------------------------------------------
-- brain_shell — the Brain is drawn outside its Humanoid
----------------------------------------------------------------------
-- Scaling a mesh under a Humanoid makes the engine rebuild the whole rig,
-- every frame for a breathing brain (wiki/design/performance-plan.md). This
-- holds what keeps that from coming back: nothing the puppet scales sits
-- under the boss, and the ice and fire still find the drawn body.
--
-- The stage has no boss tag, so the live BossPuppet leaves it alone.
-- NOT covered: the look, and the frame cost itself.
----------------------------------------------------------------------

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local BrainBody = require(ReplicatedStorage.Shared.Boss.BrainBody)
local BodyShell = require(ReplicatedStorage.Shared.Vfx.BodyShell)

local AT = CFrame.new(400, 1400, 400)
local BODY_COLOR = Color3.fromRGB(214, 48, 40)
local NEXT_COLOR = Color3.fromRGB(20, 90, 200)
local HIDDEN = 1
local SETTLE_SEC = 0.2
-- The groove floor and two sets of folds.
local MESHES_PER_LOBE = 3
local SQUASH = Vector3.new(1.2, 0.7, 1.2)

return {
	name = "brain_shell",

	setup = function(ctx: any)
		local scripts = Players.LocalPlayer:WaitForChild("PlayerScripts")
		local vfx = scripts:WaitForChild("Client"):WaitForChild("Vfx")
		ctx.BrainDress = require(vfx:WaitForChild("BrainDress") :: ModuleScript) :: any

		local boss = Instance.new("Model")
		boss.Name = "BrainShellTest"
		local root = Instance.new("Part")
		root.Name = "HumanoidRootPart"
		root.Anchored = true
		root.CFrame = AT
		root.Parent = boss
		Instance.new("Humanoid").Parent = boss
		boss.Parent = workspace
		ctx.boss = boss
		BrainBody.build(boss, root, BODY_COLOR)
	end,

	run = function(ctx: any)
		local boss: Model = ctx.boss
		local dress = ctx.BrainDress.build(boss)
		assert(dress, "the brain was not dressed")
		ctx.dress = dress

		assert(dress.shell:IsDescendantOf(workspace), "the shell is not in the world")
		assert(not dress.shell:IsDescendantOf(boss), "the shell is under the Humanoid")
		assert(#dress.lobeMeshes == #BrainBody.LOBE_PARTS * MESHES_PER_LOBE, "a lobe is missing a mesh")
		for _, entry in dress.lobeMeshes do
			assert(not entry.mesh:IsDescendantOf(boss), "a lobe mesh the puppet scales is under the Humanoid")
		end

		-- A squash moves each mesh with its lobe, and rest puts it back.
		ctx.BrainDress.scaleLobes(dress, SQUASH)
		for _, entry in dress.lobeMeshes do
			local middle = entry.offset + entry.mesh.Offset
			assert(entry.mesh.Scale == SQUASH and middle:FuzzyEq(entry.offset * SQUASH), "a mesh left its lobe in a squash")
		end
		ctx.BrainDress.scaleLobes(dress, Vector3.one)
		for _, entry in dress.lobeMeshes do
			assert(entry.mesh.Offset == Vector3.zero, "a mesh did not come back to rest")
		end

		-- Asleep, a lid stands in front of each eye; awake, none is seen.
		assert(#dress.lids == 2, "the brain has no eyelids")
		for _, shut in { 1, 0 } do
			ctx.BrainDress.setEyesShut(dress, shut)
			for _, lid in dress.lids do
				assert(lid.parts[1].Transparency == 1 - shut, "a lid is wrong at " .. shut .. " shut")
			end
		end

		local drawn: { [BasePart]: boolean } = {}
		for _, part in BodyShell.partsOf(boss) do
			drawn[part] = true
		end
		for _, part: BasePart in dress.replaced do
			assert(part.LocalTransparencyModifier == HIDDEN, part.Name .. " is drawn twice")
			assert(not drawn[part], part.Name .. " counts as drawn while it is hidden")
		end
		for _, name in BrainBody.LOBE_PARTS do
			local lobe = dress.shell:FindFirstChild(name)
			assert(lobe and drawn[lobe], "ice and fire cannot find " .. name)
		end

		BrainBody.recolor(boss, NEXT_COLOR)
		task.wait(SETTLE_SEC)
		local lobe = BrainBody.find(boss, BrainBody.Name.LeftLobe) :: BasePart
		local copy = dress.shell:FindFirstChild(BrainBody.Name.LeftLobe) :: BasePart
		assert(copy.Color == lobe.Color, "the drawn lobe did not follow the phase colour")
		ctx.BrainDress.paint(dress, NEXT_COLOR)
		for _, entry in dress.lobeMeshes do
			local tint = entry.mesh.VertexColor
			assert(entry.mesh.TextureId ~= "", "a lobe mesh has no shading")
			assert(tint.Z > tint.X, "a lobe mesh's shading did not take the new colour")
		end

		assert(ctx.BrainDress.isAttached(dress), "a whole skeleton reads as gone")
		lobe.Parent = nil
		assert(not ctx.BrainDress.isAttached(dress), "a lobe streamed out unnoticed")
		lobe.Parent = BrainBody.find(boss, BrainBody.Name.Brain)

		ctx.BrainDress.destroy(dress)
		ctx.dress = nil
		assert(not dress.shell.Parent, "the shell outlived the dress")
		assert(lobe.LocalTransparencyModifier == 0, "the lobe stayed hidden")
		assert(#BodyShell.partsOf(boss) > 0, "the bare skeleton has no parts")
	end,

	teardown = function(ctx: any)
		if ctx.dress then
			ctx.BrainDress.destroy(ctx.dress)
		end
		if ctx.boss then
			ctx.boss:Destroy()
		end
	end,
}
