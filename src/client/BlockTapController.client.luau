--!strict

----------------------------------------------------------------------
-- BlockTapController
----------------------------------------------------------------------
-- Click or tap a letter block and it pops. The whole input half of the
-- block-consume loop (Phase 5.7).
--
-- Replaces LetterBlaster, which did exactly this behind the Spelling
-- Staff's Tool.Activated. The staff gave the input a home and a laser
-- beam; it did not give the weapon a reason to exist — no reticle (by
-- design), no ammo, no alternate fire, and nothing else in the game is
-- shot. What it cost was a boot chain no other input has: StarterPack →
-- Backpack → Tool.Equipped → mount. See wiki/design/tap-to-pop.md.
--
-- The server contract is untouched: ConsumeBlock still takes exactly one
-- argument and BlockShootValidation still runs the same three checks.
-- This is an input-layer migration, not an authority change.
--
-- In a duel a tap that finds no letter may pick a target instead: see
-- TargetAim and TargetChoice.
----------------------------------------------------------------------

local GuiService        = game:GetService("GuiService")
local Players           = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService        = game:GetService("RunService")
local UserInputService  = game:GetService("UserInputService")

local BlockShoot     = require(ReplicatedStorage.Shared.BlockShoot)
local BlockTapConfig = require(ReplicatedStorage.Shared.BlockShoot.BlockTapConfig)
local LetterBlocks   = require(ReplicatedStorage.Shared.LetterBlocks)
local Colors = require(ReplicatedStorage.Shared.Core.Colors)
local Logger         = require(ReplicatedStorage.Shared.Core.Logger)
local CharacterRefs  = require(ReplicatedStorage.Shared.Skills.CharacterRefs)
local SkillVisuals   = require(ReplicatedStorage.Shared.Skills.SkillVisuals)
local VfxConfig      = require(ReplicatedStorage.Shared.Vfx.VfxConfig)
local PlayerSession  = require(script.Parent.PlayerSession)
local BlockAim       = require(script.Parent.BlockAim)
local FizzleSound    = require(script.Parent.FizzleSound)
local TapInput       = require(script.Parent.TapInput)
local TargetAim      = require(script.Parent.TargetAim)
local TargetChoice   = require(script.Parent.TargetChoice)
local BlockHoverGlow = require(script.Parent.Vfx.BlockHoverGlow)

local log = Logger.new("BlockTapController")

local consumeRemote = ReplicatedStorage.Shared.BlockShoot.Remotes.ConsumeBlock :: RemoteEvent

local LocalPlayer = Players.LocalPlayer
local session     = PlayerSession.get()

local connections: { RBXScriptConnection } = {}
local pendingSweep: thread? = nil
-- Stops the tap listeners; nil while disabled.
local stopTaps: (() -> ())? = nil
local requestPop: BindableFunction? = nil

local lastPopped: number = -math.huge

-- The block that is glowing now. A click prefers it, so the pop always
-- lands on what the player was shown.
local hovered: Model? = nil

-- Letters appended optimistically and not yet settled, keyed by a
-- client-minted request id.
--
-- **Not keyed by the block**, which was the obvious first choice and is
-- wrong. The server would have to echo the block back to say which
-- consume failed, and the single most important rejection — losing a race
-- for a block — is precisely the case where that block has *already been
-- destroyed* by the winner. An Instance reference for a destroyed object
-- is exactly the kind of thing VfxBroadcast.playOn warns arrives as nil,
-- so the rollback would silently no-op in the one situation it exists
-- for. A number always survives the trip.
--
-- The id is opaque to the server: it type-checks it and echoes it, never
-- looks anything up with it, so this adds no trust surface.
--
-- The server only replies when it *refuses*, so a success leaves its
-- entry behind — hence the sweep below rather than an ack on the hot
-- path, which would double this remote's traffic on the most frequent
-- action in the game to carry one bit that is almost always "fine".
type PendingAppend = { letter: string, color: string, firedAt: number }
local pending: { [number]: PendingAppend } = {}
local requestSeq = 0

