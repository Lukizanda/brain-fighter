-- Lobby trophy plates: a sloped timber rail along the front of the trophy cabinet with
-- a brass-edged blank card under each of its three large cups (wiki/design/
-- leaderboards.md). The game names the all-time champions on them: the client finds
-- `Card_1` to `Card_3` by name (src/client/Leaderboards/ChampionConfig.luau), so keep
-- those names. `Card_1` is the reader's left.
-- The cabinet itself is furniture.luau's: if it moves, change CABINET here too.
-- Run: return require(game.ServerStorage.LevelArtRun:Clone())("lobby/trophy_plates.luau")
local ART = require(game.ServerStorage.LevelArtPrelude:Clone())

local PASS = "Lobby_TrophyPlates"
local V3 = Vector3.new

-- furniture.luau: the cabinet's origin, on the boards, its front (local -Z) facing east.
-- Local +x is the reader's left.
local BOARD_TOP = 0.15
local CABINET = CFrame.new(-698.4, ART.LOBBY_FLOOR_Y + BOARD_TOP, 59) * CFrame.Angles(0, math.rad(-90), 0)
local CUPS_X = { 4.3, 0, -4.3 }

-- The rail sits over the cabinet's doors (top at 2.45) against its base (front at
-- -1.7). Low enough that the cups show whole from a player's camera.
local RAIL_BOTTOM, RAIL_TOP = 2.48, 3.28
local RAIL_BACK, RAIL_FRONT = -1.69, -2.64
local RAIL_HALF = 6.9

local BRASS = V3(4.16, 1.14, 0.06)
local CARD = V3(4, 1, 0.06)
local BRASS_SINK = 0.01 -- into the rail, so no face is shared
local CARD_PROUD = 0.03 -- over the brass

-- A player's belly would reach through the rail without it.
local COLLIDER_BACK = -1.9

return ART.lobbyPass(PASS, function(folder)
	local model = Instance.new("Model")
	model.Name = "TrophyPlates"
	model.Parent = folder

	local rise, run = RAIL_TOP - RAIL_BOTTOM, RAIL_BACK - RAIL_FRONT
	local middle = CABINET * CFrame.new(0, (RAIL_TOP + RAIL_BOTTOM) / 2, (RAIL_BACK + RAIL_FRONT) / 2)
	-- a wedge is high toward its +Z, which is the cabinet
	ART.prim(model, { role = "GymTimberDark", name = "Rail", shape = "Wedge", size = V3(RAIL_HALF * 2, rise, run), cf = middle })

	-- the slope's own space: +Y up the slope, -Z out of it
	local slope = middle * CFrame.Angles(math.atan2(run, rise), 0, 0)
	for i, x in CUPS_X do
		local brassOut = BRASS.Z / 2 - BRASS_SINK
		local cardOut = BRASS.Z - BRASS_SINK + CARD_PROUD - CARD.Z / 2
		ART.prim(model, { role = "CabinetBrass", name = "Brass", size = BRASS, cf = slope * CFrame.new(x, 0, -brassOut) })
		ART.prim(model, { role = "GymLine", name = "Card_" .. i, size = CARD, cf = slope * CFrame.new(x, 0, -cardOut) })
	end

	ART.lobbyCollide(
		folder,
		"TrophyPlates",
		CABINET * CFrame.new(0, RAIL_TOP / 2, (RAIL_FRONT + COLLIDER_BACK) / 2),
		V3(RAIL_HALF * 2, RAIL_TOP, COLLIDER_BACK - RAIL_FRONT)
	)
end)
