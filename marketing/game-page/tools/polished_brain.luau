-- A polished look for the Brain, built for the game page images. NOT game code
-- and not synced by Rojo. The boss in the game is still BrainBody.build.
--
-- It keeps BrainBody's layout (two lobes, core, cerebellum, stem, two eyes,
-- facing -Z) so a boss polish pass can carry the look over: wrinkles all the
-- way round each lobe, white eyes with pupils and brows, a big mustache, a
-- professor's cap and a dark cartoon outline. It is about 300 anchored parts; the boss would need far
-- fewer ridge segments, or one mesh per lobe.
--
-- Paste into the Studio MCP `execute_luau` tool (Edit datamodel). It builds
-- workspace.__MarketingTemp.BrainMaster in front of a gold backdrop and
-- returns the camera and look-at point of the icon shot:
--     ICON_H [camX, camY, camZ] [lookX, lookY, lookZ]
-- studio_scenes.luau clones BrainMaster for every scene that shows the Brain,
-- so run this first. Remove the folder afterwards and never save the place
-- with it.

local FOV = 35.3
local ICON_DISTANCE = 24

local BODY = Color3.fromRGB(214, 48, 40) -- the boss's first-phase red, a little brighter
local NAVY = Color3.fromRGB(26, 44, 92)
local GOLD = Color3.fromRGB(250, 196, 56)
local CORE_COLOR = Color3.fromRGB(255, 225, 140)
local WHITE = Color3.fromRGB(248, 248, 244)
local PUPIL = Color3.fromRGB(26, 20, 40)
local HAIR = Color3.fromRGB(226, 228, 232) -- mustache and brows: an old professor's silver-white
local OUTLINE = Color3.fromRGB(48, 10, 18) -- the dark line round the face features and the body

local LOBE_CENTRE_X = 2.3
local LOBE_RADII = Vector3.new(2.7, 3.3, 4.6) -- half-sizes: across, up, front to back
local GROOVE_DARKEN = 0.26
-- Wrinkles: each band is a wavy ridge running front to back over a lobe.
-- Angles go round the lobe's long axis: 0 = outer side, 90 = top, 180 = inner.
-- The inner bands of the two lobes meet and close the gap between them.
local BAND_COUNT = 10
local BAND_SEGMENTS = 12
local BAND_REACH = 0.93 -- how far toward each end of the lobe a ridge runs (1 = the tip)
local BAND_WIGGLE = 11 -- degrees
local BAND_WAVES = 2.5
local RIDGE_THICKNESS = 1.45
local RIDGE_OVERLAP = 2.1

local MUSTACHE_HALF_WIDTH = 3.2
local MUSTACHE_SEGMENTS = 12
local MUSTACHE_THICKNESS = 1.4
local MUSTACHE_Y = -0.85 -- height of its middle, just under the eyes

