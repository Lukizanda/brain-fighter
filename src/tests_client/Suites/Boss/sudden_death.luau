--!strict

----------------------------------------------------------------------
-- sudden_death — what a client shows once the clock has run out
----------------------------------------------------------------------
-- The running game's MeteorField, told of meteors here in the server's place: a
-- circle as wide as the hit and a rock that comes down on it, both gone after
-- the landing, and everything gone at once when they are cleared. Then views of their own, off any round: the banner,
-- the timer strip and the card of a player who is out say their lines in this
-- client's language, in boxes they fit, at desktop and at touch size.
--
-- NOT covered: how it looks, and watching a friend (needs a second client).
----------------------------------------------------------------------

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local shared = ReplicatedStorage.Shared
local C = require(shared.Boss.SuddenDeathConstants)
local DeathScreenBuilder = require(shared.Hud.DeathScreenBuilder)
local DeathScreenConfig = require(shared.Hud.DeathScreenConfig)
local RoundTimerBuilder = require(shared.Hud.RoundTimerBuilder)
local SuddenDeathBuilder = require(shared.Hud.SuddenDeathBuilder)
local SuddenDeathConfig = require(shared.Hud.SuddenDeathConfig)
local Locale = require(shared.Localization.Locale)
local clientVfx = Players.LocalPlayer:WaitForChild("PlayerScripts"):WaitForChild("Client"):WaitForChild("Vfx")
local MeteorConstants = require(clientVfx:WaitForChild("MeteorConstants") :: ModuleScript) :: any
local MeteorField = require(clientVfx:WaitForChild("MeteorField") :: ModuleScript) :: any
local Spectate = require(clientVfx.Parent:WaitForChild("Arena"):WaitForChild("Spectate") :: ModuleScript) :: any

local GROUND = Vector3.new(700, 1500, 700)
local GONE_SEC = 0.6
local SETTLE_SEC = 0.15
-- The longest name Roblox allows.
local LONG_NAME = "Wwwwwwwwwwwwwwwwwwww"

return {
	name = "sudden_death",
	timeoutSec = 30,

	run = function(ctx: any)
		ctx.guis = {}
		local folder = workspace:WaitForChild(MeteorConstants.FOLDER_NAME)
		local function fall(id: number, radius: number)
			local now = workspace:GetServerTimeNow()
			MeteorField.fall({ id = id, ground = GROUND, radius = radius, lockedAt = now, landsAt = now + C.WARNING_SEC })
		end
		local function rock(): Model?
			return folder:FindFirstChild(MeteorConstants.ROCK_NAME) :: Model?
		end

		-- Ids no server meteor of this playtest has.
		fall(-1, C.START_RADIUS)
		local falling = rock()
		assert(falling, "no rock")
		assert(#folder:GetChildren() == 2, `{#folder:GetChildren()} things drawn for one meteor`)
		for _, child in folder:GetChildren() do
			if child ~= falling then
				local size = (child :: BasePart).Size
				assert(math.abs(math.max(size.X, size.Z) - C.START_RADIUS * 2) < 1, `the circle is {size} for a radius of {C.START_RADIUS}`)
			end
		end
		local core = (falling :: any).Core :: BasePart
		local startY = core.Position.Y
		task.wait(C.WARNING_SEC / 2)
		assert(core.Position.Y < startY - 1, "the rock does not come down")
		task.wait(C.WARNING_SEC / 2 + GONE_SEC)
		assert(#folder:GetChildren() == 0, "something is left after the landing")

		fall(-2, C.START_RADIUS)
		fall(-3, C.END_RADIUS)
		MeteorField.clear()
		assert(#folder:GetChildren() == 0, "something is left after they were cleared")

		-- Whom a player who is out watches: the nearest, and then no one else
		-- until that one falls.
		local function friend(at: Vector3): any
			local body = Instance.new("Model")
			local root = Instance.new("Part")
			root.Name = "HumanoidRootPart"
			root.Position = at
			root.Parent = body
			return { Character = body }
		end
		local near, far = friend(GROUND), friend(GROUND + Vector3.xAxis * 90)
		assert(Spectate.pick({ far, near }, nil, GROUND) == near, "does not watch the nearest")
		assert(Spectate.pick({ far, near }, far, GROUND) == far, "jumps between friends who still stand")
		assert(Spectate.pick({ near }, far, GROUND) == near, "stays with a friend who is out")
		assert(Spectate.pick({}, far, GROUND) == nil, "watches nobody")
		assert(not Spectate.isOut(), "out in the lobby")

		-- The lines, in their boxes.
		local playerGui = Players.LocalPlayer:WaitForChild("PlayerGui")
		local function shown(view: any, lines: { string })
			local gui = view.screenGui :: ScreenGui
			table.insert(ctx.guis, view)
			gui.Parent = playerGui
			task.wait(SETTLE_SEC)
			local seen: { [string]: true } = {}
			for _, label in gui:GetDescendants() do
				if label:IsA("TextLabel") and label.Text ~= "" and label.Visible then
					seen[label.Text] = true
					assert(label.TextFits, `does not fit: {label.Text}`)
				end
			end
			for _, line in lines do
				assert(seen[line], `"{line}" is not on the screen`)
			end
		end
		local banner = SuddenDeathBuilder.build()
		local card = DeathScreenBuilder.build()
		for _, isTouch in { false, true } do
			banner:setTouch(isTouch)
			banner:show()
			shown(banner, { Locale.text(SuddenDeathConfig.TITLE), Locale.text(SuddenDeathConfig.RULE) })
			card:setTouch(isTouch)
			card:showOut(LONG_NAME)
			shown(card, { Locale.text(DeathScreenConfig.OUT_TEXT), Locale.format(DeathScreenConfig.WATCHING_FORMAT, { LONG_NAME }) })
			card:showOut(nil)
			shown(card, { Locale.text(DeathScreenConfig.OUT_TEXT) })
		end
		local timer = RoundTimerBuilder.build()
		timer:showSuddenDeath(1, 1)
		shown(timer, { Locale.text(SuddenDeathConfig.TITLE) })
		timer:showSuddenDeath(3, 10)
		shown(timer, { Locale.text(SuddenDeathConfig.TITLE), Locale.format(SuddenDeathConfig.STANDING, { 3, 10 }) })
	end,

	teardown = function(ctx: any)
		MeteorField.clear()
		for _, view in ctx.guis or {} do
			view.screenGui:Destroy()
		end
	end,
}
