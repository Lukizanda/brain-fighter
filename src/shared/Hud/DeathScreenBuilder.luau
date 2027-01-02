--!strict

----------------------------------------------------------------------
-- DeathScreenBuilder
----------------------------------------------------------------------
-- View-only builder for the death overlay + respawn countdown. Contains
-- no game logic — DeathScreenGui listens for Humanoid.Died / CharacterAdded
-- and drives `show`/`hide`.
--
-- `showOut` is for a player who stays out of the round: no dimmed screen and no
-- countdown, since there is a fight to watch, just a card that says so.
--
-- `show`/`hide` toggle the overlay's own `Visible`, never the ScreenGui's
-- `Enabled` — that property belongs to HudGate once the coordinator binds
-- it. See wiki/concepts/HudGate.md § Owners never write the gated property.
----------------------------------------------------------------------

local DeathScreenConfig = require(script.Parent.DeathScreenConfig)
local HudKit = require(script.Parent.HudKit)
local Locale = require(script.Parent.Parent.Localization.Locale)

export type DeathScreen = {
	screenGui: ScreenGui,
	show: (self: DeathScreen, respawnTime: number) -> (),
	-- `watching`: the name of the teammate on the screen, if there is one.
	showOut: (self: DeathScreen, watching: string?) -> (),
	setTouch: (self: DeathScreen, isTouch: boolean) -> (),
	hide: (self: DeathScreen) -> (),
	destroy: (self: DeathScreen) -> (),
}

local DeathScreenBuilder = {}

function DeathScreenBuilder.build(): DeathScreen
	local screenGui = Instance.new("ScreenGui")
	screenGui.Name = "DeathScreenGui"
	screenGui.ResetOnSpawn = false
	screenGui.IgnoreGuiInset = true

	screenGui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling

	local overlay = HudKit.dimmer(screenGui)
	overlay.Visible = false

	local countdown = HudKit.label({
		name = "Countdown",
		text = Locale.text(DeathScreenConfig.ELIMINATED_TEXT),
		size = DeathScreenConfig.COUNTDOWN_TEXT_SIZE,
		color = DeathScreenConfig.COUNTDOWN_TEXT_COLOR,
	})
	countdown.Size = DeathScreenConfig.COUNTDOWN_SIZE
	countdown.Position = DeathScreenConfig.COUNTDOWN_POSITION
	countdown.Parent = overlay

	local outCard = HudKit.panel({
		name = "OutCard",
		size = DeathScreenConfig.OUT_CARD_SIZE,
		variant = "panel",
		parent = screenGui :: Instance,
	})
	outCard.gui.AnchorPoint = Vector2.new(0.5, 0.5)
	outCard.gui.Position = DeathScreenConfig.OUT_CARD_POSITION
	outCard.gui.Visible = false
	local outScale = Instance.new("UIScale")
	outScale.Parent = outCard.gui
	local outTitle = HudKit.label({
		name = "Title",
		text = Locale.text(DeathScreenConfig.OUT_TEXT),
		size = DeathScreenConfig.OUT_TITLE_TEXT_SIZE,
		autoLocalize = false,
	})
	outTitle.Parent = outCard.face
	HudKit.fitText(outTitle, DeathScreenConfig.OUT_TITLE_TEXT_SIZE)
	local outLine = HudKit.label({
		name = "Watching",
		size = DeathScreenConfig.OUT_LINE_TEXT_SIZE,
		color = DeathScreenConfig.OUT_LINE_COLOR,
		autoLocalize = false,
	})
	outLine.Position = UDim2.new(0, DeathScreenConfig.OUT_INSET, DeathScreenConfig.OUT_TITLE_SHARE, 0)
	outLine.Size = UDim2.new(1, -DeathScreenConfig.OUT_INSET * 2, 1 - DeathScreenConfig.OUT_TITLE_SHARE, -DeathScreenConfig.OUT_INSET / 2)
	outLine.Parent = outCard.face
	HudKit.fitText(outLine, DeathScreenConfig.OUT_LINE_TEXT_SIZE)

	local deathTime: number? = nil
	local countdownTask: thread? = nil

	local handle: DeathScreen = {
		screenGui = screenGui,
		hide = function(_self: DeathScreen)
			overlay.Visible = false
			outCard.gui.Visible = false
			deathTime = nil
			if countdownTask then
				task.cancel(countdownTask)
				countdownTask = nil
			end
		end,
		showOut = function(self: DeathScreen, watching: string?)
			self:hide()
			-- Alone, the first line has the card to itself.
			local share = if watching then DeathScreenConfig.OUT_TITLE_SHARE else 1
			outTitle.Position = UDim2.fromOffset(DeathScreenConfig.OUT_INSET, 0)
			outTitle.Size = UDim2.new(1, -DeathScreenConfig.OUT_INSET * 2, share, 0)
			outLine.Visible = watching ~= nil
			if watching then
				outLine.Text = Locale.format(DeathScreenConfig.WATCHING_FORMAT, { watching })
			end
			outCard.gui.Visible = true
		end,
		setTouch = function(_self: DeathScreen, isTouch: boolean)
			outScale.Scale = if isTouch then DeathScreenConfig.OUT_TOUCH_SCALE else 1
		end,
		show = function(self: DeathScreen, respawnTime: number)
			self:hide()
			overlay.Visible = true
			deathTime = os.clock()

			countdownTask = task.spawn(function()
				local remaining = respawnTime
				while remaining > 0 and overlay.Visible do
					countdown.Text = Locale.format(DeathScreenConfig.RESPAWN_FORMAT, { math.ceil(remaining) })
					task.wait(DeathScreenConfig.TICK_SEC)
					remaining = respawnTime - (os.clock() - (deathTime :: number))
				end
				if overlay.Visible then
					countdown.Text = Locale.text(DeathScreenConfig.RESPAWN_NOW_TEXT)
				end
			end)
		end,
		destroy = function(self: DeathScreen)
			self:hide()
			self.screenGui:Destroy()
		end,
	}

	return handle
end

return DeathScreenBuilder
