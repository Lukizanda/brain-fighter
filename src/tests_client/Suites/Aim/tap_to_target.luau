--!strict

----------------------------------------------------------------------
-- tap_to_target — what a tap means in a duel with a rival's plant
----------------------------------------------------------------------
-- A stage built on this client only, high over everything: a rival, their
-- plant and a letter block, looked at by the real camera. The player's arena
-- is this stage's while it runs.
--
-- NOT covered: the touch itself, which TapInput owns, and a real rival.
----------------------------------------------------------------------

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Arena = require(ReplicatedStorage.Shared.GameMode.Arena)
local HealthConstants = require(ReplicatedStorage.Shared.Health.HealthConstants)
local LetterBlocks = require(ReplicatedStorage.Shared.LetterBlocks)
local C = require(ReplicatedStorage.Shared.Vfx.PootuniaConstants)

local ARENA = "TapToTarget"
local ORIGIN = Vector3.new(400, 1200, 400)
local EYE = ORIGIN + Vector3.new(0, 10, -35)
local PLANT_AT = ORIGIN
local RIVAL_AT = ORIGIN + Vector3.new(25, 3, 0)
local ROOT_SIZE = Vector3.new(2, 2, 1)
-- In front of the plant, from the camera's side.
local LETTER_AT = PLANT_AT + Vector3.new(0, 4, -5)
local BESIDE_PLANT = Vector3.new(-3.5, 4, 0)
local NOWHERE = Vector3.new(-25, 4, 0)
local WALL_SIZE = Vector3.new(12, 30, 1)
local WALL_AT = PLANT_AT + Vector3.new(0, 5, -8)
-- Keeps the player, somewhere far below, from seeing the stage.
local FLOOR_SIZE = Vector3.new(120, 1, 120)
local OTHER_OWNER = -5
local FRAMES_SEC = 0.2

return {
	name = "tap_to_target",

	run = function(_ctx: any)
		local player = Players.LocalPlayer
		local client = player:WaitForChild("PlayerScripts"):WaitForChild("Client")
		local TargetAim = require(client:WaitForChild("TargetAim") :: ModuleScript) :: any
		local TargetChoice = require(client:WaitForChild("TargetChoice") :: ModuleScript) :: any
		local character = player.Character or player.CharacterAdded:Wait()
		local camera = workspace.CurrentCamera :: Camera
		local arenaBefore = player:GetAttribute(Arena.ID_ATTRIBUTE)
		local cameraBefore = camera.CFrame
		local made: { Instance } = {}

		local function keep(instance: Instance)
			instance.Parent = workspace
			table.insert(made, instance)
		end
		local function part(name: string, size: Vector3, at: Vector3): Part
			local new = Instance.new("Part")
			new.Name = name
			new.Anchored = true
			new.CanCollide = false
			new.Size = size
			new.Position = at
			return new
		end
		local function body(name: string, rootAt: Vector3): Model
			local model = Instance.new("Model")
			model.Name = name
			model:SetAttribute(Arena.ID_ATTRIBUTE, ARENA)
			Instance.new("Humanoid").Parent = model
			local root = part("HumanoidRootPart", ROOT_SIZE, rootAt)
			root.Parent = model
			model.PrimaryPart = root
			return model
		end
		local function plantBy(ownerId: number): Model
			local model = body("TapPlant", PLANT_AT + Vector3.yAxis * C.BODY_SIZE.Y / 2)
			local marker = part(C.MARKER_NAME, Vector3.one, PLANT_AT)
			marker.Transparency = 1
			marker:SetAttribute(C.Attribute.OWNER_ID, ownerId)
			marker.Parent = model
			CollectionService:AddTag(marker, C.TAG)
			return model
		end

		local function scenario()
			local slot = Instance.new("Model")
			slot:SetAttribute(Arena.ID_ATTRIBUTE, ARENA)
			slot:SetAttribute(Arena.MODE_ATTRIBUTE, "PvPDuel")
			CollectionService:AddTag(slot, Arena.SLOT_TAG)
			keep(slot)
			local floor = part("TapFloor", FLOOR_SIZE, PLANT_AT - Vector3.yAxis)
			floor.CanCollide = true
			keep(floor)
			local rival = body("TapRival", RIVAL_AT)
			CollectionService:AddTag(rival, HealthConstants.DAMAGEABLE_TAG)
			keep(rival)
			player:SetAttribute(Arena.ID_ATTRIBUTE, ARENA)

			-- A tap where `at` is on screen: the letter and the target it picks.
			local function tap(at: Vector3): (Model?, Model?)
				task.wait(FRAMES_SEC)
				-- Straight away: the camera is the game's again next frame.
				camera.CFrame = CFrame.lookAt(EYE, PLANT_AT + Vector3.yAxis * 4)
				local screen = camera:WorldToViewportPoint(at)
				local aim, target = TargetAim.pick(camera, character, Vector2.new(screen.X, screen.Y), nil)
				return aim and aim.block, target
			end

			local letter, target = tap(RIVAL_AT)
			assert(not letter and not target, "with no plant standing there is nothing to pick")

			local own = plantBy(player.UserId)
			keep(own)
			letter, target = tap(PLANT_AT + Vector3.yAxis)
			assert(not target, "the player's own plant was picked")
			own:Destroy()

			local plant = plantBy(OTHER_OWNER)
			keep(plant)
			letter, target = tap(PLANT_AT + Vector3.yAxis)
			assert(target == plant, "a tap on the plant picked " .. tostring(target))
			letter, target = tap(PLANT_AT + BESIDE_PLANT)
			assert(target == plant, "a tap beside the plant picked " .. tostring(target))
			letter, target = tap(RIVAL_AT)
			assert(target == rival, "a tap on the rival picked " .. tostring(target))
			letter, target = tap(PLANT_AT + NOWHERE)
			assert(not target, "a tap on nothing picked " .. tostring(target))

			local block = LetterBlocks.spawn("A", "red", CFrame.new(LETTER_AT), workspace)
			table.insert(made, block)
			letter, target = tap(LETTER_AT)
			assert(letter == block and not target, "the letter in front of the plant lost to " .. tostring(target))
			block:Destroy()

			local wall = part("TapWall", WALL_SIZE, WALL_AT)
			wall.CanCollide = true
			keep(wall)
			letter, target = tap(PLANT_AT + Vector3.yAxis)
			assert(not target, "a plant nobody can see was picked")
			wall:Destroy()

			assert(TargetChoice.current() == nil, "something is chosen before any tap")
			TargetChoice.choose(plant)
			assert(TargetChoice.current() == plant, "the tapped plant is not the target")
			TargetChoice.choose(rival)
			assert(TargetChoice.current() == nil, "tapping the rival did not switch back")
			TargetChoice.choose(plant)
			plant:Destroy()
			task.wait(FRAMES_SEC)
			assert(TargetChoice.current() == nil, "a plant that is gone is still the target")
		end

		local ok, problem = pcall(scenario :: () -> any)
		for _, instance in made do
			instance:Destroy()
		end
		player:SetAttribute(Arena.ID_ATTRIBUTE, arenaBefore)
		camera.CFrame = cameraBefore
		assert(ok, problem)
	end,
}