local function buildBrain(parent, cf)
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
				local taper = 0.5 + 0.5 * math.sqrt(1 - ((t1 + t2) / 2) ^ 2)
				local thick = RIDGE_THICKNESS * taper
				local tint = if band % 2 == 0 then BODY else BODY:Lerp(Color3.new(1, 1, 1), 0.07)
				ellipsoid(sideName .. "Ridge", Vector3.new(thick, thick, (p2 - p1).Magnitude * RIDGE_OVERLAP), CFrame.lookAt((p1 + p2) / 2, p2), tint)
			end
		end

		-- Eye: white ball, dark pupil looking a little inward, one highlight.
		local eyeAt = Vector3.new(2.0 * side, 0.8, -4.2)
		feature(sideName .. "Eye", Vector3.one * 2.8, CFrame.new(eyeAt), WHITE)
		local gaze = Vector3.new(-0.22 * side, -0.04, -1).Unit
		feature(sideName .. "Pupil", Vector3.one * 1.6, CFrame.new(eyeAt + gaze * 0.74), PUPIL)
		feature(sideName .. "Glint", Vector3.one * 0.45, CFrame.new(eyeAt + gaze * 1.38 + Vector3.new(0.3, 0.34, 0)), Color3.new(1, 1, 1), Enum.Material.Neon)
		-- Brow, inner end lower: keen, not angry.
		feature(sideName .. "Brow", Vector3.new(2.4, 0.6, 0.9), CFrame.new(2.05 * side, 2.5, -4.3) * CFrame.Angles(0, 0, math.rad(9 * side)), HAIR)

		-- Half of the mustache: thick and highest at the middle, sweeping down
		-- and out to a thin tip that flicks up. (A curve that dips and comes
		-- back up reads as a smile, not a mustache.)
		local function whisker(u)
			local flick = math.max(0, u - 0.72) / 0.28
			return Vector3.new(side * MUSTACHE_HALF_WIDTH * u, MUSTACHE_Y - 1.55 * u ^ 1.3 + 0.55 * flick * flick, -5.05 + 1.0 * u * u)
		end
		for i = 0, MUSTACHE_SEGMENTS - 1 do
			local u1, u2 = i / MUSTACHE_SEGMENTS, (i + 1) / MUSTACHE_SEGMENTS
			local a, b = whisker(u1), whisker(u2)
			local thick = MUSTACHE_THICKNESS * (1 - (u1 + u2) / 2) ^ 0.6 + 0.32
			feature("Mustache", Vector3.new(thick * 0.8, thick, (b - a).Magnitude * 3.0), CFrame.lookAt((a + b) / 2, b), HAIR)
		end
	end

	ellipsoid("Cerebellum", Vector3.new(5.6, 2.8, 3), CFrame.new(0, -2.6, 3.3), groove)
	ellipsoid("Stem", Vector3.new(1.8, 3.2, 1.8), CFrame.new(0, -4.3, 1.9) * CFrame.Angles(math.rad(-18), 0, 0), BODY)

	-- A professor's cap: skullcap, square board with a corner forward, gold
	-- button and tassel. Worn a little crooked. The tassel hangs from the
	-- raised side corner, outside the lobes.
	local hat = CFrame.new(0, 3.9, 0.3) * CFrame.Angles(math.rad(-5), 0, math.rad(-8))
	local function onHat(v)
		return (hat * CFrame.new(v)).Position
	end
	cylinder("HatCap", 5.4, 1.9, hat * CFrame.new(0, 0.2, 0), NAVY)
	part("HatBoard", Vector3.new(7.4, 0.42, 7.4), hat * CFrame.new(0, 1.3, 0) * CFrame.Angles(0, math.rad(45), 0), NAVY)
	cylinder("HatButton", 1.0, 0.3, hat * CFrame.new(0, 1.62, 0), GOLD)
	local corner = Vector3.new(-5.0, 1.6, 0)
	local knot = corner - Vector3.new(0, 1.2, 0)
	cord("TasselCord", onHat(Vector3.new(0, 1.6, 0)), onHat(corner), 0.26, GOLD)
	cord("TasselDrop", onHat(corner), onHat(knot), 0.26, GOLD)
	ellipsoid("TasselKnot", Vector3.one * 0.7, CFrame.new(onHat(knot)), GOLD)
	cord("Tassel", onHat(knot), onHat(knot - Vector3.new(0, 1.3, 0)), 0.75, GOLD)

	model.Parent = parent
	model.WorldPivot = cf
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
	local cam = Q(0, 1.5, -ICON_DISTANCE)
	local wall = Instance.new("Part")
	wall.Name = "BrainBackdrop"
	wall.Anchored, wall.CanCollide, wall.CastShadow = true, false, false
	wall.Size = Vector3.new(500, 500, 1)
	wall.CFrame = CFrame.lookAt(Q(0, 0, 130), cam)
	wall.Color = GOLD
	wall.Material = Enum.Material.SmoothPlastic
	wall.Parent = root
	local at = Q(0, -1.2, 0)
	local faceTo = cam + r * 7
	buildBrain(root, CFrame.lookAt(at, Vector3.new(faceTo.X, at.Y, faceTo.Z)))
	local look = Q(0, 0.6, 0)
	table.insert(out, string.format("ICON_H [%.2f, %.2f, %.2f] [%.2f, %.2f, %.2f]", cam.X, cam.Y, cam.Z, look.X, look.Y, look.Z))
	workspace.CurrentCamera.FieldOfView = FOV
end)
if rec then
	CHS:FinishRecording(rec, Enum.FinishRecordingOperation.Commit)
end
return tostring(ok) .. " " .. tostring(err) .. "\n" .. table.concat(out, "\n")
