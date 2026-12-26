-- Posed scenes for the game page images. NOT game code and not synced by Rojo.
--
-- Paste into the Studio MCP `execute_luau` tool (Edit datamodel). It builds
-- everything under workspace.__MarketingTemp and returns one line per shot:
--     NAME camX,camY,camZ lookX,lookY,lookZ
-- Run polished_brain.luau first: every Brain here is a copy of its BrainMaster.
-- Shoot the scenes (BOSS, DUEL, HUB) as tiles with stitch.py; shoot the booths
-- as single captures. Every letter block needs to have been on screen once
-- before the capture that counts: block faces draw one frame late.
--
-- When done, remove the folder and never save the place with it:
--     workspace.__MarketingTemp:Destroy()

local ONLY = nil -- e.g. { DUEL = true, HUB = true }; nil builds everything
local TILE_FOV = 35.3 -- camera field of view for every capture

local CHS = game:GetService("ChangeHistoryService")
local RS = game:GetService("ReplicatedStorage")
local Players = game:GetService("Players")
local LetterBlocks = require(RS.Shared.LetterBlocks)

local rec = CHS:TryBeginRecording("Marketing scenes")
local out = {}
local ok, err = pcall(function()
	local root = workspace:FindFirstChild("__MarketingTemp") or Instance.new("Folder")
	root.Name = "__MarketingTemp"
	root.Parent = workspace

	local COLORS = { red = Color3.fromHex("#dc2626"), green = Color3.fromHex("#16a34a"), blue = Color3.fromHex("#2563eb") }
	local LOOKS = {
		a = { skin = Color3.fromRGB(245, 205, 48), torso = Color3.fromRGB(13, 105, 172), legs = Color3.fromRGB(75, 151, 75) },
		b = { skin = Color3.fromRGB(204, 142, 105), torso = Color3.fromRGB(196, 40, 28), legs = Color3.fromRGB(40, 42, 48) },
		c = { skin = Color3.fromRGB(234, 184, 146), torso = Color3.fromRGB(107, 50, 124), legs = Color3.fromRGB(13, 105, 172) },
		d = { skin = Color3.fromRGB(124, 92, 70), torso = Color3.fromRGB(245, 205, 48), legs = Color3.fromRGB(27, 42, 53) },
		e = { skin = Color3.fromRGB(234, 184, 146), torso = Color3.fromRGB(0, 143, 156), legs = Color3.fromRGB(99, 95, 98) },
	}

	local function want(name)
		return ONLY == nil or ONLY[name] == true
	end
	local function report(name, cam, look)
		table.insert(out, string.format("%s %.2f,%.2f,%.2f %.2f,%.2f,%.2f", name, cam.X, cam.Y, cam.Z, look.X, look.Y, look.Z))
	end
	local function newScene(name)
		local old = root:FindFirstChild(name)
		if old then
			old:Destroy()
		end
		local folder = Instance.new("Folder")
		folder.Name = name
		folder.Parent = root
		return folder
	end
	-- P(right, up, forward) in studs from `origin`, as the camera sees it.
	local function stage(origin, forward)
		local f = (forward * Vector3.new(1, 0, 1)).Unit
		local r = f:Cross(Vector3.yAxis).Unit
		return function(right, up, depth)
			return origin + r * right + Vector3.yAxis * up + f * depth
		end
	end
	local rayParams = RaycastParams.new()
	rayParams.FilterDescendantsInstances = { root }
	rayParams.FilterType = Enum.RaycastFilterType.Exclude
	local function floorY(p)
		local hit = workspace:Raycast(Vector3.new(p.X, p.Y + 12, p.Z), Vector3.new(0, -60, 0), rayParams)
		return hit and hit.Position.Y or p.Y
	end
	-- R15 joints are AnimationConstraints (no writable C0), so arms are posed by
	-- turning the anchored arm parts about the shoulder.
	local function swing(model, side, degrees, spread)
		local upper = model[side .. "UpperArm"]
		local pivot = upper.CFrame * CFrame.new(0, upper.Size.Y / 2 - 0.15, 0)
		local turn = pivot * CFrame.Angles(math.rad(degrees), 0, math.rad(spread)) * pivot:Inverse()
		for _, part in { upper, model[side .. "LowerArm"], model[side .. "Hand"] } do
			part.CFrame = turn * part.CFrame
		end
	end
	-- pose: "right" | "left" | "both" | "point" | "cheer"; orb: a COLORS key or nil.
	-- onFloor = false stands the rig at pos.Y without looking for a floor.
	local function rig(scene, name, pos, faceTo, look, pose, orb, onFloor)
		local c = LOOKS[look]
		local d = Instance.new("HumanoidDescription")
		d.HeadColor, d.LeftArmColor, d.RightArmColor = c.skin, c.skin, c.skin
		d.TorsoColor, d.LeftLegColor, d.RightLegColor = c.torso, c.legs, c.legs
		local model = Players:CreateHumanoidModelFromDescriptionAsync(d, Enum.HumanoidRigType.R15)
		model.Name = name
		local humanoid = model:FindFirstChildOfClass("Humanoid")
		humanoid.DisplayDistanceType = Enum.HumanoidDisplayDistanceType.None
		for _, part in model:GetDescendants() do
			if part:IsA("BasePart") then
				part.Anchored = true
			end
		end
		local base = if onFloor == false then pos.Y else floorY(pos)
		local y = base + humanoid.HipHeight + model.HumanoidRootPart.Size.Y / 2
		model:PivotTo(CFrame.lookAt(Vector3.new(pos.X, y, pos.Z), Vector3.new(faceTo.X, y, faceTo.Z)))
		model.Parent = scene
		if pose == "right" or pose == "both" then
			swing(model, "Right", 160, 10)
		end
		if pose == "left" or pose == "both" then
			swing(model, "Left", 160, -10)
		end
		if pose == "point" then
			swing(model, "Right", 105, 0)
		end
		if pose == "cheer" then
			swing(model, "Right", 150, 35)
			swing(model, "Left", 150, -35)
		end
		if orb then
			-- Stands in for the charge orb a caster holds while winding up. No
			-- light: a coloured PointLight tints the floor and nearby rigs.
			local hand = if pose == "left" then model.LeftHand else model.RightHand
			local ball = Instance.new("Part")
			ball.Name = "Orb"
			ball.Shape = Enum.PartType.Ball
			ball.Size = Vector3.new(1.8, 1.8, 1.8)
			ball.Material = Enum.Material.Neon
			ball.Color = COLORS[orb]
			ball.Anchored, ball.CanCollide, ball.CastShadow = true, false, false
			ball.Position = hand.Position + (hand.Position - model.UpperTorso.Position).Unit * 1.3
			ball.Parent = model
		end
		return model
	end
	local function block(scene, letter, color, pos, faceTo, tilt, scale)
		tilt = tilt or { 0, 0, 0 }
		local cf = CFrame.lookAt(pos, faceTo) * CFrame.Angles(math.rad(tilt[1]), math.rad(tilt[2]), math.rad(tilt[3]))
		local model = LetterBlocks.spawn(letter, color, cf, scene)
		if scale then
			model:ScaleTo(scale)
		end
		return model
	end
	-- A copy of the polished Brain that polished_brain.luau builds (run that
	-- first). `pos` is where the boss's root part would be; the body's middle
	-- is BRAIN_ROOT_HEIGHT above it, as on the boss in the game.
	local BRAIN_ROOT_HEIGHT = 4
	local function brain(scene, pos, faceTo)
		local master = root:FindFirstChild("BrainMaster")
		assert(master, "run polished_brain.luau first")
		local boss = master:Clone()
		boss.Name = "MK_Brain"
		boss.Parent = scene
		local at = pos + Vector3.yAxis * BRAIN_ROOT_HEIGHT
		boss:PivotTo(CFrame.lookAt(at, Vector3.new(faceTo.X, at.Y, faceTo.Z)))
		return boss
	end

	local rng = Random.new(23)
	local function tilt(amount)
		amount = amount or 1
		return { rng:NextNumber(-12, 12) * amount, rng:NextNumber(-18, 18) * amount, rng:NextNumber(-10, 10) * amount }
	end
	local function word(scene, P, cam, letters, spacing, y, depth, shift)
		local mid = (#letters + 1) / 2
		for i, entry in letters do
			local k = i - mid
			block(scene, entry[1], entry[2], P(k * spacing + (shift or 0), y - math.abs(k) * 0.8, depth), cam, tilt(0.5))
		end
	end

	-- BOSS: the gym on IslandReview, a clear stretch of floor beside the dais.
	if want("BOSS") then
		local scene = newScene("SceneBoss")
		local subject = Vector3.new(723, 202.5, 563)
		local f = (Vector3.new(753.4, 202.5, 528.2) - subject).Unit
		local P = stage(subject - f * 32, f)
		local cam, look = P(0, 5.5, 0), P(0, 11.2, 32)
		brain(scene, P(15, 10.5, 32), P(-12, 6, 10))
		local faceTo = P(12, 0, 14)
		rig(scene, "P1", P(-3.5, 0, 27), faceTo, "a", "right", "red")
		rig(scene, "P2", P(-9, 0, 31), faceTo, "b", "right", "blue")
		rig(scene, "P3", P(-11.5, 0, 24.5), faceTo, "c", "point", nil)
		rig(scene, "P4", P(-16.5, 0, 29), faceTo, "d", "both", "green")
		for i, entry in { { "S", "red" }, { "P", "green" }, { "E", "blue" }, { "L", "red" }, { "L", "green" } } do
			local k = i - 3
			block(scene, entry[1], entry[2], P(k * 8 - 9, 19.5 - math.abs(k) ^ 1.5 + k * 0.6, 38), cam, tilt(0.5))
		end
		for _, e in { { "Q", "blue", -36, 12, 44 }, { "A", "green", 33, 21, 40 }, { "*", "wild", 27, 5, 24 }, { "W", "red", 40, 11, 52 }, { "T", "blue", -40, 24, 56 }, { "O", "green", -30, 5, 22 }, { "N", "red", 16, 26, 60 }, { "M", "red", 1, 9, 60 }, { "K", "blue", 30, 13, 70 } } do
			block(scene, e[1], e[2], P(e[3], e[4], e[5]), cam, tilt())
		end
		report("BOSS", cam, look)
	end

	-- DUEL: a clone of the bot duel arena template, at the template's own position.
	if want("DUEL") then
		local scene = newScene("SceneDuel")
		local arena = game.ServerStorage.ArenaTemplates.BotDuel:Clone()
		arena.Name = "DuelArena"
		arena.Parent = scene
		local P = stage(Vector3.new(-600, 203, -560), Vector3.new(0, 0, -1))
		local cam, look = P(0, 6.5, 4), P(0, 9.2, 40)
		rig(scene, "D1", P(-7, 0, 29), P(6, 0, 16), "a", "right", "red", false)
		rig(scene, "D2", P(7, 0, 29), P(-6, 0, 16), "e", "left", "blue", false)
		word(scene, P, cam, { { "D", "red" }, { "U", "blue" }, { "E", "green" }, { "L", "red" } }, 7.2, 17, 44)
		for _, e in { { "Z", "green", -22, 12, 48 }, { "*", "wild", 22, 13, 50 }, { "R", "blue", -31, 20, 62 }, { "O", "red", 31, 19, 62 } } do
			block(scene, e[1], e[2], P(e[3], e[4], e[5]), cam, tilt())
		end
		report("DUEL", cam, look)
	end

	-- HUB: the lobby, looking at the three doors (left to right: duel, practice
	-- duel, boss fight). Nothing stands in front of a door.
	if want("HUB") then
		local scene = newScene("SceneHub")
		local P = stage(Vector3.new(-612, 203, 28), Vector3.new(1, 0, 0))
		local cam, look = P(0, 6.5, 0), P(0, 9.6, 44)
		rig(scene, "H1", P(-19, 0, 33), cam, "a", "cheer", nil)
		rig(scene, "H2", P(15, 0, 28), cam, "c", "right", "green")
		rig(scene, "H3", P(22, 0, 35), cam, "d", "point", nil)
		for _, e in { { "P", "red", -21, 19, 50 }, { "L", "green", -7, 21.5, 56 }, { "A", "blue", 8, 22, 58 }, { "Y", "red", 22, 19.5, 50 }, { "*", "wild", 33, 16, 44 }, { "B", "blue", -33, 16, 44 } } do
			block(scene, e[1], e[2], P(e[3], e[4], e[5]), cam, tilt())
		end
		report("HUB", cam, look)
	end

	-- BOOTHS: one coloured backdrop each, far from the arenas, lit from behind
	-- the camera. Q(right, up, depth) is relative to the booth's centre.
	local sun = game.Lighting:GetSunDirection()
	local f = -(sun * Vector3.new(1, 0, 1)).Unit
	local r = f:Cross(Vector3.yAxis).Unit
	local navy, teal, yellow, purple = Color3.fromRGB(26, 44, 92), Color3.fromRGB(0, 150, 160), Color3.fromRGB(250, 196, 56), Color3.fromRGB(96, 56, 140)
	-- Returns booth(name, distance, color, build) for one row of booths.
	local function boothRow(scene, first)
		local index = 0
		return function(name, distance, color, build)
			local centre = first + r * (index * 600)
			index += 1
			local function Q(x, y, z)
				return centre + r * x + Vector3.yAxis * y + f * z
			end
			local cam = Q(0, 0, -distance)
			-- Far behind the subject, so the subject's shadow lands below the frame.
			local wall = Instance.new("Part")
			wall.Anchored, wall.CanCollide, wall.CastShadow = true, false, false
			wall.Size = Vector3.new(500, 500, 1)
			wall.CFrame = CFrame.lookAt(Q(0, 0, 130), cam)
			wall.Color = color
			wall.Material = Enum.Material.SmoothPlastic
			wall.Parent = scene
			build(Q, cam)
			report(name, cam, Q(0, 0, 0))
		end
	end
	local function orb(scene, color, pos, size)
		local ball = Instance.new("Part")
		ball.Name = "Orb"
		ball.Shape = Enum.PartType.Ball
		ball.Size = Vector3.new(size, size, size)
		ball.Material = Enum.Material.Neon
		ball.Color = COLORS[color]
		ball.Anchored, ball.CanCollide, ball.CastShadow = true, false, false
		ball.Position = pos
		ball.Parent = scene
	end

	if want("BOOTHS") then
		local scene = newScene("Booths")
		local booth = boothRow(scene, Vector3.new(9000, 700, 9000))

		booth("ICON_A", 31, navy, function(Q, cam)
			brain(scene, Q(0, 0.5, 2), cam + r * 12)
			block(scene, "A", "red", Q(-5.2, -4.4, -3), cam, { 8, 18, -12 }, 0.9)
			block(scene, "B", "green", Q(0, -5.4, -4.5), cam, { -6, -10, 6 }, 0.9)
			block(scene, "C", "blue", Q(5.2, -4.4, -3), cam, { 8, -20, 12 }, 0.9)
		end)
		booth("ICON_B", 27, teal, function(Q, cam)
			block(scene, "A", "red", Q(-4.0, 2.7, 0), cam, { 10, 24, -14 }, 1.3)
			block(scene, "B", "green", Q(4.0, 3.3, 1), cam, { -8, -22, 12 }, 1.3)
			block(scene, "C", "blue", Q(0, -3.9, -1), cam, { 12, -12, 6 }, 1.3)
		end)
		booth("ICON_C", 24, yellow, function(Q, cam)
			brain(scene, Q(0, -4.4, 0), cam + r * 10)
			block(scene, "A", "blue", Q(0.6, 4.9, 0.5), cam, { 0, 15, -14 }, 0.75)
		end)
		booth("BADGE_1", 30, navy, function(Q, cam)
			brain(scene, Q(-0.8, -4.6, 0), cam + r * 10)
			block(scene, "*", "wild", Q(4.4, -4.6, -7), cam, { 6, -18, 10 }, 0.62)
		end)
		booth("BADGE_2", 26, teal, function(Q, cam)
			rig(scene, "Winner", Q(0, -5.8, 0), cam, "a", "cheer", nil, false)
			block(scene, "*", "wild", Q(0, 4.4, 0), cam, { 6, 16, -10 }, 0.8)
		end)
		booth("BADGE_3", 24, purple, function(Q, cam)
			-- A digit is not a letter the game spawns; the face text is set by hand.
			local seven = block(scene, "A", "wild", Q(0, 0, 0), cam, { 10, 24, -10 }, 1.6)
			for _, d in seven:GetDescendants() do
				if d:IsA("TextLabel") then
					d.Text = "7"
				end
			end
		end)
		booth("BADGE_4", 38, navy, function(Q, cam)
			for i, x in { -6, -2, 2, 6 } do
				rig(scene, "Team" .. i, Q(x, -8, if i == 2 or i == 3 then 1.5 else 0), cam, ({ "a", "b", "c", "d" })[i], "cheer", nil, false)
			end
			brain(scene, Q(0, 1.4, 10), cam + r * 10)
		end)
		booth("HOW_1", 19, teal, function(Q, cam)
			rig(scene, "Tapper", Q(-2.3, -5.2, 0), cam + r * 8, "a", "right", nil, false)
			block(scene, "C", "red", Q(0.5, 3.5, -1), cam, { 6, 14, -8 }, 0.7)
			block(scene, "A", "green", Q(3.3, 0.7, 1), cam, { -8, -12, 10 }, 0.7)
			block(scene, "T", "blue", Q(2.7, -3.1, 0), cam, { 8, 10, 8 }, 0.7)
		end)
		booth("HOW_2", 22, purple, function(Q, cam)
			block(scene, "C", "red", Q(-4.7, 0.6, 0), cam, { 4, 10, -6 }, 1.0)
			block(scene, "A", "green", Q(0, -0.4, 0), cam, { -4, -6, 4 }, 1.0)
			block(scene, "T", "blue", Q(4.7, 0.6, 0), cam, { 4, -10, 6 }, 1.0)
		end)
		booth("HOW_3", 19, navy, function(Q, cam)
			rig(scene, "Caster", Q(-2.5, -5.2, 0), cam + r * 12, "a", "right", "red", false)
			brain(scene, Q(3.6, -1.0, 12), cam - r * 6)
		end)
	end

	-- ICONS2: icon options that do not show the boss.
	if want("ICONS2") then
		local scene = newScene("Icons2")
		local booth = boothRow(scene, Vector3.new(9000, 1400, 9000))
		booth("ICON_D", 27, purple, function(Q, cam)
			block(scene, "Z", "red", Q(-5.4, -3.6, 0), cam, { 6, 16, -12 }, 1.0)
			block(scene, "A", "green", Q(0, 0, -1), cam, { -6, -8, 6 }, 1.0)
			block(scene, "P", "blue", Q(5.4, 3.6, 0), cam, { 6, -16, 12 }, 1.0)
		end)
		booth("ICON_E", 27, navy, function(Q, cam)
			block(scene, "A", "red", Q(-4.8, 4.6, 5), cam, { 8, 20, -14 }, 0.9)
			block(scene, "Z", "blue", Q(4.8, 4.9, 5), cam, { 8, -20, 14 }, 0.9)
			block(scene, "*", "wild", Q(0, -1.6, -2), cam, { 6, 14, -8 }, 1.7)
		end)
		booth("ICON_F", 16, yellow, function(Q, cam)
			rig(scene, "Caster", Q(-1.6, -4.7, 0), cam + r * 6, "a", "right", "green", false)
			block(scene, "A", "red", Q(2.7, 2.4, 0), cam, { 6, -16, 10 }, 0.6)
		end)
		booth("ICON_G", 27, teal, function(Q, cam)
			block(scene, "A", "wild", Q(0, -2.2, 0), cam, { 8, 18, -8 }, 1.5)
			orb(scene, "red", Q(-5.6, 4.6, 0), 3.2)
			orb(scene, "green", Q(0, 6.2, 0), 3.2)
			orb(scene, "blue", Q(5.6, 4.6, 0), 3.2)
		end)
	end
	workspace.CurrentCamera.FieldOfView = TILE_FOV
end)
if rec then
	CHS:FinishRecording(rec, Enum.FinishRecordingOperation.Commit)
end
return tostring(ok) .. " " .. tostring(err) .. "\n" .. table.concat(out, "\n")
