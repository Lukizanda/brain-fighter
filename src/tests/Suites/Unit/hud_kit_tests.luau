--!strict

----------------------------------------------------------------------
-- hud_kit_tests — the HUD draws from one vocabulary
----------------------------------------------------------------------
-- HudTheme is complete and self-consistent (no text under the floor, every
-- variant has its four colours), HudKit builds what it says (a panel has
-- an ink rim and an edge, a button presses and disables, display text
-- carries the stroke), and no HUD config names a font outside the theme.
--
-- NOT covered: how any of it looks. That is a capture on the gym wall
-- (wiki/design/ui-visual-direction.md § Rough stages).
----------------------------------------------------------------------

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local DashButtonConfig = require(ReplicatedStorage.Shared.Hud.DashButtonConfig)
local HudConstants = require(ReplicatedStorage.Shared.Hud.HudConstants)
local HudKit = require(ReplicatedStorage.Shared.Hud.HudKit)
local HudTheme = require(ReplicatedStorage.Shared.Hud.HudTheme)
local SpellMenuConfig = require(ReplicatedStorage.Shared.Hud.SpellMenuConfig)

local CONFIG_SUFFIX = "Config"
local STROKE_NAME = "InkStroke"
-- A 390 px tall phone in landscape, less the 58 px top bar.
local SHORT_PHONE_HEIGHT = 332
local SPELL_CIRCLES = 3
local FLOAT_EPSILON = 1e-4

-- Walks a config table for Enum.Font values, one level of nesting deep
-- (per-colour and per-attack sub-tables).
local function fontsIn(value: any, out: { Enum.Font }, depth: number)
	if typeof(value) == "EnumItem" and value.EnumType == Enum.Font then
		table.insert(out, value :: Enum.Font)
	elseif type(value) == "table" and depth > 0 then
		for _, child in value do
			fontsIn(child, out, depth - 1)
		end
	end
end

