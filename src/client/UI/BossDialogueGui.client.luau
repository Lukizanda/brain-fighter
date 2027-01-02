--!strict

----------------------------------------------------------------------
-- BossDialogueGui
----------------------------------------------------------------------
-- Professor Brain talks: a speech bubble by his head, and a mumble when there
-- are sounds for one.
--
-- This notices the moments worth a word, all of them read off what the server
-- already writes on the boss, hands them to BossDialogueRules, and draws the
-- line that comes back. The words and the numbers are BossDialogueConfig's.
--
-- Talk is the least important thing on the screen. An attack warning silences
-- him at once, the cutscenes hide the bubble (HudGate), it is under the rest
-- of the HUD, and it goes where it covers the fewest letters.
----------------------------------------------------------------------

local CollectionService = game:GetService("CollectionService")
local GuiService = game:GetService("GuiService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local BossConstants = require(ReplicatedStorage.Shared.Boss.BossConstants)
local DeathConstants = require(ReplicatedStorage.Shared.Boss.BossDeathConstants)
local EntranceConstants = require(ReplicatedStorage.Shared.Boss.BossEntranceConstants)
local SuddenDeathConstants = require(ReplicatedStorage.Shared.Boss.SuddenDeathConstants)
local Logger = require(ReplicatedStorage.Shared.Core.Logger)
local Arena = require(ReplicatedStorage.Shared.GameMode.Arena)
local BossHudConfig = require(ReplicatedStorage.Shared.Hud.BossHudConfig)
local BossDialogueBuilder = require(ReplicatedStorage.Shared.Hud.BossDialogueBuilder)
local BossDialogueConfig = require(ReplicatedStorage.Shared.Hud.BossDialogueConfig)
local BossDialogueRules = require(ReplicatedStorage.Shared.Hud.BossDialogueRules)
local BossWarningConfig = require(ReplicatedStorage.Shared.Hud.BossWarningConfig)
local HudConstants = require(ReplicatedStorage.Shared.Hud.HudConstants)
local HudGate = require(ReplicatedStorage.Shared.Hud.HudGate)
local HudLayoutManager = require(ReplicatedStorage.Shared.Hud.HudLayoutManager)
local LetterBlocks = require(ReplicatedStorage.Shared.LetterBlocks)
local Settings = require(ReplicatedStorage.Shared.Settings)
local SkillConstants = require(ReplicatedStorage.Shared.Skills.SkillConstants)
local BombClientConstants = require(script.Parent.Parent.Vfx.BombClientConstants)

local C = BossDialogueConfig
local ROOT_NAME = "HumanoidRootPart"

local log = Logger.new("BossDialogueGui")
local player = Players.LocalPlayer

local handle = BossDialogueBuilder.build()
-- Under every other piece of the HUD.
handle.screenGui.DisplayOrder = HudConstants.LAYERS.Hud - 1
handle.screenGui.Parent = player:WaitForChild("PlayerGui")
HudGate.bindScreenGui(handle.screenGui, HudGate.Policy.ArenaOnly)
local hudScale = HudLayoutManager:attachScale(handle.screenGui)

-- The boss as it was a frame ago: a moment is a difference from it.
type Seen = {
	wakesAt: number?,
	-- The attack being warned of, until it lands or is taken back.
	coming: string?,
	comingAt: number,
	isWardUp: boolean,
	isEating: boolean,
	isHelpless: boolean,
	isFrozen: boolean,
	suddenDeathAt: number?,
	health: number,
	-- Nothing replicated dates a freeze, so they are counted.
	freezes: number,
}

type Talk = {
	boss: Model,
	humanoid: Humanoid,
	root: BasePart,
	seen: Seen,
	rules: BossDialogueRules.State,
	sounds: { [string]: Sound },
	-- Seen sleeping, and not up yet.
	isAsleep: boolean,
}

-- One of the places a bubble can be, in screen pixels.
type Place = {
	side: BossDialogueBuilder.TailSide,
	centre: Vector2,
	-- What the tail points at.
	tip: Vector2,
	-- How far the edge of the area moved it, in its own heights.
	pushed: number,
	-- What is wrong with the place itself, whatever it covers.
	penalty: number,
}

-- The line on the screen and where it is.
type Shown = {
	line: BossDialogueRules.Line,
	size: Vector2,
	place: number,
	inView: boolean,
	-- Still to slide, in screen pixels.
	slide: Vector2,
	lookAt: number,
}

local talk: Talk? = nil
local shown: Shown? = nil

----------------------------------------------------------------------
-- The boss
----------------------------------------------------------------------

local function numberOf(boss: Model, attribute: string): number?
	local value = boss:GetAttribute(attribute)
	return if type(value) == "number" then value else nil
end

local function healthOf(humanoid: Humanoid): number
	return if humanoid.MaxHealth > 0 then humanoid.Health / humanoid.MaxHealth else 0
end

local function isPending(boss: Model, attribute: string, now: number): boolean
	local untilAt = numberOf(boss, attribute)
	return untilAt ~= nil and now < untilAt
end

-- The attack a warning is up for and when it lands, as BossWarningGui has it.
local function comingFrom(boss: Model, now: number): (string?, number)
	local attack = boss:GetAttribute(BossConstants.PENDING_ATTACK_ATTRIBUTE)
	local landsAt = numberOf(boss, BossConstants.WINDUP_ENDS_AT_ATTRIBUTE)
	if type(attack) ~= "string" or not landsAt or now >= landsAt or boss:GetAttribute(SkillConstants.FROZEN_ATTRIBUTE) then
		return nil, 0
	end
	return attack, landsAt
end

local function observe(boss: Model, humanoid: Humanoid, now: number): Seen
	local coming, comingAt = comingFrom(boss, now)
	local awakeAt = numberOf(boss, EntranceConstants.AWAKE_AT_ATTRIBUTE)
	return {
		wakesAt = if awakeAt then awakeAt + EntranceConstants.AWAKE_BEFORE_END_SEC else nil,
		coming = coming,
		comingAt = comingAt,
		isWardUp = boss:GetAttribute(BossConstants.WARD_UP_ATTRIBUTE) == true,
		isEating = boss:GetAttribute(BossConstants.EATING_AT_ATTRIBUTE) ~= nil,
		isHelpless = isPending(boss, BossConstants.EXPOSED_UNTIL_ATTRIBUTE, now)
			or isPending(boss, BossConstants.STUNNED_UNTIL_ATTRIBUTE, now),
		isFrozen = boss:GetAttribute(SkillConstants.FROZEN_ATTRIBUTE) == true,
		suddenDeathAt = numberOf(boss, SuddenDeathConstants.STARTED_AT_ATTRIBUTE),
		health = healthOf(humanoid),
		freezes = 0,
	}
end

-- Everything that changed since the last look, said to the rules.
local function notice(current: Talk, now: number)
	local boss, rules = current.boss, current.rules
	local before = current.seen
	local after = observe(boss, current.humanoid, now)
	after.freezes = before.freezes
	current.seen = after
	-- Dates this boss, for the moments that have no instant of their own.
	local stamp = after.wakesAt or 0

	-- Someone who comes in later has missed it.
	local wakesAt = after.wakesAt
	if wakesAt and not before.wakesAt and now < wakesAt then
		current.isAsleep = true
	end
	-- Once it is up, not ahead of time: a skipped entrance wakes it early.
	if wakesAt and current.isAsleep and now >= wakesAt then
		current.isAsleep = false
		BossDialogueRules.offer(rules, "waking", wakesAt, stamp)
	end

	-- An attack that landed: its warning ran its time. One taken back has its
	-- attributes cleared early, or is frozen.
	if before.coming and now >= before.comingAt and not after.isFrozen then
		BossDialogueRules.offer(rules, before.coming, before.comingAt, before.comingAt)
	end
	if after.isWardUp and not before.isWardUp then
		BossDialogueRules.offer(rules, "wardUp", now, stamp)
	elseif before.isWardUp and not after.isWardUp then
		BossDialogueRules.offer(rules, "wardBroken", now, stamp)
	elseif after.isHelpless and not before.isHelpless then
		local helplessUntil = numberOf(boss, BossConstants.STUNNED_UNTIL_ATTRIBUTE)
			or numberOf(boss, BossConstants.EXPOSED_UNTIL_ATTRIBUTE)
		BossDialogueRules.offer(rules, "exposed", now, helplessUntil or stamp)
	end
	-- The landing time outlives a letter that was eaten, not one that was
	-- popped on its way (BossHunger).
	local ateAt = numberOf(boss, BossConstants.EAT_LANDS_AT_ATTRIBUTE)
	if before.isEating and not after.isEating and ateAt then
		BossDialogueRules.offer(rules, "eating", now, ateAt)
	end
	if after.isFrozen and not before.isFrozen then
		after.freezes += 1
		BossDialogueRules.offer(rules, "frozen", now, stamp + after.freezes)
	end
	local suddenDeathAt = after.suddenDeathAt
	if suddenDeathAt and not before.suddenDeathAt then
		BossDialogueRules.offer(rules, "suddenDeath", suddenDeathAt, suddenDeathAt)
	end
	if before.health > C.LAST_HEALTH and after.health <= C.LAST_HEALTH then
		BossDialogueRules.offer(rules, "aboutToDie", now, stamp)
	elseif before.health > C.LOW_HEALTH and after.health <= C.LOW_HEALTH then
		BossDialogueRules.offer(rules, "lowHealth", now, stamp)
	end
end

local function forget()
	local current = talk
	if current then
		talk = nil
		for _, sound in current.sounds do
			sound:Destroy()
		end
	end
	if shown then
		shown = nil
		handle:setShown(false)
	end
end

local function isAlive(current: Talk): boolean
	return current.boss:IsDescendantOf(workspace)
		and current.root.Parent ~= nil
		and current.humanoid.Health > 0
		and current.boss:GetAttribute(DeathConstants.DIED_AT_ATTRIBUTE) == nil
		and Arena.idOf(current.boss) == Arena.idOf(player)
end

-- Made with the boss, so each has loaded by the time it is wanted.
local function newSounds(root: BasePart): { [string]: Sound }
	local sounds: { [string]: Sound } = {}
	local function add(ids: { string })
		for _, id in ids do
			if id ~= "" and not sounds[id] then
				local sound = Instance.new("Sound")
				sound.Name = C.SOUND_NAME
				sound.SoundId = id
				sound.Volume = C.MUMBLE_VOLUME
				sound.RollOffMinDistance = C.MUMBLE_ROLLOFF_MIN
				sound.RollOffMaxDistance = C.MUMBLE_ROLLOFF_MAX
				sound.Parent = root
				sounds[id] = sound
			end
		end
	end
	for _, trigger in C.TRIGGERS do
		add(trigger.mumbleSoundIds)
	end
	return sounds
end

-- The living boss of this player's arena.
local function findBoss(now: number): Talk?
	for _, boss in CollectionService:GetTagged(SkillConstants.BOSS_TAG) do
		local humanoid = boss:FindFirstChildOfClass("Humanoid")
		local root = boss:FindFirstChild(ROOT_NAME)
		if boss:IsA("Model") and humanoid and root and root:IsA("BasePart") then
			local found: Talk = {
				boss = boss,
				humanoid = humanoid,
				root = root,
				seen = observe(boss, humanoid, now),
				rules = BossDialogueRules.new(),
				sounds = {},
				isAsleep = false,
			}
			if isAlive(found) then
				found.sounds = newSounds(root)
				-- It may still be asleep: `notice` has the waking to come.
				found.seen.wakesAt = nil
				return found
			end
		end
	end
	return nil
end

----------------------------------------------------------------------
-- Where the bubble goes
----------------------------------------------------------------------

-- Everything here is in screen pixels.

local function bubbleScale(): number
	return math.max(hudScale.Scale, C.MIN_SCALE)
end

local function toScreen(camera: Camera, at: Vector3): (Vector2, number)
	local point = camera:WorldToViewportPoint(at)
	return Vector2.new(point.X, point.Y), point.Z
end

-- Pixels for each stud, that far from the camera.
local function pixelsPerStud(camera: Camera, depth: number): number
	return camera.ViewportSize.Y / (2 * depth * math.tan(math.rad(camera.FieldOfView) / 2))
end

-- Where a bubble of `half` its size on the screen may be centred.
local function keepInside(view: Vector2, half: Vector2): (at: Vector2) -> Vector2
	local low = Vector2.new(view.X * C.AREA_LEFT, GuiService:GetGuiInset().Y) + half
	local high = Vector2.new(view.X * C.AREA_RIGHT, view.Y * C.AREA_BOTTOM) - half
	return function(at: Vector2): Vector2
		-- `Max` last: on a tiny screen the top left wins.
		return at:Min(high):Max(low)
	end
end

-- Where the body is drawn: the health bar rides on it, off the root in a leap.
local function bodyOf(root: BasePart): Vector3
	local label = root:FindFirstChild(BossConstants.LABEL_NAME)
	local offset = if label and label:IsA("BillboardGui") then label.StudsOffsetWorldSpace else Vector3.zero
	return root.Position + offset
end

-- He is out of view: at the edge he is nearer to.
local function edgePlaces(camera: Camera, root: BasePart, size: Vector2): { Place }
	local view = camera.ViewportSize
	local inside = keepInside(view, size * bubbleScale() / 2)
	local isRight = camera.CFrame:PointToObjectSpace(bodyOf(root)).X >= 0
	local places: { Place } = {}
	for _, height in C.EDGE_HEIGHTS do
		local at = inside(Vector2.new(if isRight then view.X else 0, view.Y * height))
		table.insert(places, { side = if isRight then "Right" else "Left", tip = at, centre = at, pushed = 0, penalty = 0 })
	end
	return places
end

-- Around him, best first. The last ones over him and those under him hang off
-- to one side, with the tail near the end.
local function bossPlaces(camera: Camera, root: BasePart, size: Vector2): { Place }
	local scale = bubbleScale()
	local half = size * scale / 2
	local away = (C.TAIL_REACH + C.GAP) * scale
	local lean = math.max(half.X - C.TAIL_INSET * scale, 0)
	local inside = keepInside(camera.ViewportSize, half)

	local head = toScreen(camera, bodyOf(root) + BossConstants.LABEL_OFFSET_ROOT)
	head -= Vector2.new(0, BossConstants.LABEL_SIZE.Y.Offset)
	local under = bodyOf(root) - Vector3.yAxis * C.UNDER_STUDS
	local underSide = camera.CFrame.RightVector * C.UNDER_SIDE_STUDS
	local beside = camera.CFrame.RightVector * C.SIDE_STUDS
	local middle = bodyOf(root) + Vector3.yAxis * C.SIDE_UP_STUDS
	local right = toScreen(camera, middle + beside)
	local left = toScreen(camera, middle - beside)

	local places: { Place } = {}
	local function add(side: BossDialogueBuilder.TailSide, tip: Vector2, x: number, y: number, penalty: number)
		local wanted = tip + Vector2.new(x, y)
		local centre = inside(wanted)
		table.insert(places, {
			side = side,
			tip = tip,
			centre = centre,
			pushed = (centre - wanted).Magnitude / (half.Y * 2),
			penalty = penalty,
		})
	end
	add("Bottom", head, 0, -away - half.Y, 0)
	add("Left", right, away + half.X, 0, 0)
	add("Right", left, -away - half.X, 0, 0)
	add("Bottom", head, lean, -away - half.Y, 0)
	add("Bottom", head, -lean, -away - half.Y, 0)
	add("Top", toScreen(camera, under + underSide), lean, away + half.Y, C.UNDER_WEIGHT)
	add("Top", toScreen(camera, under - underSide), -lean, away + half.Y, C.UNDER_WEIGHT)
	return places
end

local function placesFor(camera: Camera, root: BasePart, size: Vector2, inView: boolean): { Place }
	return if inView then bossPlaces(camera, root, size) else edgePlaces(camera, root, size)
end

-- What the player would rather see than a bubble.
local function obstaclesFor(camera: Camera, root: BasePart): { BossDialogueRules.Obstacle }
	local obstacles: { BossDialogueRules.Obstacle } = {}
	local function addBall(at: Vector3, radius: number, weight: number)
		local point, depth = toScreen(camera, at)
		if depth > 0 then
			table.insert(obstacles, { at = point, half = Vector2.one * radius * pixelsPerStud(camera, depth), weight = weight })
		end
	end
	local eye = camera.CFrame.Position
	local function addLetter(at: Vector3)
		local nearness = math.min(C.LETTER_NEAR_STUDS / math.max((at - eye).Magnitude, 1), 1)
		addBall(at, C.LETTER_RADIUS, C.LETTER_WEIGHT * nearness * nearness)
	end
	for _, block in CollectionService:GetTagged(LetterBlocks.TAG) do
		if block:IsA("Model") and block:IsDescendantOf(workspace) then
			addLetter(block:GetPivot().Position)
		end
	end
	-- The letters of a word bomb, as this client draws them.
	local bombs = workspace:FindFirstChild(BombClientConstants.CLIENT_FOLDER_NAME)
	if bombs then
		for _, proxy in bombs:GetDescendants() do
			if proxy:IsA("BasePart") and proxy.Name == BombClientConstants.PROXY_NAME then
				addLetter(proxy.Position)
			end
		end
	end
	addBall(bodyOf(root), C.BOSS_RADIUS, C.BOSS_WEIGHT)
	local own = player.Character and player.Character:FindFirstChild(ROOT_NAME)
	if own and own:IsA("BasePart") then
		addBall(own.Position, C.PLAYER_RADIUS, C.PLAYER_WEIGHT)
	end
	local label, depth = toScreen(camera, bodyOf(root) + BossConstants.LABEL_OFFSET_ROOT)
	if depth > 0 then
		local half = Vector2.new(BossConstants.LABEL_SIZE.X.Offset, BossConstants.LABEL_SIZE.Y.Offset) / 2
		table.insert(obstacles, { at = label - Vector2.new(0, half.Y), half = half, weight = C.LABEL_WEIGHT })
	end

	-- The timer, the boss bar and the "mind full" line, top middle, and the
	-- word bomb's strip under them.
	local inset = GuiService:GetGuiInset().Y
	local function addTopMiddle(width: number, bottom: number)
		local half = Vector2.new(width, bottom) / 2
		table.insert(obstacles, { at = Vector2.new(camera.ViewportSize.X / 2, half.Y), half = half, weight = C.HUD_WEIGHT })
	end
	addTopMiddle(camera.ViewportSize.X * BossHudConfig.CONTAINER_SIZE.X.Scale, inset + BossWarningConfig.CARD_TOP * hudScale.Scale)
	local strip = (player:FindFirstChildOfClass("PlayerGui") :: Instance):FindFirstChild(BombClientConstants.HUD_GUI_NAME)
	if strip and strip:IsA("ScreenGui") and strip.Enabled then
		local bottom = BombClientConstants.HUD_TOP + BombClientConstants.HUD_HEIGHT
		addTopMiddle(BombClientConstants.HUD_WIDTH * hudScale.Scale, inset + bottom * hudScale.Scale)
	end
	return obstacles
end

-- The place that covers least. `keep`, if given, unless another is better.
local function bestPlace(camera: Camera, root: BasePart, places: { Place }, size: Vector2, keep: number?): number
	local obstacles = obstaclesFor(camera, root)
	local scaled = size * bubbleScale()
	local best, least = 1, math.huge
	for index, place in places do
		local cost = BossDialogueRules.costOf(place.centre - scaled / 2, scaled, obstacles)
			+ C.PUSHED_WEIGHT * place.pushed
			+ place.penalty
		if cost < least or (cost == least and index == keep) then
			best, least = index, cost
		end
	end
	return best
end

----------------------------------------------------------------------
-- Drawing the line
----------------------------------------------------------------------

local function mumble(current: Talk, line: BossDialogueRules.Line)
	local ids = C.TRIGGERS[line.trigger].mumbleSoundIds
	if #ids == 0 then
		return
	end
	local sound = current.sounds[ids[math.min(math.floor(line.mumbleRoll * #ids) + 1, #ids)]]
	if sound then
		sound.PlaybackSpeed = C.MUMBLE_SPEED_MIN + (C.MUMBLE_SPEED_MAX - C.MUMBLE_SPEED_MIN) * line.mumbleRoll
		sound:Play()
	end
end

-- It pops in a touch too big, and shrinks away.
local function popOf(line: BossDialogueRules.Line, now: number): number
	if Settings.isReducedVfx() then
		return 1
	end
	local opening = math.clamp((now - line.startsAt) / C.POP_SEC, 0, 1)
	local closing = math.clamp((line.endsAt - now) / C.CLOSE_SEC, 0, 1)
	return (opening + C.POP_OVERSHOOT * math.sin(opening * math.pi)) * closing
end

-- The first frame of a line.
local function present(current: Talk, camera: Camera, line: BossDialogueRules.Line, now: number, inView: boolean): Shown
	local size = handle:setText(line.text)
	local new: Shown = {
		line = line,
		size = size,
		place = bestPlace(camera, current.root, placesFor(camera, current.root, size, inView), size),
		inView = inView,
		slide = Vector2.zero,
		lookAt = now + C.LOOK_EVERY_SEC,
	}
	shown = new
	mumble(current, line)
	log:info(string.format("%s: %s", line.trigger, line.text))
	return new
end

local function draw(current: Talk, line: BossDialogueRules.Line, now: number, dt: number)
	local camera = workspace.CurrentCamera
	if not camera then
		return
	end
	local _, inView = camera:WorldToViewportPoint(bodyOf(current.root))
	local this = if shown and shown.line == line then shown else present(current, camera, line, now, inView)
	handle:setShown(true)

	local places = placesFor(camera, current.root, this.size, inView)
	if inView ~= this.inView then
		-- The player turned: the places are others now.
		this.inView = inView
		this.place = bestPlace(camera, current.root, places, this.size)
		this.slide = Vector2.zero
	end
	if now >= this.lookAt then
		this.lookAt = now + C.LOOK_EVERY_SEC
		local best = bestPlace(camera, current.root, places, this.size, this.place)
		if best ~= this.place then
			this.slide += places[this.place].centre - places[best].centre
			this.place = best
			this.lookAt = now + C.STAY_SEC
		end
	end
	this.slide *= math.exp(-C.SLIDE_RATE * dt)

	local place = places[this.place]
	local scale = bubbleScale()
	local centre = place.centre + this.slide
	local corner = centre - this.size * scale / 2
	local toTip = (place.tip - corner) / scale
	local isLevel = place.side == "Bottom" or place.side == "Top"
	local along = if isLevel then toTip.X else toTip.Y
	local length = if isLevel then this.size.X else this.size.Y
	local inset = math.min(C.TAIL_INSET, length / 2)
	handle:place(
		centre / hudScale.Scale,
		scale / hudScale.Scale * popOf(line, now),
		place.side,
		math.clamp(along, inset, length - inset)
	)
	local isWhole = Settings.isReducedVfx() or now >= line.typedAt
	handle:setTyped(if isWhole then -1 else math.max(math.floor((now - line.startsAt) * C.TYPE_CHARS_PER_SEC), 0))
end

local renderConnection = RunService.RenderStepped:Connect(function(dt: number)
	local now = workspace:GetServerTimeNow()
	if talk and not isAlive(talk) then
		forget()
	end
	local current = talk or findBoss(now)
	talk = current
	if not current then
		return
	end

	notice(current, now)
	local line = BossDialogueRules.step(current.rules, now, current.seen.coming ~= nil)
	if line then
		draw(current, line, now, dt)
	elseif shown then
		shown = nil
		handle:setShown(false)
	end
end)

script.Destroying:Connect(function()
	renderConnection:Disconnect()
	forget()
	handle:destroy()
end)

log:info("ready")
