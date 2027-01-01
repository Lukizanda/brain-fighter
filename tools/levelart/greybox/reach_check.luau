-- Reach check: where can a boosted player get to? Read-only.
--
-- Floods out from a level's spawn pads. From every spot a body can stand on, it
-- is thrown in sixteen directions: a walk off the edge, a running jump, a
-- running jump with an air dash at two moments, and a slow jump. Each landing is
-- a new spot. The body holds its direction all the way, as a player holding W
-- does, and may step up a little at the end of a jump, as a Humanoid does.
-- Sealed gates and breakable cover are taken as whole.
--
-- It returns the falls, sorted by what ends them (a kill volume or nothing),
-- with the jump that did it; the spots with no way back to a spawn pad once the
-- boost is over; and the highest spot on each part, with how it was first reached.
--
-- Run in Edit, one level per call:
--   return require(game.ServerStorage.LevelArtRun:Clone())("greybox/reach_check.luau")
-- Set the `ReachLevel` attribute on ServerStorage first ("Boss", "BotDuel",
-- "Duel1", "Duel2" or "Lobby"); `ReachJump` and `ReachSpeed` override the body.
-- Two more, for the boss island's exits:
--   `ReachOutside` = true also floods from the lowest return step beyond each
--     sealed gate, as a player shut out does: "no plain way back" is then the
--     test of the return steps;
--   `ReachGate` = "Gate_Stones", "Gate_Spit", "Gate_Overhang" or "Gate_CaveRidge"
--     floods only the ground near that gate, from inside, twice as finely.
-- All are cleared as they are read, so none stays in the place.
-- Done condition: no fall anywhere but into the boss island's three Pit_Kill
-- volumes, no spot without a way back except on a Pit_Floor (deadly ground), and
-- (without `ReachOutside`) nothing listed as past a sealed gate.
-- "stuck" is a body wedged in a corner by the simple slide rule: harmless.
-- Not modelled: the upward fling of a dash into a wall, which the ceilings of
-- greybox/bounds.luau are for.
local CollectionService = game:GetService("CollectionService")
local ServerStorage = game:GetService("ServerStorage")

local V3 = Vector3.new

local function option(name: string, default: any): any
	local value = ServerStorage:GetAttribute(name)
	ServerStorage:SetAttribute(name, nil)
	return if value == nil then default else value
end

-- The body: Flame Cloak's numbers (wiki/design/flame-cloak.md) and GameConfig.DASH.
local RUN_SPEED = option("ReachSpeed", 32)
local JUMP_HEIGHT = option("ReachJump", 12)
local SLOW_SPEED = 10
local PLAIN_SPEED = 16 -- the same player once the boost has run out
local PLAIN_JUMP = 7.2
local DASH_SPEED = 60
local DASH_SEC = 0.2
local ROOT_HEIGHT = 3 -- the root's centre over the floor it stands on
local BODY_RADIUS = 1 -- the root's half width; the legs under it do not collide

local FROM_OUTSIDE = option("ReachOutside", false)
local GATE_NAME = option("ReachGate", nil)
local GATE_RANGE = 45 -- studs: further than a boosted jump and dash carries
local GATE_START_IN = 20 -- studs in front of the gate
-- Ground a sealed gate closes off: these parts, and any floor in a hold zone.
local PAST_GATE = { "^Gate_", "^Ledge_" }
local HOLD_TAG = "GateHoldZone"

local CELL = if GATE_NAME then 1.5 else 3 -- studs between remembered spots
local CELL_Y = 2
local DIRECTIONS = if GATE_NAME then 32 else 16
local STEP = 1 / 30
local MAX_SEC = 5
local STAND_NORMAL = 0.7
local BACK_OFF = 0.05
local SLIDES = 2
local FALL_DEPTH = 130 -- this far under the lowest spawn nothing catches a body
local MAX_SPOTS = 30000
local MAX_LISTED = 14
local PACE_SEC = 0.1 -- work this long between yields

local LEVELS = {
	Boss = { get = function() return workspace.Arena end, spawns = "FFASpawn" },
	Duel1 = { get = function() return workspace.DuelPads.Duel1 end, spawns = "PvPArenaSpawn" },
	Duel2 = { get = function() return workspace.DuelPads.Duel2 end, spawns = "PvPArenaSpawn" },
	Lobby = {
		get = function() return workspace.Lobby end,
		also = function() return workspace.LobbyArt end,
		spawns = "LobbySpawn",
	},
	BotDuel = { get = function() return ServerStorage.ArenaTemplates.BotDuel end, spawns = "PvPArenaSpawn", clone = true },
}

local levelName = option("ReachLevel", "Boss")
local level = assert(LEVELS[levelName], "no such level: " .. tostring(levelName))