-- How long an unanswered append waits before it is assumed to have
-- succeeded. A rejection travels one round trip; this is orders of
-- magnitude more than that, because the cost of the two mistakes is not
-- symmetric. Expiring too early means a late rejection finds no entry and
-- the phantom letter survives — the exact bug this stage exists to close.
-- Expiring late costs a table entry.
local PENDING_TTL_SEC = 10

local PENDING_SWEEP_SEC = 5

-- Alive-and-embodied check.
--
-- New with this migration, and required by it. Holding the staff was an
-- implicit gate: a corpse has no equipped Tool, so Tool.Activated could
-- not fire. A global InputBegan handler has no such gate, and without
-- this a dead player clicking around would fire consumes that the server
-- can only reject (checkRange needs a HumanoidRootPart), spending rate
-- limit budget and filling the log with warnings for input that was
-- never legitimate.
local function livingCharacter(): Model?
	local character = LocalPlayer.Character
	if not character then
		return nil
	end
	local humanoid = character:FindFirstChildOfClass("Humanoid")
	if not humanoid or humanoid.Health <= 0 then
		return nil
	end
	return character
end

-- The cooldown and mind-full gate every pop passes, tap or bot. Starts the
-- cooldown when it lets one through.
local function beginPop(): boolean
	local now = os.clock()
	if now - lastPopped < BlockTapConfig.COOLDOWN then
		log:infoThrottled("cooldown", 1, "on cooldown — skipping")
		return false
	end
	lastPopped = now

	if session.mindFullManager:isMindFull() then
		FizzleSound.play()
		log:info("blocked: mind is full")
		return false
	end
	return true
end

-- Everything after the block is found: append, pending, FireServer and the
-- predicted burst. Returns true if the pop was sent.
local function sendPop(block: Model): boolean
	local letter, color = BlockShoot.readBlock(block)
	if not letter or not color then
		log:warn(string.format("block '%s' missing Letter/Color attrs", block.Name))
		return false
	end

	-- Key letters have a reach of their own, measured from the character:
	-- the server would refuse the pop, so refuse it here first.
	local root = CharacterRefs.rootOf(Players.LocalPlayer.Character)
	if root and not BlockShoot.withinOwnReach(block, root.Position) then
		FizzleSound.play()
		log:info(string.format("'%s' is a key letter and too far to pop - walk closer", letter))
		return false
	end

	-- Read before firing: the server destroys the block, and the burst
	-- needs to start from where it stood, not from a Model mid-teardown.
	local blockPos = block:GetPivot().Position

	local appended = session.wordBuffer:append(letter, color)
	if not appended then
		FizzleSound.play()
		log:info(string.format("buffer rejected '%s' (%s)", letter, color))
		return false
	end

	-- The append above is optimistic — the server has not agreed yet. Record
	-- what we owe back so a rejection can undo exactly this letter.
	requestSeq += 1
	local requestId = requestSeq
	pending[requestId] = { letter = letter, color = color, firedAt = os.clock() }

	consumeRemote:FireServer(block, requestId)
	log:info(string.format("popped %s (%s)", letter, color))

	-- Predict the burst, but NOT the stream. The split is the point.
	--
	-- The burst is a spark: it says a block came apart here. That stays
	-- true even when we lose a race for it, because the block really did
	-- pop — the winner popped it — so drawing it immediately is honest and
	-- the tap feels instant.
	--
	-- The stream is an attribution claim: "that letter came to *me*". That
	-- is the same class of thing as a hit marker, which CastAction's
	-- prediction contract explicitly forbids this layer from asserting. So
	-- it is drawn only once the server has confirmed the consume — which is
	-- why BlockShootService broadcasts `collect` to everyone *including*
	-- the popper, with no drawnLocallyBy exclusion. A stream you did not
	-- earn is never drawn rather than drawn and retracted.
	SkillVisuals.spawnEffectAtPoint(blockPos, VfxConfig.resolveBlockPopId(color))
	return true
