--!strict
----------------------------------------------------------------------
-- GameplayHudGui  (BottomCenter coordinator)
----------------------------------------------------------------------
-- Single source of truth for BottomCenter stacking order.
-- Edit LAYOUT here to reorder the rows: the letters, then ABSORB with the
-- health heart on its left.
----------------------------------------------------------------------

local Players           = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local HealthConstants       = require(ReplicatedStorage.Shared.Health.HealthConstants)
local Logger                = require(ReplicatedStorage.Shared.Core.Logger)
local HudLayoutManager      = require(ReplicatedStorage.Shared.Hud.HudLayoutManager)
local BufferDisplayBuilder  = require(ReplicatedStorage.Shared.Hud.BufferDisplayBuilder)
local Colors = require(ReplicatedStorage.Shared.Core.Colors)
local HealthHeartBuilder    = require(ReplicatedStorage.Shared.Hud.HealthHeartBuilder)
local LowHealth             = require(ReplicatedStorage.Shared.Hud.LowHealth)
local MemorizeButtonBuilder = require(ReplicatedStorage.Shared.Hud.MemorizeButtonBuilder)
local Dictionary            = require(ReplicatedStorage.Shared.Dictionary)
local PlayerSession         = require(script.Parent.Parent.PlayerSession)
local FizzleSound           = require(script.Parent.Parent.FizzleSound)
local EconomyReport         = require(script.Parent.Parent.EconomyReport)
local HudGate = require(ReplicatedStorage.Shared.Hud.HudGate)
local Settings = require(ReplicatedStorage.Shared.Settings)

local log = Logger.new("GameplayHudGui")

-- BottomCenter stacking order (higher is lower on screen). ABSORB is at the
-- bottom: a finger on it covers what is under it, which must not be the letters.
local LAYOUT = {
	TILES  = 1,   -- BufferDisplay (letter tiles)
	ACTION = 2,   -- MemorizeButton, and the health heart in arenas
}
-- Between the heart and ABSORB: wide enough that a thumb on one does not cover
-- the other.
local HEART_GAP = 36

local session = PlayerSession.get()

local display = BufferDisplayBuilder.build({
	onReorder = function(fromIdx: number, toIdx: number)
		session.wordBuffer:reorder(fromIdx, toIdx)
	end,
	onRemove = function(idx: number)
		session.wordBuffer:remove(idx)
	end,
})
local heart = HealthHeartBuilder.build()
local btn = MemorizeButtonBuilder.build()

display.gui.LayoutOrder  = LAYOUT.TILES

-- As big as ABSORB alone, so ABSORB stays centred; the heart hangs off its left.
local actionRow = Instance.new("Frame")
actionRow.Name = "ActionRow"
actionRow.Size = btn.gui.Size
actionRow.BackgroundTransparency = 1
actionRow.LayoutOrder = LAYOUT.ACTION
btn.gui.Parent = actionRow
heart.gui.AnchorPoint = Vector2.new(1, 0.5)
heart.gui.Position = UDim2.new(0, -HEART_GAP, 0.5, 0)
heart.gui.Parent = actionRow

HudLayoutManager:register("BottomCenter", display.gui, HudGate.Policy.Always)
HudLayoutManager:register("BottomCenter", actionRow, HudGate.Policy.Always)
HudGate.bindElement(heart.gui, HudGate.Policy.ArenaOnly)

-- Health adapter: subscribe Humanoid properties and the shield pool → heart,
-- torn down on respawn
local player = Players.LocalPlayer
local healthConnections: { RBXScriptConnection } = {}

local function detachHealth()
	for _, c in healthConnections do c:Disconnect() end
	table.clear(healthConnections)
end

local function attachHealth(character: Model)
	detachHealth()
	local humanoid = character:WaitForChild("Humanoid") :: Humanoid
	local function push()
		heart:setValue(humanoid.Health, humanoid.MaxHealth)
		heart:setLow(LowHealth.isLow(humanoid.Health, humanoid.MaxHealth), Settings.isReducedVfx())
	end
	table.insert(healthConnections, humanoid:GetPropertyChangedSignal("Health"):Connect(push))
	table.insert(healthConnections, humanoid:GetPropertyChangedSignal("MaxHealth"):Connect(push))
	local function pushShield()
		local pool = character:GetAttribute(HealthConstants.SHIELD_ATTRIBUTE)
		heart:setShield(if typeof(pool) == "number" then pool else 0)
	end
	table.insert(healthConnections, character:GetAttributeChangedSignal(HealthConstants.SHIELD_ATTRIBUTE):Connect(pushShield))
	push()
	pushShield()
end

if player.Character then
	attachHealth(player.Character)
end
player.CharacterAdded:Connect(attachHealth)

local function onBufferChanged()
	local tiles = session.wordBuffer:tiles()
	display:setTiles(tiles)
	local size = session.wordBuffer:size()
	-- isSpellable, not isWord: the buffer may hold wildcard tiles, so
	-- "D*G" has to glow as valid on the strength of DOG existing.
	local isValid = size > 0 and Dictionary.isSpellable(session.wordBuffer:asWord())
	display:setValidWordGlow(isValid)
	display:setSparkle(isValid)
	btn:setValidWord(isValid)
	btn:setEnabled(size > 0)
end
onBufferChanged()

session.wordBuffer.changed:Connect(onBufferChanged)
-- A palette switch repaints the tiles in place: same letters, new colours.
Colors.paletteChanged:Connect(function()
	onBufferChanged()
end)

btn.activated:Connect(function()
	local result = EconomyReport.memorize(session)
	btn:flashResult(result.ok)
	if result.ok then
		log:info("Memorized:", result.word)
	else
		FizzleSound.play()
		log:info("Memorize fizzle:", result.reason)
	end
end)

log:info("Initialized")
