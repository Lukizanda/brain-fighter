-- Lobby noticeboards: one on the north wall for this week's rankings and the same one
-- on the south wall for the all-time ones (wiki/design/leaderboards.md, option B). A
-- timber frame, slate-blue felt and three blank papers on pins. The game draws every
-- letter: the client finds `Felt` and `Paper_1` to `Paper_3` in each model by name
-- (src/client/Leaderboards/NoticeboardConfig.luau), so keep those names and the models'.
-- Run: return require(game.ServerStorage.LevelArtRun:Clone())("lobby/noticeboard.luau")
local ART = require(game.ServerStorage.LevelArtPrelude:Clone())

local PASS = "Lobby_Noticeboard"
local V3 = Vector3.new
local FY = ART.LOBBY_FLOOR_Y

-- Each hangs on the wall's collision face, centred on the wall post at x -630.
-- `yaw` turns it to look into the room.
local CENTRE_X = -630
local BOARDS = {
	{ name = "Board_Weekly", wallZ = 96, yaw = 0 },
	{ name = "Board_AllTime", wallZ = -40, yaw = math.pi },
}

-- The board's outside, in its own space: x from its middle, rising toward the reader's
-- left; y over the floor.
local WIDTH, BOTTOM, HEIGHT = 56, 3, 22
local LEFT, RIGHT, TOP = WIDTH / 2, -WIDTH / 2, BOTTOM + HEIGHT

-- Depths are measured into the room from the wall's collision face. The wall posts
-- stand 0.15 proud of it, so the board clears them.
local BACK = 0.2
local FELT_FRONT = 0.5
local PAPER_BACK, PAPER_FRONT = 0.48, 0.58 -- a hair into the felt, so no face is shared
local FRAME_FRONT = 0.78

local FRAME_W = 0.6
local FELT_TUCK = 0.1 -- how far the felt runs behind the frame

local PAPERS = 3
local PAPER_GAP = 0.72 -- between papers, and from a paper to the frame
local PAPER_TOP = 2.85 -- below the board's top: the title stands in this strip
local PAPER_H = 18.25
local PAPER_W = (WIDTH - 2 * FRAME_W - (PAPERS + 1) * PAPER_GAP) / PAPERS

local PIN_D, PIN_LEN = 0.52, 0.3
local PIN_DROP = 0.1 -- the pin's centre under the paper's top edge

-- To the top of the wall: nobody walks into the board, and nobody stands on it.
local COLLIDER_TOP = 34

local function buildBoard(folder: Instance, name: string, wall: CFrame)
	local model = Instance.new("Model")
	model.Name = name
	model.Parent = folder

	-- x from the board's middle, y over the floor, n from the wall into the room.
	local function at(x: number, y: number, n: number): CFrame
		return wall * CFrame.new(x, y, -n)
	end
	local function box(role: string, x0: number, x1: number, y0: number, y1: number, n0: number, n1: number, part: string)
		ART.prim(model, {
			role = role,
			name = part,
			size = V3(math.abs(x1 - x0), y1 - y0, n1 - n0),
			cf = at((x0 + x1) / 2, (y0 + y1) / 2, (n0 + n1) / 2),
		})
	end

	local tuck = FRAME_W - FELT_TUCK
	box("GymVinyl", LEFT - tuck, RIGHT + tuck, BOTTOM + tuck, TOP - tuck, BACK + 0.02, FELT_FRONT, "Felt")

	-- rails across the whole width, stiles between them
	box("GymTimber", LEFT, RIGHT, TOP - FRAME_W, TOP, BACK, FRAME_FRONT, "Frame_Top")
	box("GymTimber", LEFT, RIGHT, BOTTOM, BOTTOM + FRAME_W, BACK, FRAME_FRONT, "Frame_Bottom")
	box("GymTimber", LEFT, LEFT - FRAME_W, BOTTOM + FRAME_W, TOP - FRAME_W, BACK, FRAME_FRONT, "Frame_Side")
	box("GymTimber", RIGHT + FRAME_W, RIGHT, BOTTOM + FRAME_W, TOP - FRAME_W, BACK, FRAME_FRONT, "Frame_Side")

	local paperTop = TOP - PAPER_TOP
	for i = 1, PAPERS do
		local left = LEFT - FRAME_W - PAPER_GAP * i - PAPER_W * (i - 1)
		box("GymLine", left, left - PAPER_W, paperTop - PAPER_H, paperTop, PAPER_BACK, PAPER_FRONT, "Paper_" .. i)
		ART.prim(model, {
			role = "GymPaint",
			name = "Pin",
			shape = "Cylinder",
			size = V3(PIN_LEN, PIN_D, PIN_D),
			cf = at(left - PAPER_W / 2, paperTop - PIN_DROP, PAPER_FRONT + PIN_LEN / 2 - 0.05) * CFrame.Angles(0, math.pi / 2, 0),
		})
	end

	ART.lobbyCollide(folder, name, at(0, COLLIDER_TOP / 2, FRAME_FRONT / 2), V3(WIDTH, COLLIDER_TOP, FRAME_FRONT))
end

return ART.lobbyPass(PASS, function(folder)
	for _, board in BOARDS do
		buildBoard(folder, board.name, CFrame.new(CENTRE_X, FY, board.wallZ) * CFrame.Angles(0, board.yaw, 0))
	end
end)
