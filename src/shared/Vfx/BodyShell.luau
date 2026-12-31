--!strict

----------------------------------------------------------------------
-- BodyShell
----------------------------------------------------------------------
-- A rig whose body is drawn by a Model outside it.
--
-- The engine draws everything under a Humanoid as one batch and rebuilds
-- the whole batch when a mesh in it changes size (5 ms a frame on the
-- Brain, wiki/design/performance-plan.md). A rig that scales its meshes
-- therefore keeps them in a shell: a client-only Model with no Humanoid,
-- welded to the rig, whose copies stand in for the parts hidden here.
--
-- Anything that looks for a rig's visible parts asks `partsOf`, not
-- `GetDescendants`, or it misses the shell. Client only.
----------------------------------------------------------------------

local LINK_NAME = "BodyShell"
local REPLACED_ATTRIBUTE = "DrawnByShell"
local HIDDEN = 1
local SHOWN = 0

local BodyShell = {}

-- Says that `shell` draws `rig` in place of its `replaced` parts, and hides
-- those. Returns the link; hand it to `detach`.
function BodyShell.attach(rig: Model, shell: Model, replaced: { BasePart }): ObjectValue
	for _, part in replaced do
		part:SetAttribute(REPLACED_ATTRIBUTE, true)
		part.LocalTransparencyModifier = HIDDEN
	end
	local link = Instance.new("ObjectValue")
	link.Name = LINK_NAME
	link.Value = shell
	link.Parent = rig
	return link
end

-- Shows the rig's own parts again. The caller destroys the shell.
function BodyShell.detach(link: ObjectValue, replaced: { BasePart })
	link:Destroy()
	for _, part in replaced do
		part:SetAttribute(REPLACED_ATTRIBUTE, nil)
		part.LocalTransparencyModifier = SHOWN
	end
end

-- Every part that draws `rig`: its own, less those a shell stands in for,
-- plus the shell's.
function BodyShell.partsOf(rig: Instance): { BasePart }
	local parts: { BasePart } = {}
	local function collect(from: Instance)
		for _, descendant in from:GetDescendants() do
			if descendant:IsA("BasePart") and not descendant:GetAttribute(REPLACED_ATTRIBUTE) then
				table.insert(parts, descendant)
			end
		end
	end
	collect(rig)
	local link = rig:FindFirstChild(LINK_NAME)
	if link and link:IsA("ObjectValue") and link.Value then
		collect(link.Value)
	end
	return parts
end

return BodyShell
