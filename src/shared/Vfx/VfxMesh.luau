--!strict
----------------------------------------------------------------------
-- VfxMesh — the modelled shapes effects draw, one part of each to clone.
----------------------------------------------------------------------
-- Built by tools/meshart/props/flame.py, blizzard.py and frost_shard.py. Model
-- assets: "Inferno Flames" 105180164117019, "Blizzard Storm" 97860996629793,
-- "Frost Nip Shard" 111330838655474.
-- Loading a mesh yields, and an effect cannot wait, so `load` runs once when
-- the client starts and `get` answers nil until a shape is ready.
--
-- CLIENT ONLY, like the effects.
----------------------------------------------------------------------

local AssetService      = game:GetService("AssetService")
local ContentProvider   = game:GetService("ContentProvider")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Logger = require(ReplicatedStorage.Shared.Core.Logger)

local log = Logger.new("VfxMesh")

export type Name =
	"lick" | "fork" | "blaze"
	| "cloud" | "wind" | "snowflake" | "icicle" | "crystal"
	| "frostShard"

-- Flames stand about 10 studs tall, foot down. lick: one tall tongue and a
-- small one. fork: three in a fan. blaze: five, standing round.
-- cloud: a hurricane seen from any side, 20 across. wind: a ribbon winding up
-- a cone. icicle and crystal: clusters, points up.
-- frostShard: one jagged blade with a small spur, point up.
local MESHES: { [Name]: string } = {
	lick      = "rbxassetid://75789924419979",
	fork      = "rbxassetid://87290436550331",
	blaze     = "rbxassetid://77184033833845",
	cloud     = "rbxassetid://97550936708984",
	wind      = "rbxassetid://115601840135332",
	snowflake = "rbxassetid://124639881798574",
	icicle    = "rbxassetid://134708381607472",
	crystal   = "rbxassetid://88788076158060",
	frostShard = "rbxassetid://124646353555961",
}

local VfxMesh = {}

-- Yellow foot to red tip, for the three flames. Painted by
-- tools/meshart/texture_looks.py; asset "Inferno Flames - Colour Fade".
VfxMesh.FLAME_FADE = "rbxassetid://126752254528006"

local templates: { [string]: MeshPart } = {}
local loading = false

function VfxMesh.load()
	if loading then
		return
	end
	loading = true
	-- Or the first Inferno is drawn before its image arrives.
	task.spawn(function()
		ContentProvider:PreloadAsync({ VfxMesh.FLAME_FADE })
	end)
	for name, mesh in MESHES do
		task.spawn(function()
			local ok, result = pcall(function()
				return AssetService:CreateMeshPartAsync(Content.fromUri(mesh), {
					CollisionFidelity = Enum.CollisionFidelity.Box,
				})
			end)
			if ok then
				templates[name] = result
			else
				log:warn(string.format("%s did not load: %s", name, tostring(result)))
			end
		end)
	end
end

-- The part to clone, at its modelled size.
function VfxMesh.get(name: Name): MeshPart?
	return templates[name]
end

return VfxMesh
