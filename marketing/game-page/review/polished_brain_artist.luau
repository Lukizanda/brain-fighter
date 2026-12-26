-- A polished look for the Brain, built for the game page images. NOT game code
-- and not synced by Rojo. The boss in the game is still BrainBody.build.
--
-- It keeps BrainBody's layout (two lobes, core, cerebellum, stem, two eyes,
-- facing -Z) so a boss polish pass can carry the look over: wrinkles all the
-- way round each lobe, white eyes with pupils and brows, a big mustache, a
-- professor's cap and a dark cartoon outline. It is about 1000 anchored parts;
-- the boss would need far fewer ridge segments, or one mesh per lobe.
--
-- Paste into the Studio MCP `execute_luau` tool (Edit datamodel). It builds
-- workspace.__MarketingTemp.BrainMaster in front of a gold backdrop and
-- returns the camera and look-at point of the icon shot:
--     ICON_H [camX, camY, camZ] [lookX, lookY, lookZ]
-- studio_scenes.luau clones BrainMaster for every scene that shows the Brain,
-- so run this first. Remove the folder afterwards and never save the place
-- with it.
--
-- PASS = "beauty" is the picture. PASS = "matte" builds the same model from
-- the same camera in flat colours (backdrop blue, body black, brows red, the
-- other face features white) so the icon script can cut the Brain out and draw a heavy outline
-- round the body and the face features. Capture both without moving anything.

local PASS = "beauty"

local FOV = 35.3
local ICON_DISTANCE = 21

local BODY = Color3.fromRGB(214, 48, 40) -- the boss's first-phase red, a little brighter
local NAVY = Color3.fromRGB(26, 44, 92)
local GOLD = Color3.fromRGB(250, 196, 56)
local CORE_COLOR = Color3.fromRGB(255, 225, 140)
local WHITE = Color3.fromRGB(248, 248, 244)
local PUPIL = Color3.fromRGB(26, 20, 40)
local HAIR = Color3.fromRGB(226, 228, 232) -- mustache and brows: an old professor's silver-white
local OUTLINE = Color3.fromRGB(48, 10, 18) -- the dark line round the face features and the body
local MATTE_BACKDROP = Color3.fromRGB(0, 0, 255)
local MATTE_BROW = Color3.fromRGB(255, 0, 0)

local LOBE_CENTRE_X = 2.5
local LOBE_RADII = Vector3.new(2.7, 3.3, 4.6) -- half-sizes: across, up, front to back
local GROOVE_DARKEN = 0.68
-- Wrinkles: each band is a wavy ridge running front to back over a lobe.
-- Angles go round the lobe's long axis: 0 = outer side, 90 = top, 180 = inner.
-- The lobes sit far enough apart to leave a groove down the middle (the
-- fissure), and a dark slab between them fills it: a groove, never a hole.
local FISSURE_SIZE = Vector3.new(1.4, 5.2, 7.2)
local BAND_COUNT = 9
local BAND_SEGMENTS = 24
local BAND_REACH = 0.93 -- how far toward each end of the lobe a ridge runs (1 = the tip)
local BAND_WIGGLE = 17 -- degrees
local BAND_WAVES = 3
local RIDGE_THICKNESS = 1.34
local RIDGE_TAPER = 0.3 -- thickness at the ends of a lobe, where the ridges crowd together, as a share of the middle

local EYE_SIZE = 2.7
local EYE_X = 1.9
local EYE_Y = 0.75
local EYE_Z = -4.2
local PUPIL_SIZE = 1.5
local PUPIL_OUT = 0.74 -- how far the pupil's centre sits from the eye's centre
local GLINT_SIZE = 0.52
local GAZE_TO_CAMERA = 0.75 -- 0 = straight ahead, 1 = straight at the camera

local MUSTACHE_HALF_WIDTH = 2.8
local MUSTACHE_SEGMENTS = 28
local MUSTACHE_THICKNESS = 1.55 -- at the fullest point of each half
local MUSTACHE_TIP = 0.26 -- thickness left at the tip
local MUSTACHE_Y = -1.1 -- height of its middle, just under the eyes
local MUSTACHE_Z = -5.45
local MUSTACHE_GAP = 0.1 -- each half starts this far from the centre line
local MUSTACHE_SWELL_AT = 0.24 -- where along a half it is fullest (0 = centre, 1 = tip)
local MUSTACHE_CENTRE = 0.55 -- thickness at the centre, as a share of the fullest point
local MUSTACHE_DIP = 0.4 -- how far the centre sits below the two halves: the dip under the nose
local MUSTACHE_DROP = 0.9
local MUSTACHE_CURL = 0.7 -- how far the tips turn back up

