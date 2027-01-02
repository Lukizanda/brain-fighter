--!strict

----------------------------------------------------------------------
-- SuddenDeathBuilder
----------------------------------------------------------------------
-- View only: the SUDDEN DEATH banner with its rule on it. SuddenDeathGui
-- says when.
----------------------------------------------------------------------

local C = require(script.Parent.SuddenDeathConfig)
local HudKit = require(script.Parent.HudKit)
local Locale = require(script.Parent.Parent.Localization.Locale)

export type SuddenDeath = {
	screenGui: ScreenGui,
	-- The banner pops in.
	show: (self: SuddenDeath) -> (),
	hide: (self: SuddenDeath) -> (),
	setTouch: (self: SuddenDeath, isTouch: boolean) -> (),
	destroy: (self: SuddenDeath) -> (),
}

local CENTRE = Vector2.new(0.5, 0.5)

local SuddenDeathBuilder = {}

function SuddenDeathBuilder.build(): SuddenDeath
	local screenGui = Instance.new("ScreenGui")
	screenGui.Name = C.GUI_NAME
	screenGui.ResetOnSpawn = false
	screenGui.IgnoreGuiInset = true
	screenGui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling

	local group = Instance.new("Frame")
	group.Name = "Announcement"
	group.AnchorPoint = CENTRE
	group.Position = C.BANNER_POSITION
	group.Size = C.BANNER_SIZE
	group.BackgroundTransparency = 1
	group.Visible = false
	group.Parent = screenGui
	local touchScale = Instance.new("UIScale")
	touchScale.Parent = group

	local banner = HudKit.panel({
		name = "Banner",
		variant = "danger",
		radius = C.BANNER_RADIUS,
		size = UDim2.fromScale(1, 1),
		parent = group :: Instance,
	})
	banner.gui.AnchorPoint = CENTRE
	banner.gui.Position = UDim2.fromScale(CENTRE.X, CENTRE.Y)
	banner.gui.Rotation = C.BANNER_TILT_DEG
	local title = HudKit.label({
		name = "Title",
		text = Locale.text(C.TITLE),
		size = C.TITLE_TEXT_SIZE,
		autoLocalize = false,
	})
	title.Size = UDim2.new(1, -C.TEXT_INSET * 2, C.TITLE_SHARE, 0)
	title.Position = UDim2.fromOffset(C.TEXT_INSET, 0)
	title.Parent = banner.face
	HudKit.fitText(title, C.TITLE_TEXT_SIZE)

	local rule = HudKit.label({
		name = "Rule",
		text = Locale.text(C.RULE),
		size = C.RULE_TEXT_SIZE,
		autoLocalize = false,
	})
	-- On the banner: the boss may have a speech bubble right under it.
	rule.Position = UDim2.new(0, C.TEXT_INSET, C.TITLE_SHARE, -C.RULE_LIFT)
	rule.Size = UDim2.new(1, -C.TEXT_INSET * 2, 1 - C.TITLE_SHARE, 0)
	rule.Parent = banner.face
	HudKit.fitText(rule, C.RULE_TEXT_SIZE)

	return {
		screenGui = screenGui,
		show = function(_self: SuddenDeath)
			group.Visible = true
			HudKit.popIn(banner.gui)
		end,
		hide = function(_self: SuddenDeath)
			group.Visible = false
		end,
		setTouch = function(_self: SuddenDeath, isTouch: boolean)
			touchScale.Scale = if isTouch then C.TOUCH_SCALE else 1
		end,
		destroy = function(_self: SuddenDeath)
			screenGui:Destroy()
		end,
	}
end

return SuddenDeathBuilder