end

-- Pop a block that is already known, skipping the screen-ray lookup.
-- Studio only: the playtest bot reaches this through `RequestPop` below.
-- Takes the same cooldown and mind-full gate and the same send path as a tap.
local function popBlock(block: Model): boolean
	if not stopTaps then
		return false
	end
	if not beginPop() then
		return false
	end
	if not livingCharacter() then
		log:infoThrottled("no_character", 5, "no living character — ignoring pop")
		return false
	end
	return sendPop(block)
end

local function tryPop(screenPosition: Vector2)
	-- The cooldown and mind-full gate (beginPop) run only once a letter block
	-- is under the pointer, below: a tap on a scramble-bomb tile or on empty
	-- ground is not a pop and must not play the mind-full fizzle.
	local camera = workspace.CurrentCamera
	if not camera then
		log:warn("no CurrentCamera")
		return
	end

	local character = livingCharacter()
	if not character then
		log:infoThrottled("no_character", 5, "no living character — ignoring tap")
		return
	end

	-- `input.Position` is measured from below the topbar and BlockAim works in
	-- raw viewport space (what GetMouseLocation returns), so the inset has to
	-- be added back. Getting this pairing wrong tilts every ray by the inset,
	-- 58 px, and the miss grows with range: when this controller replaced
	-- LetterBlaster it read as a hard ~30 stud reach limit that raising
	-- MAX_RAYCAST_DISTANCE could not budge.
	local inset = GuiService:GetGuiInset()
	local aim, target = TargetAim.pick(camera, character, screenPosition + inset, hovered)
	if target then
		TargetChoice.choose(target)
		return
	end
	if not aim then
		log:info("tap missed — no letter block at or near it")
		return
	end
	if aim.distance > BlockShoot.maxTapDistanceFor(aim.block) then
		log:info("tap missed — that letter block is out of reach")
		return
	end

	if not beginPop() then
		return
	end
	sendPop(aim.block)
end

----------------------------------------------------------------------
-- Hover affordance
----------------------------------------------------------------------
-- Client-local, and local to *this* player by construction: the glow
-- lives under our own PlayerGui and is never replicated, so there is
-- nothing to hide from other clients and no remote involved.
--
-- One glow, moved, rather than one per in-range block. "Which of these 20
-- can I pop" is not a question anyone asks. The question is always about
-- the block under the cursor, and one light that changes colour answers it
-- *and* shows where reach ends, at the only moment that matters.
local hoverGlow = BlockHoverGlow.new(LocalPlayer:WaitForChild("PlayerGui"))

local function clearHover()
	hovered = nil
	hoverGlow:hide()
end

local function showHover(block: Model, ready: boolean, color: string?)
	local body = block.PrimaryPart
	if not body then
		clearHover()
		return
	end
	hovered = block
	local tint = if ready and color then Colors.tint(color) else BlockTapConfig.HOVER_DENIED_COLOR
	hoverGlow:show(body, tint, ready)
end

local function updateHover()
	local character = livingCharacter()
	local camera = workspace.CurrentCamera
	-- A tap that places a spell pops nothing, so nothing glows.
	if not character or not camera or TapInput.isTaken() then
		clearHover()
		return
	end

	local aim = BlockAim.pick(camera, character, UserInputService:GetMouseLocation(), hovered)
	if not aim then
		clearHover()
		return
	end
	local block = aim.block

	-- Range is measured exactly as the tap measures it — distance along
	-- the same ray from the same origin — so the glow turns grey on
	-- precisely the blocks a click would fail to reach, not approximately
	-- those.
	local inRange = aim.distance <= BlockShoot.maxTapDistanceFor(block)
	local hoverRoot = CharacterRefs.rootOf(Players.LocalPlayer.Character)
	if inRange and hoverRoot then
		inRange = BlockShoot.withinOwnReach(block, hoverRoot.Position)
	end
	local _, color = BlockShoot.readBlock(block)
	showHover(block, inRange and not session.mindFullManager:isMindFull(), color)