local HAT_BOARD = 6.8

local function buildBrain(parent, cf, cam)
	local model = Instance.new("Model")
	model.Name = "BrainMaster"
	-- Two Highlights draw the cartoon line: one round the eyes, brows and
	-- mustache (so the white is framed), one round the whole body. Roblox
	-- skips Highlights at low graphics quality, so the boss would need the
	-- line some other way on weak phones.
	local face = Instance.new("Model")
	face.Name = "Face"
	face.Parent = model
	local function outline(name, parent)
		local h = Instance.new("Highlight")
		h.Name = name
		h.FillTransparency = 1
		h.OutlineColor = OUTLINE
		h.OutlineTransparency = 0
		h.DepthMode = Enum.HighlightDepthMode.Occluded
		h.Enabled = PASS ~= "matte"
		h.Parent = parent
	end
	outline("FaceOutline", face)
	outline("BodyOutline", model)
	local function part(name, size, at, color, material)
		local p = Instance.new("Part")
		p.Name = name
		p.Size = size
		p.CFrame = cf * at
		p.Color = color
		p.Material = material or Enum.Material.SmoothPlastic
		p.Anchored, p.CanCollide, p.CanQuery, p.CanTouch = true, false, false, false
		p.CastShadow = false
		p.TopSurface, p.BottomSurface = Enum.SurfaceType.Smooth, Enum.SurfaceType.Smooth
		p.Parent = model
		return p
	end
	local function ellipsoid(name, size, at, color, material)
		local p = part(name, size, at, color, material)
		local mesh = Instance.new("SpecialMesh")
		mesh.MeshType = Enum.MeshType.Sphere
		mesh.Parent = p
		return p
	end
	local function feature(name, size, at, color, material)
		local p = ellipsoid(name, size, at, color, material)
		p.Parent = face
		return p
	end
	-- A cylinder whose axis is the Y axis of `at`.
	local function cylinder(name, diameter, length, at, color)
		local p = part(name, Vector3.new(length, diameter, diameter), at * CFrame.Angles(0, 0, math.pi / 2), color)
		p.Shape = Enum.PartType.Cylinder
		return p
	end
	-- A cylinder from a to b (points in the brain's frame).
	local function cord(name, a, b, diameter, color)
		local at = CFrame.lookAt((a + b) / 2, b) * CFrame.Angles(math.pi / 2, 0, 0)
		return cylinder(name, diameter, (b - a).Magnitude, at, color)
	end

	local groove = BODY:Lerp(Color3.new(0, 0, 0), GROOVE_DARKEN)
	local core = ellipsoid("Core", Vector3.one * 4.6, CFrame.new(0, 0.1, 0), CORE_COLOR, Enum.Material.Neon)
	model.PrimaryPart = core
	ellipsoid("Fissure", FISSURE_SIZE, CFrame.new(0, 0.1, 0), groove)
	local camLocal = cf:PointToObjectSpace(cam)

	for _, side in { -1, 1 } do
		local sideName = if side < 0 then "Left" else "Right"
		local centre = Vector3.new(LOBE_CENTRE_X * side, 0, 0)
		ellipsoid(sideName .. "Lobe", LOBE_RADII * 2, CFrame.new(centre), groove)
		local function onLobe(angle, t)
			local s = math.sqrt(1 - t * t)
			local a = math.rad(angle)
			return centre + Vector3.new(side * LOBE_RADII.X * s * math.cos(a), LOBE_RADII.Y * s * math.sin(a), LOBE_RADII.Z * t)
		end
		for band = 1, BAND_COUNT do
			local angle = (band - 1) * 360 / BAND_COUNT
			local function point(i)
				local t = -BAND_REACH + 2 * BAND_REACH * i / BAND_SEGMENTS
				return onLobe(angle + BAND_WIGGLE * math.sin(BAND_WAVES * math.pi * t + band * 1.7), t), t
			end
			for i = 0, BAND_SEGMENTS - 1 do
				local p1, t1 = point(i)
				local p2, t2 = point(i + 1)
				local taper = RIDGE_TAPER + (1 - RIDGE_TAPER) * math.sqrt(1 - ((t1 + t2) / 2) ^ 2)
				local thick = RIDGE_THICKNESS * taper
				local tint = if band % 2 == 0 then BODY else BODY:Lerp(Color3.new(1, 1, 1), 0.07)
				-- A tube plus a ball at the joint. A chain of overlapping balls
				-- shades as a row of beads, and the brain reads as a raspberry.
				cord(sideName .. "Ridge", p1, p2, thick, tint)
				ellipsoid(sideName .. "RidgeJoint", Vector3.one * thick, CFrame.new(p1), tint)
				if i == BAND_SEGMENTS - 1 then
					ellipsoid(sideName .. "RidgeJoint", Vector3.one * thick, CFrame.new(p2), tint)
				end
			end
		end

		-- Eye: white ball, dark pupil looking at the viewer, one glint. The
		-- pupil is small for the eye: a big pupil reads as wide-eyed worry.
		local eyeAt = Vector3.new(EYE_X * side, EYE_Y, EYE_Z)
		feature(sideName .. "Eye", Vector3.one * EYE_SIZE, CFrame.new(eyeAt), WHITE)
		local gaze = Vector3.new(0, 0, -1):Lerp((camLocal - eyeAt).Unit, GAZE_TO_CAMERA).Unit
		feature(sideName .. "Pupil", Vector3.one * PUPIL_SIZE, CFrame.new(eyeAt + gaze * PUPIL_OUT), PUPIL)
		feature(sideName .. "Glint", Vector3.one * GLINT_SIZE, CFrame.new(eyeAt + gaze * (PUPIL_OUT + PUPIL_SIZE / 2 - 0.1) + Vector3.new(0.3, 0.3, 0)), Color3.new(1, 1, 1), Enum.Material.Neon)
		-- Brows, bushy. One sits low and slanted and bites into its eye, the
		-- other is cocked up clear of its eye: a clever professor daring you to
		-- spell it, not an angry monster.
		if side < 0 then
			feature(sideName .. "Brow", Vector3.new(2.7, 0.8, 1.0), CFrame.new(1.85 * side, 1.9, -5.15) * CFrame.Angles(0, 0, math.rad(16 * side)), HAIR)
		else
			feature(sideName .. "Brow", Vector3.new(2.7, 0.8, 1.0), CFrame.new(2.05 * side, 3.05, -4.5) * CFrame.Angles(0, 0, math.rad(-7 * side)), HAIR)
		end

		-- Half of the mustache: thin and low at the centre (the dip under the
		-- nose), swelling to its fullest a quarter of the way out, then tapering
		-- down and out to a thin tip that turns up a little. Two clear halves
		-- read as a mustache; one wide band reads as a mouth. Keep the curl
		-- small: at MUSTACHE_CURL = 2 the white shape reads as a grin.
		local function whisker(u)
			local flick = math.max(0, u - 0.6) / 0.4
			local dip = math.max(0, 1 - u / MUSTACHE_SWELL_AT)
			local y = MUSTACHE_Y - MUSTACHE_DIP * dip * dip - MUSTACHE_DROP * u ^ 1.3 + MUSTACHE_CURL * flick * flick
			return Vector3.new(side * (MUSTACHE_GAP + MUSTACHE_HALF_WIDTH * u), y, MUSTACHE_Z + 1.0 * u * u)
		end
		for i = 0, MUSTACHE_SEGMENTS - 1 do
			local u1, u2 = i / MUSTACHE_SEGMENTS, (i + 1) / MUSTACHE_SEGMENTS
			local a, b = whisker(u1), whisker(u2)
			local um = (u1 + u2) / 2
			local swell = MUSTACHE_CENTRE + (1 - MUSTACHE_CENTRE) * math.min(1, um / MUSTACHE_SWELL_AT)
			local thick = MUSTACHE_THICKNESS * swell * (1 - um) ^ 0.7 + MUSTACHE_TIP
			feature("Mustache", Vector3.new(thick * 0.8, thick, math.max(thick, (b - a).Magnitude * 3.4)), CFrame.lookAt((a + b) / 2, b), HAIR)
		end
	end

	-- Cerebellum and stem sit high and back, so from the front the lower edge
	-- shows a notch between the two lobes.
	ellipsoid("Cerebellum", Vector3.new(5.6, 2.6, 3), CFrame.new(0, -2.3, 3.3), groove)
	ellipsoid("Stem", Vector3.new(1.6, 2.4, 1.6), CFrame.new(0, -3.2, 2.6) * CFrame.Angles(math.rad(-18), 0, 0), BODY)

	-- A professor's cap: skullcap, square board with a corner forward, gold
	-- button and tassel. Tipped toward the viewer so the top of the board
	-- shows as a diamond, and worn a little crooked. The tassel hangs from
	-- the raised side corner, outside the lobes, swinging a little outward.
	local hat = CFrame.new(0, 4.0, 0.5) * CFrame.Angles(math.rad(-22), 0, math.rad(-10))
	local function onHat(v)
		return (hat * CFrame.new(v)).Position
	end
	cylinder("HatCap", 5.4, 1.9, hat * CFrame.new(0, 0.2, 0), NAVY)
	part("HatBoard", Vector3.new(HAT_BOARD, 0.5, HAT_BOARD), hat * CFrame.new(0, 1.3, 0) * CFrame.Angles(0, math.rad(45), 0), NAVY)
	cylinder("HatButton", 1.2, 0.34, hat * CFrame.new(0, 1.66, 0), GOLD)
	local corner = onHat(Vector3.new(-HAT_BOARD * 0.69, 1.62, 0))
	local swing = Vector3.new(-0.22, -1, 0).Unit
	local knot = corner + swing * 1.1
	cord("TasselCord", onHat(Vector3.new(0, 1.62, 0)), corner, 0.34, GOLD)
	cord("TasselDrop", corner, knot, 0.34, GOLD)
	ellipsoid("TasselKnot", Vector3.one * 0.9, CFrame.new(knot), GOLD)
	cord("Tassel", knot, knot + swing * 1.6, 1.0, GOLD)

	if PASS == "matte" then
		for _, d in model:GetDescendants() do
			if d:IsA("BasePart") then
				local isFace = d:IsDescendantOf(face)
				d.Color = if string.find(d.Name, "Brow") then MATTE_BROW elseif isFace then Color3.new(1, 1, 1) else Color3.new(0, 0, 0)
				d.Material = if isFace then Enum.Material.Neon else Enum.Material.SmoothPlastic
			end
		end
	end

	model.WorldPivot = cf
	model.Parent = parent
	return model
end

local CHS = game:GetService("ChangeHistoryService")
local rec = CHS:TryBeginRecording("Marketing polished brain")
local out = {}
local ok, err = pcall(function()
	local root = workspace:FindFirstChild("__MarketingTemp") or Instance.new("Folder")
	root.Name = "__MarketingTemp"
	root.Parent = workspace
	for _, name in { "BrainMaster", "BrainBackdrop" } do
		local old = root:FindFirstChild(name)
		if old then
			old:Destroy()
		end
	end
	local sun = game.Lighting:GetSunDirection()
	local f = -(sun * Vector3.new(1, 0, 1)).Unit
	local r = f:Cross(Vector3.yAxis).Unit
	local centre = Vector3.new(9000, 2100, 9000)
	local function Q(x, y, z)
		return centre + r * x + Vector3.yAxis * y + f * z
	end
	local cam = Q(0, 2.5, -ICON_DISTANCE)
	local wall = Instance.new("Part")
	wall.Name = "BrainBackdrop"
	wall.Anchored, wall.CanCollide, wall.CastShadow = true, false, false
	wall.Size = Vector3.new(500, 500, 1)
	wall.CFrame = CFrame.lookAt(Q(0, 0, 130), cam)
	wall.Color = if PASS == "matte" then MATTE_BACKDROP else GOLD
	wall.Material = Enum.Material.SmoothPlastic
	wall.Parent = root
	local at = Q(0, -1.2, 0)
	local faceTo = cam + r * 6
	buildBrain(root, CFrame.lookAt(at, Vector3.new(faceTo.X, at.Y, faceTo.Z)), cam)
	local look = Q(0, 0.2, 0)
	table.insert(out, string.format("ICON_H [%.2f, %.2f, %.2f] [%.2f, %.2f, %.2f]", cam.X, cam.Y, cam.Z, look.X, look.Y, look.Z))
	workspace.CurrentCamera.FieldOfView = FOV
end)
if rec then
	CHS:FinishRecording(rec, Enum.FinishRecordingOperation.Commit)
end
return tostring(ok) .. " " .. tostring(err) .. "\n" .. table.concat(out, "\n")
