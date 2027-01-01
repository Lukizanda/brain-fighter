--!strict

----------------------------------------------------------------------
-- StartFacing
----------------------------------------------------------------------
-- Turns the camera, once, to face what the player came for: the opponent,
-- when the server puts them on their mark (`Arena.START_HOLD_ATTRIBUTE`), and
-- the letters, on arriving in a tutorial room (the way its spawn pad faces).
-- Without it they look whichever way they walked into the portal.
--
-- Roblox's camera scripts own `Camera.CFrame` and go on from the direction
-- they find in it, so this one write turns the view and is not undone. The
-- player can look around straight after.
----------------------------------------------------------------------

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Arena = require(ReplicatedStorage.Shared.GameMode.Arena)
local GameModeConstants = require(ReplicatedStorage.Shared.GameMode.GameModeConstants)
local Logger = require(ReplicatedStorage.Shared.Core.Logger)

local log = Logger.new("StartFacing")

local player = Players.LocalPlayer
local watching: RBXScriptConnection? = nil
-- The tutorial room already faced; nil outside one.
local facedRoom: string? = nil

local function turnTo(facing: Vector3)
	local camera = workspace.CurrentCamera
	if not camera then
		return
	end
	local level = facing * Vector3.new(1, 0, 1)
	if level.Magnitude == 0 then
		return
	end
	local direction = level.Unit - Vector3.yAxis * math.tan(math.rad(GameModeConstants.START_FACING_PITCH_DEG))
	camera.CFrame = CFrame.lookAlong(camera.CFrame.Position, direction)
end

local function face(character: Model)
	local facing = character:GetAttribute(Arena.START_HOLD_ATTRIBUTE)
	if typeof(facing) == "Vector3" then
		turnTo(facing)
		log:info("Facing the opponent")
	end
end

-- The arena attribute and the streamed-in pad arrive in either order.
local function faceRoom()
	local arenaId = player:GetAttribute(Arena.ID_ATTRIBUTE)
	if arenaId == facedRoom then
		return
	end
	facedRoom = nil
	for _, pad in CollectionService:GetTagged(Arena.SpawnTags.Tutorial) do
		if pad:IsA("BasePart") and type(arenaId) == "string" and Arena.idOf(pad) == arenaId then
			facedRoom = arenaId
			turnTo(pad.CFrame.LookVector)
			log:info("Facing the tutorial letters")
			return
		end
	end
end

local function watch(character: Model)
	if watching then
		watching:Disconnect()
	end
	watching = character:GetAttributeChangedSignal(Arena.START_HOLD_ATTRIBUTE):Connect(function()
		face(character)
	end)
	face(character)
end

player.CharacterAdded:Connect(watch)
if player.Character then
	watch(player.Character)
end

player:GetAttributeChangedSignal(Arena.ID_ATTRIBUTE):Connect(faceRoom)
CollectionService:GetInstanceAddedSignal(Arena.SpawnTags.Tutorial):Connect(faceRoom)
faceRoom()
