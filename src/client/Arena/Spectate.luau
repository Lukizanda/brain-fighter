--!strict

----------------------------------------------------------------------
-- Spectate
----------------------------------------------------------------------
-- Whether this player is out of the round for good (sudden death) and, while
-- they are, the living teammate their camera follows.
--
-- The server decides who is out and says so on every round broadcast. A death
-- in sudden death always means it, so that is not waited for and the ordinary
-- countdown never flashes up.
--
-- Roblox's camera scripts keep the camera: this only names their subject, so
-- the player can still look around and zoom. It asks again every
-- CHECK_SEC, because a cutscene hands the camera back to the player's own body
-- (CutsceneStage) and a teammate can fall too.
----------------------------------------------------------------------

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Arena = require(ReplicatedStorage.Shared.GameMode.Arena)
local GameModeConstants = require(ReplicatedStorage.Shared.GameMode.GameModeConstants)
local CharacterRefs = require(ReplicatedStorage.Shared.Skills.CharacterRefs)

-- The fields of the GameStateChanged payload this reads
-- (RoundManager._broadcastState).
type GameStatePayload = { roundState: string, suddenDeathAt: number?, isOut: boolean? }

-- Their own fall is seen first.
local FIRST_LOOK_SEC = 1.5
local CHECK_SEC = 0.25

local player = Players.LocalPlayer
local gameStateChangedRemote = ReplicatedStorage.Shared.GameMode.Remotes.GameStateChanged :: RemoteEvent

local isOut = false
local isSuddenDeath = false
local watched: Player? = nil
-- Ends the watching that is running.
local token = 0

local changedEvent = Instance.new("BindableEvent")

local Spectate = {}

-- Being out, or who is being watched, changed.
Spectate.changed = changedEvent.Event

function Spectate.isOut(): boolean
	return isOut
end

function Spectate.watchedPlayer(): Player?
	return watched
end

local function isWatchable(other: Player): boolean
	return other ~= player
		and other.Parent ~= nil
		and Arena.idOf(other) == Arena.idOf(player)
		and CharacterRefs.isAlive(other.Character)
end

-- Of the living `others`: the one already watched, for as long as they stand;
-- then the nearest to `from`, where the camera is.
function Spectate.pick(others: { Player }, current: Player?, from: Vector3): Player?
	if current and table.find(others, current) then
		return current
	end
	local best: Player? = nil
	local nearest = math.huge
	for _, other in others do
		local root = CharacterRefs.rootOf(other.Character)
		if root then
			local distance = (root.Position - from).Magnitude
			if distance < nearest then
				best, nearest = other, distance
			end
		end
	end
	return best
end

local function look()
	local camera = workspace.CurrentCamera
	if not camera then
		return
	end
	local others: { Player } = {}
	for _, other in Players:GetPlayers() do
		if isWatchable(other) then
			table.insert(others, other)
		end
	end
	local chosen = Spectate.pick(others, watched, camera.CFrame.Position)
	if chosen ~= watched then
		watched = chosen
		changedEvent:Fire()
	end
	-- With nobody left to watch the camera stays where it is; while a cutscene
	-- has it, it is not ours.
	local humanoid = CharacterRefs.humanoidOf(chosen and chosen.Character)
	if humanoid and camera.CameraType == Enum.CameraType.Custom and camera.CameraSubject ~= humanoid then
		camera.CameraSubject = humanoid
	end
end

local function setOut(value: boolean)
	if value == isOut then
		return
	end
	isOut = value
	watched = nil
	token += 1
	local own = token
	changedEvent:Fire()
	if value then
		task.delay(FIRST_LOOK_SEC, function()
			while token == own do
				look()
				task.wait(CHECK_SEC)
			end
		end)
		return
	end
	local camera = workspace.CurrentCamera
	local humanoid = CharacterRefs.humanoidOf(player.Character)
	if camera and humanoid and camera.CameraType == Enum.CameraType.Custom then
		camera.CameraSubject = humanoid
	end
end

local function bind(character: Model)
	setOut(false)
	local humanoid = character:WaitForChild("Humanoid") :: Humanoid
	humanoid.Died:Connect(function()
		if isSuddenDeath and player.Character == character then
			setOut(true)
		end
	end)
end

gameStateChangedRemote.OnClientEvent:Connect(function(state: GameStatePayload)
	local RoundState = GameModeConstants.RoundState
	isSuddenDeath = state.suddenDeathAt ~= nil
		and (state.roundState == RoundState.Active or state.roundState == RoundState.PostRound)
	-- "Not out" is no news here: it may have been sent before the server heard of
	-- the death. Only a new body, or the end of it all, brings a player back.
	if not isSuddenDeath then
		setOut(false)
	elseif state.isOut then
		setOut(true)
	end
end)

player.CharacterAdded:Connect(bind)
if player.Character then
	task.spawn(bind, player.Character)
end

return Spectate
