--!strict

----------------------------------------------------------------------
-- BlockHoverGlow
----------------------------------------------------------------------
-- The soft light behind the letter block under the pointer: white where it
-- meets the ball, the block's mana colour as it fades out.
--
-- One glow, moved from block to block. It sits at the block's centre, so
-- the ball hides its middle and only the falloff shows, and walls and
-- nearer blocks cover it as they should. Client-local: it lives under our
-- own PlayerGui and nobody else sees it. Numbers are in BlockTapConfig.
----------------------------------------------------------------------

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local BlockTapConfig = require(ReplicatedStorage.Shared.BlockShoot.BlockTapConfig)

local C = BlockTapConfig
local WHITE = Color3.new(1, 1, 1)
local CENTER = UDim2.fromScale(0.5, 0.5)
local CENTER_ANCHOR = Vector2.new(0.5, 0.5)

local BlockHoverGlow = {}
BlockHoverGlow.__index = BlockHoverGlow

export type Glow = typeof(setmetatable({} :: {
	gui: BillboardGui,
	disc: Frame,
	gradient: UIGradient,
	shownAt: number,
	ready: boolean?,
	tint: Color3?,
}, BlockHoverGlow))

function BlockHoverGlow.new(parent: Instance): Glow
	local gui = Instance.new("BillboardGui")
	gui.Name = "BlockHoverGlow"
	gui.LightInfluence = 0
	gui.AlwaysOnTop = false
	gui.Active = false
	gui.Enabled = false
	gui.ResetOnSpawn = false

	local disc = Instance.new("Frame")
	disc.AnchorPoint = CENTER_ANCHOR
	disc.Position = CENTER
	disc.BackgroundColor3 = WHITE
	disc.BorderSizePixel = 0
	disc.Parent = gui

	local gradient = Instance.new("UIGradient")
	gradient.Type = Enum.GradientType.Radial
	gradient.Parent = disc

	gui.Parent = parent
	return setmetatable({
		gui = gui, disc = disc, gradient = gradient, shownAt = 0, ready = nil, tint = nil,
	}, BlockHoverGlow) :: any
end

function BlockHoverGlow.hide(self: Glow)
	self.gui.Enabled = false
	self.gui.Adornee = nil
end

-- Call every frame while a block is under the pointer. `ready` false means
-- it cannot be popped right now: a smaller shade in `tint`, with no white.
function BlockHoverGlow.show(self: Glow, body: BasePart, tint: Color3, ready: boolean)
	if self.gui.Adornee ~= body then
		self.gui.Adornee = body
		self.gui.Enabled = true
		self.shownAt = os.clock()
	end

	-- Rebuilding a gradient is the costly part, so only on a change.
	if self.tint ~= tint or self.ready ~= ready then
		self.tint = tint
		self.ready = ready
		local inner = if ready then tint:Lerp(WHITE, C.GLOW_INNER_LIGHTEN) else tint
		self.gradient.Color = ColorSequence.new({
			ColorSequenceKeypoint.new(0, inner),
			ColorSequenceKeypoint.new(C.GLOW_INNER_TIME, inner),
			ColorSequenceKeypoint.new(C.GLOW_TINT_TIME, tint),
			ColorSequenceKeypoint.new(1, tint),
		})
		self.gradient.Transparency = if ready then C.GLOW_READY_TRANSPARENCY else C.GLOW_DENIED_TRANSPARENCY
	end

	-- Studs so it scales with the ball, plus pixels so a far one still shows.
	local studs = body.Size.X * (if ready then C.GLOW_READY_BALL_WIDTHS else C.GLOW_DENIED_BALL_WIDTHS)
	self.gui.Size = UDim2.new(studs, C.GLOW_EXTRA_PIXELS, studs, C.GLOW_EXTRA_PIXELS)

	local alpha = math.min((os.clock() - self.shownAt) / C.GLOW_GROW_SEC, 1)
	local eased = 1 - (1 - alpha) * (1 - alpha)
	local scale = C.GLOW_START_SCALE + (1 - C.GLOW_START_SCALE) * eased
	self.disc.Size = UDim2.fromScale(scale, scale)
end

return BlockHoverGlow