return {
	name = "hud_kit_tests",

	verify = function(): (boolean, string?)
		local problems: { string } = {}
		local function check(condition: any, message: string)
			if not condition then
				table.insert(problems, message)
			end
		end

		-- The theme.
		for name, size in (HudTheme.TYPE :: any) :: { [string]: number } do
			check(size >= HudTheme.MIN_TEXT_SIZE, `TYPE.{name} = {size} is under the floor`)
		end
		for name, variant in HudTheme.VARIANTS do
			for _, key in { "top", "body", "edge", "text" } do
				check(typeof((variant :: any)[key]) == "Color3", `variant {name} has no {key}`)
			end
		end
		check(HudTheme.textStrokeFor(HudTheme.TYPE.CAPTION) >= HudTheme.STROKE.TEXT_SMALL, "small text loses its stroke")
		check(HudTheme.textStrokeFor(HudTheme.TYPE.TITLE) <= HudTheme.STROKE.TEXT, "title stroke over the cap")

		-- A label.
		local label = HudKit.label({ text = "ABSORB", size = HudTheme.TYPE.HEADLINE })
		check(label.Font == HudTheme.FONT.DISPLAY, "label is not in the display face")
		local stroke = label:FindFirstChild(STROKE_NAME)
		check(stroke ~= nil and stroke:IsA("UIStroke") and (stroke :: UIStroke).Color == HudTheme.COLOR.INK, "label has no ink stroke")
		HudKit.styleText(label, { size = HudTheme.TYPE.CAPTION })
		check(#label:GetChildren() == 1, "restyling a label stacked a second stroke")
		label:Destroy()

		-- A panel.
		local panel = HudKit.panel({ size = UDim2.fromOffset(200, 60), variant = "card" })
		check(panel.face:FindFirstChild(STROKE_NAME) ~= nil, "panel face has no ink rim")
		check(panel.edge.Visible and panel.edge.BackgroundColor3 == HudTheme.COLOR.CARD_EDGE, "panel edge is not the card edge")
		check(panel.face.Size.Y.Offset == -HudTheme.EDGE.PANEL, "face does not leave room for the edge")
		local flat = HudKit.panel({ edge = 0 })
		check(not flat.edge.Visible, "a flat panel still shows an edge")
		flat:destroy()
		panel:destroy()

		-- A button.
		local fired = 0
		local button = HudKit.button({ text = "GO", variant = "primary", size = UDim2.fromOffset(160, 60) })
		local conn = button.activated:Connect(function()
			fired += 1
		end)
		check(button.button.Size == UDim2.fromScale(1, 1), "press target does not cover the footprint")
		check(button.label.TextColor3 == HudTheme.COLOR.TEXT, "primary text colour wrong")
		button:setEnabled(false)
		check(button.panel.face.BackgroundColor3 == HudTheme.COLOR.DISABLED, "disabled button keeps its colour")
		check(button.label.TextColor3 == HudTheme.COLOR.DISABLED_TEXT, "disabled button keeps its text colour")
		button:setEnabled(true)
		check(button.panel.face.BackgroundColor3 == HudTheme.COLOR.GOLD_TOP, "re-enabled button did not get gold back")
		button:setVariant("danger")
		check(button.panel.edge.BackgroundColor3 == HudTheme.COLOR.DANGER_EDGE, "variant switch missed the edge")
		conn:Disconnect()
		button:destroy()
		check(fired == 0, "button fired with nobody pressing")

		-- A scoreboard.
		local board = HudKit.scoreboard({ caption = "TIME", text = "2:48" })
		check(board.value.Font == HudTheme.FONT.SCOREBOARD, "scoreboard digits not in the scoreboard face")
		check(board.value.TextColor3 == HudTheme.COLOR.LED, "scoreboard digits not LED amber")
		check(board.caption ~= nil and (board.caption :: TextLabel).Text == "TIME", "scoreboard lost its caption")
		board:setColor(HudTheme.COLOR.CRITICAL)
		check(board.glow.Color == HudTheme.COLOR.CRITICAL, "scoreboard glow did not follow the colour")
		board:destroy()

		-- A slot.
		local slot = HudKit.slot()
		-- The engine keeps it as a 32-bit float.
		check(math.abs(slot.BackgroundTransparency - HudTheme.TRANSPARENCY.SLOT) < FLOAT_EPSILON, "slot is opaque")

		-- Fitted text follows the scale above it, in real pixels.
		local scaled = Instance.new("Frame")
		local uiScale = Instance.new("UIScale")
		uiScale.Scale = 0.5
		uiScale.Parent = scaled
		local fitted = HudKit.label()
		fitted.Parent = scaled
		HudKit.fitText(fitted, HudTheme.TYPE.LABEL)
		local limit = fitted:FindFirstChildOfClass("UITextSizeConstraint")
		check(limit ~= nil and limit.MaxTextSize == HudTheme.TYPE.LABEL / 2, "fitted text ignores the UIScale")
		scaled:Destroy()
		slot:Destroy()

		-- The touch column (circles, DASH, the lift over the jump button) fits
		-- a short phone, and the TopRight stack stands clear of it.
		local column = HudConstants.REGIONS.BottomRight
		local height = SPELL_CIRCLES * SpellMenuConfig.PANEL_DIAMETER
			+ (SPELL_CIRCLES - 1) * SpellMenuConfig.BUTTON_GAP
			+ column.stackPadding + DashButtonConfig.SIZE.Y.Offset - column.Position.Y.Offset
		local scale = math.max(SHORT_PHONE_HEIGHT / HudConstants.REFERENCE_HEIGHT, HudConstants.MIN_SCALE)
		check(height * scale <= SHORT_PHONE_HEIGHT, `the touch column is {height * scale} px on a {SHORT_PHONE_HEIGHT} px screen`)
		check(
			HudConstants.REGIONS.TopRight.touchPosition.X.Offset <= column.Position.X.Offset - SpellMenuConfig.PANEL_DIAMETER,
			"the TopRight stack overlaps the touch column"
		)

		-- Every config draws from the theme's fonts.
		local allowed: { [Enum.Font]: boolean } = {}
		for _, font in HudTheme.ALLOWED_FONTS do
			allowed[font] = true
		end
		for _, child in ReplicatedStorage.Shared.Hud:GetChildren() do
			if child:IsA("ModuleScript") and string.sub(child.Name, -#CONFIG_SUFFIX) == CONFIG_SUFFIX then
				local ok, config = pcall(require, child)
				if ok and type(config) == "table" then
					local fonts: { Enum.Font } = {}
					fontsIn(config, fonts, 2)
					for _, font in fonts do
						check(allowed[font] == true, `{child.Name} names {font.Name}, which is not a theme font`)
					end
				end
			end
		end

		if #problems > 0 then
			return false, table.concat(problems, "; ")
		end
		return true, nil
	end,
}
