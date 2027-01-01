--!strict

----------------------------------------------------------------------
-- DashController
----------------------------------------------------------------------
-- The dash (airborne) and roll (grounded) of one character. Client only:
-- DashManager, a LocalScript, is its one user, which is what lets `_playSound`
-- call `spawnEffect`.
----------------------------------------------------------------------

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")

local GameConfig = require(ReplicatedStorage.Shared.Core.GameConfig)
local Logger = require(ReplicatedStorage.Shared.Core.Logger)
local DashPath = require(ReplicatedStorage.Shared.Character.DashPath)
local Arena = require(ReplicatedStorage.Shared.GameMode.Arena)
local SkillConstants = require(ReplicatedStorage.Shared.Skills.SkillConstants)
local VfxConfig = require(ReplicatedStorage.Shared.Vfx.VfxConfig)
local spawnEffect = require(ReplicatedStorage.Shared.Vfx.spawnEffect)

local CFG = GameConfig.DASH

export type DashController = {
	enable: (self: DashController) -> (),
	disable: (self: DashController) -> (),
	destroy: (self: DashController) -> (),
	trigger: (self: DashController) -> (),
}

type DashControllerImpl = DashController & {
	_character: Model,
	_humanoid: Humanoid,
	_hrp: BasePart,
	_animator: Animator,
	_dashTrack: AnimationTrack?,
	_rollTrack: AnimationTrack?,
	_inputConn: RBXScriptConnection?,
	_floorConn: RBXScriptConnection?,
	_canDash: boolean,
	_lastRollTime: number,
	_enabled: boolean,
	_isGrounded: (self: DashControllerImpl) -> boolean,
	_canRoll: (self: DashControllerImpl) -> boolean,
	_loadAnimations: (self: DashControllerImpl) -> (),
	_playTrack: (self: DashControllerImpl, track: AnimationTrack?) -> (),
	_playSound: (self: DashControllerImpl, effectId: string) -> (),
	_playVFX: (self: DashControllerImpl) -> (),
	_applyLinearVelocity: (self: DashControllerImpl, speed: number, duration: number, decelerate: boolean) -> (),
	_performDash: (self: DashControllerImpl) -> (),
	_performRoll: (self: DashControllerImpl) -> (),
}

local DashController = {}
DashController.__index = DashController

local log = Logger.new("DashController")

local DASH_ANIM_FOLDER = "DashAnimations"
local DASH_EFFECT_ID = "dash"
local ROLL_EFFECT_ID = "roll"
local DASH_EFFECTS_FOLDER = "DashEffects"
-- The first push, before any frame has been timed.
local FIRST_STEP_SEC = 1 / 60

function DashController.new(character: Model): DashController
	local humanoid = character:WaitForChild("Humanoid") :: Humanoid
	local hrp = character:WaitForChild("HumanoidRootPart") :: BasePart
	local animator = humanoid:WaitForChild("Animator") :: Animator

	local self: DashControllerImpl = setmetatable({
		_character    = character,
		_humanoid     = humanoid,
		_hrp          = hrp,
		_animator     = animator,
		_dashTrack    = nil,
		_rollTrack    = nil,
		_inputConn    = nil,
		_floorConn    = nil,
		_canDash      = true,
		_lastRollTime = -math.huge,
		_enabled      = false,
	}, DashController) :: any

	return self
end

-- Returns true when the character is standing on something
function DashController._isGrounded(self: DashControllerImpl): boolean
	return (self._humanoid :: Humanoid).FloorMaterial ~= Enum.Material.Air
end

function DashController._canRoll(self: DashControllerImpl): boolean
	return os.clock() - self._lastRollTime >= CFG.ROLL_DURATION + CFG.ROLL_COOLDOWN
end

-- Load animations lazily (character Animator must exist)
function DashController._loadAnimations(self: DashControllerImpl)
	local animFolder = ReplicatedStorage.Shared:FindFirstChild(DASH_ANIM_FOLDER)
	if not animFolder then
		log:warn("DashAnimations folder not found in ReplicatedStorage.Shared")
		return
	end

	local dashAnim = animFolder:FindFirstChild("Dash") :: Animation?
	local rollAnim = animFolder:FindFirstChild("Roll") :: Animation?

	if dashAnim then
		local track = self._animator:LoadAnimation(dashAnim)
		track.Priority = Enum.AnimationPriority.Action
		self._dashTrack = track
	end
	if rollAnim then
		local track = self._animator:LoadAnimation(rollAnim)
		track.Priority = Enum.AnimationPriority.Action
		self._rollTrack = track
	end
end

function DashController._playTrack(self: DashControllerImpl, track: AnimationTrack?)
	if not track then return end
	track:Play(CFG.ANIM_FADE_TIME)
end

-- `effectId` is a sound-only VfxConfig.EFFECTS entry. Until 2026-11-28
-- these were Sound instances kept in the place file
-- (ReplicatedStorage.Shared.DashSounds), outside Rojo.
function DashController._playSound(self: DashControllerImpl, effectId: string)
	local effect = VfxConfig.EFFECTS[effectId]
	if not effect then return end
	spawnEffect(effect, self._hrp)
end

function DashController._playVFX(self: DashControllerImpl)
	local folder = ReplicatedStorage.Shared:FindFirstChild(DASH_EFFECTS_FOLDER)
	if not folder then return end
	local template = folder:FindFirstChild("DashParticles") :: BasePart?
	if not template then return end

	local clone = template:Clone()
	clone.CFrame = self._hrp.CFrame
	clone.Parent = workspace

	-- Weld to HRP so it follows the character
	local weld = Instance.new("WeldConstraint")
	weld.Part0 = self._hrp
	weld.Part1 = clone
	weld.Parent = clone

	task.delay(CFG.VFX_DURATION, function()
		if clone then clone:Destroy() end
	end)
