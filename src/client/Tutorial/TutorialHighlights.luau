--!strict

----------------------------------------------------------------------
-- TutorialHighlights
----------------------------------------------------------------------
-- The two things that draw the eye in the tutorial room: a ring round the
-- next letter block, and a ring over the HUD button to press. Both are this
-- module's own instances placed over other scripts' things; nothing of
-- theirs is written.
----------------------------------------------------------------------

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Arena = require(ReplicatedStorage.Shared.GameMode.Arena)
local HudConstants = require(ReplicatedStorage.Shared.Hud.HudConstants)
local HudGate = require(ReplicatedStorage.Shared.Hud.HudGate)
local Config = require(ReplicatedStorage.Shared.Hud.TutorialPromptConfig)
local LetterBlocks = require(ReplicatedStorage.Shared.LetterBlocks)
local OrbConstants = require(ReplicatedStorage.Shared.LetterBlocks.OrbConstants)
local Settings = require(ReplicatedStorage.Shared.Settings)

-- The shared HudLayoutManager ScreenGui the targets live in.
local HUD_GUI_NAME = "HudGui"

export type Highlights = {
	-- Glow the block showing `letter` in `arenaId`; nil for none.
	setLetter: (self: Highlights, arenaId: string?, letter: string?) -> (),
	-- Ring the HUD element of this name; nil for none.
	setTarget: (self: Highlights, name: string?) -> (),
	-- Call every frame.
	step: (self: Highlights, dt: number) -> (),
	destroy: (self: Highlights) -> (),
}

local TutorialHighlights = {}

-- A circle or pill outline: `gold` with an `ink` edge outside it.
local function makeRing(name: string, parent: Instance): (Frame, UIStroke, UIStroke)
	local function layer(layerName: string, color: Color3, zIndex: number, into: Instance): (Frame, UIStroke)
		local frame = Instance.new("Frame")
		frame.Name = layerName
		frame.AnchorPoint = Vector2.new(0.5, 0.5)
		frame.Position = UDim2.fromScale(0.5, 0.5)
		frame.Size = UDim2.fromScale(1, 1)
		frame.BackgroundTransparency = 1
		frame.BorderSizePixel = 0
		frame.ZIndex = zIndex
		local corner = Instance.new("UICorner")
		corner.CornerRadius = UDim.new(0.5, 0)
		corner.Parent = frame
		local stroke = Instance.new("UIStroke")
		stroke.Color = color
		stroke.Parent = frame
		frame.Parent = into
		return frame, stroke
	end

	local holder = Instance.new("Frame")
	holder.Name = name
	holder.AnchorPoint = Vector2.new(0.5, 0.5)
	holder.Position = UDim2.fromScale(0.5, 0.5)
	holder.BackgroundTransparency = 1
	holder.Visible = false
	holder.Parent = parent

	local _, edge = layer("Edge", Config.RING_EDGE_COLOR, 1, holder)
	local _, gold = layer("Gold", Config.RING_COLOR, 2, holder)
	return holder, gold, edge
end

