--!strict

----------------------------------------------------------------------
-- CutsceneStage
----------------------------------------------------------------------
-- The screen while a cutscene has it, for the boss's opening (BossIntro) and
-- its death (BossDeathScene): the HUD away, the camera out of Roblox's hands,
-- one step a frame, and all of it given back on every way out.
--
-- One scene at a time; a new one ends the one before. A step that throws ends
-- its scene, so an error can never leave a player without their camera.
--
-- While a scene runs its step is the one writer of the camera: `Scriptable`
-- stands Roblox's camera scripts (and CameraController) down, and they go on
-- from the view it leaves.
----------------------------------------------------------------------

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local HudGate = require(ReplicatedStorage.Shared.Hud.HudGate)
local HudLayoutManager = require(ReplicatedStorage.Shared.Hud.HudLayoutManager)
local Logger = require(ReplicatedStorage.Shared.Core.Logger)

local CutsceneSkip = require(script.Parent.CutsceneSkip)

local log = Logger.new("CutsceneStage")

local RENDER_STEP_NAME = "CutsceneCamera"
-- After Roblox's camera step, so nothing draws over it this frame.
local RENDER_PRIORITY = Enum.RenderPriority.Camera.Value + 2
-- Kept this far off anything solid between the camera and what it looks at.
local WALL_MARGIN_STUDS = 1
-- How far behind the player a scene ends when their own zoom is not known.
local RETURN_DISTANCE_STUDS = 13

export type Scene = {
	step: () -> (),
	-- The scene's own clean-up. It must end in `release`.
	stop: () -> (),
	-- Absent: it cannot be skipped.
	skip: CutsceneSkip.Skip?,
}

local CutsceneStage = {}

local player = Players.LocalPlayer
local current: Scene? = nil

local beganEvent = Instance.new("BindableEvent")
-- A scene has taken the screen.
CutsceneStage.began = beganEvent.Event

-- HudGate hides the elements with a ScreenGui of their own; the rest share one,
-- which nothing else switches.
local function setHudShown(shown: boolean)
	HudGate.setCutscene(not shown)
	HudLayoutManager:getScreenGui().Enabled = shown
end

function CutsceneStage.release(scene: Scene)
	if current ~= scene then
		return
	end
	current = nil
	RunService:UnbindFromRenderStep(RENDER_STEP_NAME)
	CutsceneSkip.withdraw()
	setHudShown(true)
	local camera = workspace.CurrentCamera
	if camera then
		-- A character that spawned during the scene is not followed on its own:
		-- Roblox only moves the subject while the camera is its own, and would
		-- go on watching the dead one (seen 2027-01-01).
		local humanoid = player.Character and player.Character:FindFirstChildOfClass("Humanoid")
		if humanoid then
			camera.CameraSubject = humanoid
		end
		camera.CameraType = Enum.CameraType.Custom
	end
end

-- Ends `scene` even if its own clean-up throws.
local function finish(scene: Scene)
	local ok, err = pcall(scene.stop :: any)
	if not ok then
		log:error("A cutscene failed to clean up: " .. tostring(err))
	end
	CutsceneStage.release(scene)
end

function CutsceneStage.begin(scene: Scene)
	if current then
		finish(current)
	end
	current = scene
	beganEvent:Fire()
	setHudShown(false)
	CutsceneSkip.offer(scene.skip)
	RunService:BindToRenderStep(RENDER_STEP_NAME, RENDER_PRIORITY, function()
		local ok, err = pcall(scene.step :: any)
		if not ok then
			log:error("A cutscene failed and was ended: " .. tostring(err))
			finish(scene)
		elseif current == scene then
			CutsceneSkip.update()
		end
	end)
end

function CutsceneStage.show(view: CFrame)
	local camera = workspace.CurrentCamera
	if camera then
		camera.CameraType = Enum.CameraType.Scriptable
		camera.CFrame = view
	end
end

-- ---------------------------------------------------------------
-- Camera maths
-- ---------------------------------------------------------------

function CutsceneStage.ease(k: number): number
	return k * k * (3 - 2 * k)
end

-- How far the player's own camera is from them.
function CutsceneStage.playerZoom(): number
	local camera = workspace.CurrentCamera
	local zoom = if camera then (camera.CFrame.Position - camera.Focus.Position).Magnitude else 0
	return if zoom > 1 and zoom < player.CameraMaxZoomDistance then zoom else RETURN_DISTANCE_STUDS
end

-- Behind the player, looking along `direction`: where their own camera goes on
-- from.
function CutsceneStage.behindPlayer(root: BasePart, direction: Vector3, zoom: number): CFrame
	local head = root.Parent and root.Parent:FindFirstChild("Head")
	local focus = if head and head:IsA("BasePart") then head.Position else root.Position
	return CFrame.lookAlong(focus - direction.Unit * zoom, direction)
end

-- How a ray sees only the arena: past the boss, the players and anything else
-- that does not collide.
function CutsceneStage.arenaParams(boss: Model?): RaycastParams
	local ignore: { Instance } = {}
	if boss then
		table.insert(ignore, boss)
	end
	for _, other in Players:GetPlayers() do
		if other.Character then
			table.insert(ignore, other.Character)
		end
	end
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = ignore
	params.RespectCanCollide = true
	return params
end

-- `view` brought in until nothing solid is between it and `target`.
function CutsceneStage.clearOfWalls(view: CFrame, target: Vector3, params: RaycastParams): CFrame
	local offset = view.Position - target
	local hit = workspace:Raycast(target, offset, params)
	if not hit then
		return view
	end
	local distance = math.max(hit.Distance - WALL_MARGIN_STUDS, 0)
	return view.Rotation + (target + offset.Unit * distance)
end

return CutsceneStage
