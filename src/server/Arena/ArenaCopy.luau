--!strict

----------------------------------------------------------------------
-- ArenaCopy
----------------------------------------------------------------------
-- Copies a big arena template into the world, and takes a copy away again, a
-- piece at a time: the boss island is about 4,000 instances, and cloning it in
-- one go stops the server for several frames.
--
-- A piece is anything that is not a Folder, with all it holds; Folders are
-- remade empty and filled. Clone keeps a link (a weld's Part1) only when both
-- ends are cloned together, so a template linked across pieces cannot be split:
-- ask `canSplit` first.
----------------------------------------------------------------------

local CollectionService = game:GetService("CollectionService")

local ArenaTemplate = require(script.Parent.ArenaTemplate)

-- The properties that point at another instance, by class.
local LINKS: { [string]: { string } } = {
	JointInstance = { "Part0", "Part1" },
	WeldConstraint = { "Part0", "Part1" },
	NoCollisionConstraint = { "Part0", "Part1" },
	Constraint = { "Attachment0", "Attachment1" },
	Beam = { "Attachment0", "Attachment1" },
	Trail = { "Attachment0", "Attachment1" },
	ObjectValue = { "Value" },
}

type Piece = { source: Instance, parent: Instance }

local ArenaCopy = {}

-- The piece of `template` that `instance` is in; nil for a Folder or the root.
local function pieceOf(template: Instance, instance: Instance): Instance?
	local piece: Instance? = nil
	local at: Instance? = instance
	while at and at ~= template do
		if not at:IsA("Folder") then
			piece = at
		end
		at = at.Parent
	end
	return piece
end

-- False, and the instance at fault, when something links two pieces.
function ArenaCopy.canSplit(template: Model): (boolean, string?)
	if template.PrimaryPart then
		return false, "the root has a PrimaryPart"
	end
	for _, instance in template:GetDescendants() do
		for className, properties in LINKS do
			if not instance:IsA(className) then
				continue
			end
			for _, property in properties do
				local target = (instance :: any)[property] :: Instance?
				if target and target:IsDescendantOf(template)
					and pieceOf(template, target) ~= pieceOf(template, instance)
				then
					return false, instance:GetFullName()
				end
			end
		end
	end
	return true, nil
end

local function copyIdentity(from: Instance, to: Instance)
	to.Name = from.Name
	for name, value in from:GetAttributes() do
		to:SetAttribute(name, value)
	end
	for _, tag in CollectionService:GetTags(from) do
		CollectionService:AddTag(to, tag)
	end
end

-- The template's root with nothing in it yet.
function ArenaCopy.shell(template: Model): Model
	local root = Instance.new("Model")
	copyIdentity(template, root)
	root.WorldPivot = template:GetPivot()
	return root
end

local function listPieces(source: Instance, parent: Instance, own: { Piece }, inFolders: { Piece }, depth: number)
	for _, child in source:GetChildren() do
		if child:IsA("Folder") then
			local folder = Instance.new("Folder")
			copyIdentity(child, folder)
			folder.Parent = parent
			listPieces(child, folder, own, inFolders, depth + 1)
		else
			table.insert(if depth == 0 then own else inFolders, { source = child, parent = parent })
		end
	end
end

-- Fills a shell with the template's pieces, stamped and moved by `offset`.
-- What lies directly under the root (pads, walls, letter volumes) goes into the
-- world together, because its listeners look for one another; what is in
-- Folders (the art) follows. `pace` is called between pieces and may yield or
-- throw.
function ArenaCopy.fill(template: Model, root: Model, arenaId: string, offset: Vector3, home: Instance, pace: () -> ())
	local own: { Piece } = {}
	local inFolders: { Piece } = {}
	listPieces(template, root, own, inFolders, 0)
	ArenaTemplate.stamp(root, arenaId)
	root.WorldPivot += offset

	local function add(piece: Piece)
		local copy = piece.source:Clone() :: Instance?
		if copy then
			ArenaTemplate.stamp(copy, arenaId)
			if copy:IsA("PVInstance") then
				copy:PivotTo(copy:GetPivot() + offset)
			end
			copy.Parent = piece.parent
		end
		pace()
	end

	for _, piece in own do
		add(piece)
	end
	root.Parent = home
	pace()
	for _, piece in inFolders do
		add(piece)
	end
end

-- Destroys a copy piece by piece.
function ArenaCopy.remove(root: Model, pace: () -> ())
	local function empty(parent: Instance)
		for _, child in parent:GetChildren() do
			if child:IsA("Folder") then
				empty(child)
			else
				child:Destroy()
				pace()
			end
		end
	end
	empty(root)
	root:Destroy()
end

return ArenaCopy