function TutorialHighlights.new(): Highlights
	local playerGui = Players.LocalPlayer:WaitForChild("PlayerGui")

	-- No UIScale: positions here are copied straight from AbsolutePosition.
	local overlay = Instance.new("ScreenGui")
	overlay.Name = "TutorialMarkers"
	overlay.ResetOnSpawn = false
	overlay.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
	overlay.DisplayOrder = HudConstants.LAYERS.Hud + 1
	overlay.Parent = playerGui
	HudGate.bindScreenGui(overlay, HudGate.Policy.Always)

	local marker, markerGold, markerEdge = makeRing("Marker", overlay)

	local billboard = Instance.new("BillboardGui")
	billboard.Name = "TutorialLetterGlow"
	-- Not AlwaysOnTop: that does not draw in this game's client view (see
	-- LetterTowTether). The ring is wider than the ball, so nothing hides it.
	billboard.AlwaysOnTop = false
	billboard.Brightness = Config.GLOW_BRIGHTNESS
	billboard.LightInfluence = 0
	billboard.Active = false
	billboard.Enabled = false
	billboard.ResetOnSpawn = false
	billboard.Parent = playerGui

	local glow, glowGold, glowEdge = makeRing("Glow", billboard)
	glow.Visible = true
	local fill = glow:FindFirstChild("Gold") :: Frame
	fill.BackgroundColor3 = Config.RING_COLOR
	fill.BackgroundTransparency = Config.GLOW_FILL_TRANSPARENCY

	local wantedArena: string? = nil
	local wantedLetter: string? = nil
	local targetName: string? = nil
	local target: GuiObject? = nil
	local sinceScan = 0
	local clock = 0

	local function findBody(): BasePart?
		for _, block in CollectionService:GetTagged(LetterBlocks.TAG) do
			if
				Arena.idOf(block) == wantedArena
				and block:GetAttribute(LetterBlocks.LETTER_ATTRIBUTE) == wantedLetter
				and block:IsDescendantOf(workspace)
			then
				local body = block:FindFirstChild(OrbConstants.BODY_NAME)
				if body and body:IsA("BasePart") then
					return body
				end
			end
		end
		return nil
	end

	local function rescan()
		sinceScan = 0
		local body = if wantedLetter then findBody() else nil
		billboard.Adornee = body
		billboard.Enabled = body ~= nil
		if body then
			local studs = body.Size.X * Config.GLOW_BALL_WIDTHS
			billboard.Size = UDim2.fromScale(studs, studs)
		end
	end

	-- 0 to 1 and back, or held at 0 with Reduced effects.
	local function pulse(): number
		if Settings.isReducedVfx() then
			return 0
		end
		return (1 - math.cos(clock * math.pi * 2 * Config.PULSE_HZ)) / 2
	end

	local highlights = {} :: Highlights

	function highlights:setLetter(arenaId: string?, letter: string?)
		wantedArena, wantedLetter = arenaId, letter
		rescan()
	end

	function highlights:setTarget(name: string?)
		if name ~= targetName then
			targetName, target = name, nil
		end
		if not name then
			marker.Visible = false
		end
	end

	function highlights:step(dt: number)
		clock += dt
		sinceScan += dt
		if sinceScan >= Config.GLOW_RESCAN_SEC then
			rescan()
		end

		-- The HUD's scale, so the ring keeps its weight on every screen.
		local scale = math.max(overlay.AbsoluteSize.Y / HudConstants.REFERENCE_HEIGHT, HudConstants.MIN_SCALE)
		local beat = pulse()

		if billboard.Enabled then
			local share = Config.GLOW_RING_SHARE + Config.GLOW_RING_PULSE_SHARE * beat
			glow.Size = UDim2.fromScale(share, share)
			glowGold.Thickness = math.max(Config.GLOW_MIN_THICKNESS, Config.RING_THICKNESS * scale)
			glowEdge.Thickness = glowGold.Thickness + (Config.RING_EDGE_THICKNESS - Config.RING_THICKNESS) * scale
		end

		if not targetName then
			return
		end
		if not (target and target.Parent) then
			local hud = playerGui:FindFirstChild(HUD_GUI_NAME)
			local found = if hud then hud:FindFirstChild(targetName, true) else nil
			target = if found and found:IsA("GuiObject") then found else nil
		end
		if not target then
			marker.Visible = false
			return
		end

		local padding = (Config.RING_PADDING + Config.RING_PULSE * beat) * scale
		local centre = target.AbsolutePosition + target.AbsoluteSize / 2 - overlay.AbsolutePosition
		marker.Position = UDim2.fromOffset(centre.X, centre.Y)
		marker.Size = UDim2.fromOffset(target.AbsoluteSize.X + padding * 2, target.AbsoluteSize.Y + padding * 2)
		markerGold.Thickness = Config.RING_THICKNESS * scale
		markerEdge.Thickness = Config.RING_EDGE_THICKNESS * scale
		marker.Visible = true
	end

	function highlights:destroy()
		billboard:Destroy()
		overlay:Destroy()
	end

	return highlights
end

return TutorialHighlights
