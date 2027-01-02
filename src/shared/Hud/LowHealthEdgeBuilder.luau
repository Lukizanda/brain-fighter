--!strict

----------------------------------------------------------------------
-- LowHealthEdgeBuilder
----------------------------------------------------------------------
-- View-only builder for the red edges of low health, for a player whose eyes
-- are on the letters and not on the heart. LowHealthGui drives it and puts it
-- under the rest of the HUD, so it never tints a mana colour.
----------------------------------------------------------------------

local TweenService = game:GetService("TweenService")

local C = require(script.Parent.LowHealthEdgeConfig)
local LowHealth = require(script.Parent.LowHealth)

export type LowHealthEdge = {
	screenGui: ScreenGui,
	-- `isStill`: show it without the pulse (reduced effects).
	setLow: (self: LowHealthEdge, isLow: boolean, isStill: boolean) -> (),
	destroy: (self: LowHealthEdge) -> (),
}

local LowHealthEdgeBuilder = {}

-- Each edge: the corner it hangs from, its size and the way its red fades.
local EDGES: { { name: string, anchor: Vector2, size: UDim2, rotation: number } } = {
	{ name = "Left", anchor = Vector2.new(0, 0), size = UDim2.fromScale(C.DEPTH_X, 1), rotation = 0 },
	{ name = "Right", anchor = Vector2.new(1, 0), size = UDim2.fromScale(C.DEPTH_X, 1), rotation = 180 },
	{ name = "Top", anchor = Vector2.new(0, 0), size = UDim2.fromScale(1, C.DEPTH_Y), rotation = 90 },
	{ name = "Bottom", anchor = Vector2.new(0, 1), size = UDim2.fromScale(1, C.DEPTH_Y), rotation = 270 },
}

function LowHealthEdgeBuilder.build(): LowHealthEdge
	local screenGui = Instance.new("ScreenGui")
	screenGui.Name = "LowHealthGui"
	screenGui.ResetOnSpawn = false
	screenGui.IgnoreGuiInset = true

	local edges: { Frame } = {}
	for _, spec in EDGES do
		local edge = Instance.new("Frame")
		edge.Name = spec.name
		edge.AnchorPoint = spec.anchor
		edge.Position = UDim2.fromScale(spec.anchor.X, spec.anchor.Y)
		edge.Size = spec.size
		edge.BackgroundColor3 = C.COLOR
		edge.BorderSizePixel = 0
		edge.Active = false
		edge.Visible = false
		local fade = Instance.new("UIGradient")
		fade.Rotation = spec.rotation
		fade.Transparency = NumberSequence.new(0, 1)
		fade.Parent = edge
		edge.Parent = screenGui
		table.insert(edges, edge)
	end

	local beats: { Tween } = {}
	local lowState: string? = nil
	local function stopBeats()
		for _, beat in beats do
			beat:Cancel()
		end
		table.clear(beats)
	end

	local handle = { screenGui = screenGui } :: LowHealthEdge

	function handle:setLow(isLow: boolean, isStill: boolean)
		local state = LowHealth.stateOf(isLow, isStill)
		if state == lowState then
			return
		end
		lowState = state
		stopBeats()
		for _, edge in edges do
			edge.Visible = isLow
			edge.BackgroundTransparency = if isStill then C.TRANSPARENCY_STILL else C.TRANSPARENCY_FAINT
			if state == "Beating" then
				local beat = TweenService:Create(edge, LowHealth.BEAT, { BackgroundTransparency = C.TRANSPARENCY })
				table.insert(beats, beat)
				beat:Play()
			end
		end
	end

	function handle:destroy()
		stopBeats()
		screenGui:Destroy()
	end

	return handle
end

return LowHealthEdgeBuilder