end

-- The consume was refused. Give the letter back.
--
-- Every rejection rolls back identically. The client does not need to
-- know whether it lost a race, tripped the rate limiter or sent something
-- malformed — it needs one bit, that the letter did not land.
local function onRejected(requestId: any)
	if typeof(requestId) ~= "number" then return end
	local entry = pending[requestId]
	if not entry then
		-- Already expired, or a reply for something we never sent. Doing
		-- nothing is right: with no record of an optimistic append there is
		-- nothing owed back, and guessing would confiscate an earned letter.
		--
		-- Logged rather than silent. This branch is indistinguishable from
		-- "the rollback is broken" when you are looking at a buffer that
		-- still has a phantom letter in it, and a silent return cost a
		-- diagnostic cycle during 5.7 stage 4. If this ever fires in real
		-- play it means PENDING_TTL_SEC is too short for the round trip.
		log:warn(string.format(
			"rejection for request %d had no pending entry — expired (TTL %ds) or never sent",
			requestId, PENDING_TTL_SEC))
		return
	end
	pending[requestId] = nil

	local removed = session.wordBuffer:removeLastMatching(entry.letter, entry.color)
	FizzleSound.play()
	log:info(string.format(
		"consume rejected — rolled back '%s' (%s), tile found: %s",
		entry.letter, entry.color, tostring(removed)
	))
end

-- Retire entries the server never refused, so the table cannot grow
-- across a long round. Every successful pop leaves one behind by design.
local function sweepPending()
	while true do
		task.wait(PENDING_SWEEP_SEC)
		local now = os.clock()
		for requestId, entry in pending do
			if now - entry.firedAt > PENDING_TTL_SEC then
				pending[requestId] = nil
			end
		end
	end
end

----------------------------------------------------------------------
-- Lifecycle
----------------------------------------------------------------------

local function enable()
	if stopTaps then
		return
	end

	-- Hover is a mouse affordance and has no touch equivalent: a finger has
	-- no position until it is already tapping, by which point the highlight
	-- would be telling the player something they just committed to. Touch
	-- players get the same information from the fizzle and the pop itself.
	if UserInputService.MouseEnabled then
		table.insert(connections, RunService.RenderStepped:Connect(updateHover))
	end
	table.insert(connections, consumeRemote.OnClientEvent:Connect(onRejected))
	pendingSweep = task.spawn(sweepPending)

	-- A click pops at once; a finger pops when it is lifted, unless it moved. The
	-- position is not GetMouseLocation's: see the inset note in tryPop.
	stopTaps = TapInput.connect(tryPop)
end

-- Reversible. Unsettled appends stay recorded, so a rejection that arrives
-- after `enable` still rolls its letter back.
local function disable()
	for _, connection in connections do
		connection:Disconnect()
	end
	table.clear(connections)
	if pendingSweep then
		task.cancel(pendingSweep)
		pendingSweep = nil
	end
	if stopTaps then
		stopTaps()
		stopTaps = nil
	end
	clearHover()
end

local function destroy()
	disable()
	table.clear(pending)
	hoverGlow.gui:Destroy()
	if requestPop then
		requestPop:Destroy()
		requestPop = nil
	end
end

enable()
script.Destroying:Connect(destroy)

-- Automation hook for the Studio playtest bot (src/client/Playtest). Created
-- at runtime and only in Studio, so a published game has no such entry point.
if RunService:IsStudio() then
	local bindable = Instance.new("BindableFunction")
	bindable.Name = "RequestPop"
	bindable.OnInvoke = function(block: any): boolean
		if typeof(block) ~= "Instance" or not block:IsA("Model") then
			return false
		end
		return popBlock(block)
	end
	bindable.Parent = script
	requestPop = bindable
end

log:info("BlockTapController started — tap a block to pop it")