end

-- Apply a velocity burst in the character's horizontal look direction.
-- A LinearVelocity in Plane mode drives world X and Z only, so gravity and
-- floor contact are unaffected; Vector mode would also hold Y and fight the
-- Humanoid. World-relative: an attachment's own axes sent the character up.
-- Every frame DashPath turns the push along any wall ahead of it.
function DashController._applyLinearVelocity(self: DashControllerImpl, speed: number, duration: number, decelerate: boolean)
	local hrp = self._hrp

	local look = hrp.CFrame.LookVector
	local forward = Vector3.new(look.X, 0, look.Z)
	if forward.Magnitude < CFG.MIN_LOOK_STUDS then
		forward = Vector3.new(0, 0, -1)
	else
		forward = forward.Unit
	end

	local attachment = Instance.new("Attachment")
	attachment.Name = "DashAttachment"
	attachment.Parent = hrp

	local drive = Instance.new("LinearVelocity")
	drive.Name = "DashVelocity"
	drive.Attachment0 = attachment
	drive.RelativeTo = Enum.ActuatorRelativeTo.World
	drive.VelocityConstraintMode = Enum.VelocityConstraintMode.Plane
	drive.PrimaryTangentAxis = Vector3.xAxis
	drive.SecondaryTangentAxis = Vector3.zAxis
	-- Unlimited: the default Humanoid brakes hard with no key held, and any
	-- smaller force loses to it.
	drive.MaxForce = math.huge

	local params = DashPath.paramsFor(self._character, hrp)
	local elapsed = 0
	local function push(dt: number)
		local now = speed
		if decelerate then
			now *= 1 - TweenService:GetValue(elapsed / duration, Enum.EasingStyle.Quart, Enum.EasingDirection.In)
		end
		local velocity = DashPath.clear(hrp.Position, forward * now, dt, params)
		drive.PlaneVelocity = Vector2.new(velocity.X, velocity.Z)
	end
	push(FIRST_STEP_SEC)
	drive.Parent = hrp

	local connection: RBXScriptConnection
	connection = RunService.PreSimulation:Connect(function(dt: number)
		elapsed += dt
		if elapsed >= duration or not drive.Parent then
			connection:Disconnect()
			drive:Destroy()
			attachment:Destroy()
			return
		end
		push(dt)
	end)
end

function DashController._performDash(self: DashControllerImpl)
	if not self._canDash then
		log:info("dash blocked — already used in this airtime")
		return
	end
	self._canDash = false
	log:info("dash start")

	self:_applyLinearVelocity(CFG.DASH_SPEED, CFG.DASH_DURATION, false)
	self:_playTrack(self._dashTrack)
	self:_playSound(DASH_EFFECT_ID)
	self:_playVFX()
end

-- Shared entry point for keyboard input and mobile button.
-- Dispatches to roll (grounded) or dash (airborne) so both code paths
-- share the same cooldown gates inside _performDash / _performRoll.
-- Refused while frozen: a freeze stops WalkSpeed, which a dash does not use.
function DashController.trigger(self: DashControllerImpl)
	if not self._enabled then return end
	if self._character:GetAttribute(SkillConstants.FROZEN_ATTRIBUTE) == true then
		log:info("dash blocked — frozen")
		return
	end
	if self._character:GetAttribute(Arena.START_HOLD_ATTRIBUTE) ~= nil then
		log:info("dash blocked — the round has not started")
		return
	end
	if self:_isGrounded() then
		self:_performRoll()
	else
		self:_performDash()
	end
end

function DashController._performRoll(self: DashControllerImpl)
	if not self:_canRoll() then
		log:info("roll blocked — cooldown active")
		return
	end
	self._lastRollTime = os.clock()
	log:info("roll start")

	self:_applyLinearVelocity(CFG.ROLL_SPEED, CFG.ROLL_DURATION, true)
	self:_playTrack(self._rollTrack)
	self:_playSound(ROLL_EFFECT_ID)
	self:_playVFX()
end

function DashController.enable(self: DashControllerImpl)
	if self._enabled then return end
	self._enabled = true

	self:_loadAnimations()

	-- Reset canDash when character lands
	self._floorConn = (self._humanoid :: Humanoid):GetPropertyChangedSignal("FloorMaterial"):Connect(function()
		if self._humanoid.FloorMaterial ~= Enum.Material.Air then
			if not self._canDash then
				log:info("landed — dash reset")
			end
			self._canDash = true
		end
	end)

	self._inputConn = UserInputService.InputBegan:Connect(function(input: InputObject, processed: boolean)
		if processed then return end
		if input.KeyCode ~= CFG.KEY then return end
		self:trigger()
	end)

	log:info("enabled")
end

function DashController.disable(self: DashControllerImpl)
	if not self._enabled then return end
	self._enabled = false

	if self._inputConn then
		self._inputConn:Disconnect()
		self._inputConn = nil
	end
	if self._floorConn then
		self._floorConn:Disconnect()
		self._floorConn = nil
	end

	if self._dashTrack then
		self._dashTrack:Stop()
	end
	if self._rollTrack then
		self._rollTrack:Stop()
	end

	log:info("disabled")
end

function DashController.destroy(self: DashControllerImpl)
	self:disable()

	if self._dashTrack then
		self._dashTrack:Destroy()
		self._dashTrack = nil
	end
	if self._rollTrack then
		self._rollTrack:Destroy()
		self._rollTrack = nil
	end

	log:info("destroyed")
end

return DashController
