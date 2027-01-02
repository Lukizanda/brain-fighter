--!strict
----------------------------------------------------------------------
-- FlameMesh — the modelled flames, by way of VfxMesh.
----------------------------------------------------------------------
-- CLIENT ONLY. `load` once when the client starts; `get` answers nil until a
-- flame is ready. VfxMesh holds the ids, with every other modelled shape.
----------------------------------------------------------------------

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local VfxMesh  = require(ReplicatedStorage.Shared.Vfx.VfxMesh)
local VfxTypes = require(ReplicatedStorage.Shared.Vfx.VfxTypes)

local FlameMesh = {}

function FlameMesh.load()
	VfxMesh.load()
end

-- The part to clone, at its modelled size: about 10 studs tall, foot down.
function FlameMesh.get(name: VfxTypes.FlameName): MeshPart?
	return VfxMesh.get(name)
end

return FlameMesh