local function check(root: Instance, scope: { Instance }): string
	local solid = RaycastParams.new()
	solid.FilterType = Enum.RaycastFilterType.Include
	solid.FilterDescendantsInstances = scope
	solid.RespectCanCollide = true

	local kills, starts, holds = {}, {}, {}
	for _, d in root:GetDescendants() do
		if CollectionService:HasTag(d, "DeathZone") then
			table.insert(kills, d)
		elseif CollectionService:HasTag(d, HOLD_TAG) then
			table.insert(holds, d)
		elseif CollectionService:HasTag(d, level.spawns) then
			table.insert(starts, d.Position + V3(0, d.Size.Y / 2, 0))
		end
	end
	local near: Vector3? = nil
	if GATE_NAME then
		local gate = root:FindFirstChild(GATE_NAME, true) :: BasePart
		local island = gate.Parent :: Instance
		local flat = V3(1, 0, 1)
		local centre = V3(island:GetAttribute("CenterX") :: any, 0, island:GetAttribute("CenterZ") :: any)
		near = gate.Position
		local inward = (centre - gate.Position * flat).Unit
		local from = gate.Position * flat + inward * GATE_START_IN + V3(0, island:GetAttribute("FloorY") :: any, 0)
		starts = { from }
	end
	assert(#starts > 0, "no spawn pads")
	local lowest = math.huge
	for _, s in starts do
		lowest = math.min(lowest, s.Y)
	end

	local function killedBy(pos: Vector3): string?
		for _, kill in kills do
			local l = kill.CFrame:PointToObjectSpace(pos)
			local half = kill.Size / 2
			if math.abs(l.X) <= half.X and math.abs(l.Y) <= half.Y + 1 and math.abs(l.Z) <= half.Z then
				return kill.Name
			end
		end
		return nil
	end

	local gravity = workspace.Gravity
	local jump = math.sqrt(2 * gravity * JUMP_HEIGHT)
	local plainJump = math.sqrt(2 * gravity * PLAIN_JUMP)
	-- name, flat speed, upward speed, when the dash starts, without the boost
	local THROWS = {
		{ "walk", RUN_SPEED, 0, nil },
		{ "jump", RUN_SPEED, jump, nil },
		{ "jump+dash", RUN_SPEED, jump, 0.15 },
		{ "jump+late dash", RUN_SPEED, jump, 0.35 },
		{ "slow jump", SLOW_SPEED, jump, nil },
		{ "plain walk", PLAIN_SPEED, 0, nil, true },
		{ "plain jump", PLAIN_SPEED, plainJump, nil, true },
		{ "plain jump+dash", PLAIN_SPEED, plainJump, 0.15, true },
	}

	local function throw(start: Vector3, dir: Vector3, flat: number, up: number, dashAt: number?): (string, Vector3, string?)
		local pos = start + V3(0, ROOT_HEIGHT, 0)
		local vy = up
		local t = 0
		while t < MAX_SEC do
			local speed = if dashAt and t >= dashAt and t < dashAt + DASH_SEC then DASH_SPEED else flat
			local step = V3(dir.X * speed, vy, dir.Z * speed) * STEP
			local before = pos
			for _ = 0, SLIDES do
				if step.Magnitude < 0.01 then
					break
				end
				local hit = workspace:Spherecast(pos, BODY_RADIUS, step, solid)
				if not hit then
					pos += step
					break
				end
				local moved = math.max(hit.Distance - BACK_OFF, 0)
				-- Off the surface, not only back along the path: a sphere cast is
				-- blind to what the sphere already touches.
				pos += step.Unit * moved + hit.Normal * BACK_OFF
				local rest = step - step.Unit * moved
				step = rest - hit.Normal * math.min(rest:Dot(hit.Normal), 0)
				if hit.Normal.Y < -STAND_NORMAL then
					vy = math.min(vy, 0)
				end
			end
			-- So that no wall is ever passed: the centre's own line must be clear.
			if pos ~= before and workspace:Raycast(before, pos - before, solid) then
				pos = before
				vy = 0
			end
			if vy <= 0 then
				local under = workspace:Raycast(pos, V3(0, -ROOT_HEIGHT - 0.1, 0), solid)
				if under and under.Normal.Y > STAND_NORMAL then
					return "land", under.Position, under.Instance.Name
				end
			end
			local kill = killedBy(pos)
			if kill then
				return "kill", pos, kill
			end
			if pos.Y < lowest - FALL_DEPTH then
				return "open sky", pos, nil
			end
			vy -= gravity * STEP
			t += STEP
		end
		return "stuck", pos, nil
	end

	local seen: { [string]: boolean } = {}
	local queue: { { at: Vector3, on: string, key: string } } = {}
	-- Which spots lead to a spot without the boost, for the way back.
	local cameFrom: { [string]: { string } } = {}
	local firstTo: { [string]: string } = {}
	local heldBy: { [string]: string } = {} -- hold zone -> how it was first entered
	local highest: { [string]: Vector3 } = {}
	local function visit(at: Vector3, on: string, how: string): string
		local key = string.format("%d,%d,%d", at.X // CELL, at.Y // CELL_Y, at.Z // CELL)
		if seen[key] or #queue >= MAX_SPOTS or (near and ((at - near) * V3(1, 0, 1)).Magnitude > GATE_RANGE) then
			return key
		end
		seen[key] = true
		table.insert(queue, { at = at, on = on, key = key })
		firstTo[on] = firstTo[on] or how
		for _, hold in holds do
			local l = hold.CFrame:PointToObjectSpace(at + V3(0, ROOT_HEIGHT, 0))
			local half = hold.Size / 2
			if math.abs(l.X) <= half.X and math.abs(l.Y) <= half.Y and math.abs(l.Z) <= half.Z then
				heldBy[hold.Name] = heldBy[hold.Name] or string.format("%s, at %s (%.0f, %.1f, %.0f)", how, on, at.X, at.Y, at.Z)
			end
		end
		local best = highest[on]
		if not best or at.Y > best.Y then
			highest[on] = at
		end
		return key
	end
	local homes = {}
	for _, s in starts do
		table.insert(homes, visit(s, "spawn", "start"))
	end
	if FROM_OUTSIDE then
		for _, d in root:GetDescendants() do
			if d:IsA("BasePart") and d.Name:match("^Ledge_Return_.*_1$") then
				visit(d.Position + V3(0, d.Size.Y / 2, 0), d.Name, "start outside")
			end
		end
	end

	local tally, listed = {}, {}
	local clock = os.clock()
	local head = 1
	while head <= #queue do
		local spot = queue[head]
		head += 1
		for d = 0, DIRECTIONS - 1 do
			local angle = d / DIRECTIONS * math.pi * 2
			local dir = V3(math.cos(angle), 0, math.sin(angle))
			for _, case in THROWS do
				local result, at, on = throw(spot.at, dir, case[2], case[3], case[4])
				if result == "land" then
					local key = visit(at, on :: string, string.format("%s from %s (%.0f, %.1f, %.0f)",
						case[1], spot.on, spot.at.X, spot.at.Y, spot.at.Z))
					if case[5] then
						cameFrom[key] = cameFrom[key] or {}
						table.insert(cameFrom[key], spot.key)
					end
				else
					local key = result .. " " .. (on or "")
					tally[key] = (tally[key] or 0) + 1
					local lines = listed[key] or {}
					listed[key] = lines
					-- One line per part jumped from: the list stays readable.
					if not lines[spot.on] then
						lines[spot.on] = string.format(
							"  %s: %s from %s (%.0f, %.1f, %.0f) ended (%.0f, %.1f, %.0f)",
							key, case[1], spot.on, spot.at.X, spot.at.Y, spot.at.Z, at.X, at.Y, at.Z
						)
					end
				end
			end
		end
		if os.clock() - clock > PACE_SEC then
			task.wait()
			clock = os.clock()
		end
	end

	local out = { string.format("%s: %d spots, run %g, jump %g%s", if GATE_NAME then GATE_NAME else levelName, #queue, RUN_SPEED, JUMP_HEIGHT,
		if #queue >= MAX_SPOTS then " (stopped at the limit)" else "") }
	for key, count in tally do
		table.insert(out, string.format("%s x%d", key, count))
		local n = 0
		for _, line in listed[key] do
			n += 1
			if n <= MAX_LISTED then
				table.insert(out, line)
			end
		end
	end
	-- Stranded: spots from which no plain jump leads back to a spawn pad.
	local canReturn: { [string]: boolean } = {}
	while #homes > 0 do
		local key = table.remove(homes) :: string
		if not canReturn[key] then
			canReturn[key] = true
			for _, from in cameFrom[key] or {} do
				table.insert(homes, from)
			end
		end
	end
	local stranded, where = 0, {}
	for _, spot in queue do
		if not canReturn[spot.key] then
			stranded += 1
			where[spot.on] = where[spot.on] or string.format("  %s (%.0f, %.1f, %.0f)", spot.on, spot.at.X, spot.at.Y, spot.at.Z)
		end
	end
	table.insert(out, "no plain way back from " .. stranded .. " spots")
	for _, line in where do
		table.insert(out, line)
	end
	for on, how in firstTo do
		for _, pattern in PAST_GATE do
			if on:match(pattern) then
				table.insert(out, string.format("past a sealed gate: on %s, first by %s", on, how))
			end
		end
	end
	for hold, how in heldBy do
		table.insert(out, string.format("past a sealed gate: in %s, first by %s", hold, how))
	end
	local tops = {}
	for on, at in highest do
		table.insert(tops, { on = on, at = at })
	end
	table.sort(tops, function(a, b)
		return a.at.Y > b.at.Y
	end)
	table.insert(out, "highest spot on each part, over the lowest spawn:")
	for i = 1, math.min(#tops, 45) do
		local top = tops[i]
		table.insert(out, string.format("  %+.1f %s (%.0f, %.0f), first by %s",
			top.at.Y - lowest, top.on, top.at.X, top.at.Z, firstTo[top.on]))
	end
	return table.concat(out, "\n")
end

local root: Instance = level.get()
if not level.clone then
	local scope = { root }
	if level.also then
		table.insert(scope, level.also())
	end
	return check(root, scope)
end
-- A template has to stand in the Workspace to be raycast.
local copy = root:Clone()
copy.Name = "ReachCheckCopy"
copy.Parent = workspace
local ok, result = pcall(check, copy, { copy })
copy:Destroy()
if not ok then
	error(result, 0)
end
return result
