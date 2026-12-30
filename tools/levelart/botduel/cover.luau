-- Bot duel arena: art for the cover and the pads (2026-12-25).
--
-- The arena template (ServerStorage.ArenaTemplates.BotDuel) had its shell
-- dressed on 2026-12-24; its six cover boxes and four pads stayed plain
-- greybox while the layout was tuned. The user saw them as placeholder grey
-- boxes, so this pass dresses them without fixing the layout:
--   * every part in Cover gets a padded vinyl screen built to its own CFrame
--     and size, and is hidden. It stays the collision and raycast truth, so it
--     is marked `BlocksSight`: spells would otherwise see through it. The
--     screen's parts are its own children, named Deco_<n>, because the cover
--     breaks and BreakableWallVisuals draws those with the piece.
--   * every part in Pads gets a painted floor mark and is hidden. It keeps
--     its tags and attributes.
-- The pad art lives in Dressing.PadArt. All of it is inside the template, so
-- every cloned arena gets it. After the cover or the pads are moved or resized,
-- re-run this file; it replaces what it built and leaves every other attribute
-- and tag of the boxes alone.
--
-- The look is slate-blue vinyl on dark steel, from when this cover was
-- permanent. The theme's look for things that break is pale padding
-- (gym/README.md); not changed here.
--
-- Run: return require(game.ServerStorage.LevelArtRun:Clone())("botduel/cover.luau")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerStorage = game:GetService("ServerStorage")

-- Clones: Edit mode caches a required module, and these may have changed.
local BreakableWallConstants = require(ReplicatedStorage.Shared.Arena.BreakableWallConstants:Clone())
local SkillConstants = require(ReplicatedStorage.Shared.Skills.SkillConstants:Clone())

local ART = require(ServerStorage.LevelArtPrelude:Clone())

local V3 = Vector3.new

-- Where the screens were built before they moved onto their boxes.
local OLD_COVER_ART = "CoverArt"
local PAD_ART = "PadArt"

-- A screen, in studs. "Proud" is how far a piece stands off the one behind
-- it; every layer differs, so no two faces share a plane.
local SKID_H = 0.6
local SKID_PROUD = 0.15
local CAP_H = 0.5
local CAP_PROUD = 0.1
local POST_W = 0.6
local POST_PROUD = 0.2
local BODY_INSET = 0.2 -- the vinyl body sits this far inside the box's faces
local PANEL_PROUD = 0.15
local PANEL_GAP = 0.5 -- the seam between two panels, showing the darker body
local PANEL_MARGIN = 0.45 -- body showing above and below a panel
local PANEL_TARGET_W = 6.5
local STRIPE_H = 0.35
local STRIPE_PROUD = 0.05
local STRIPE_DROP = 0.9 -- from the panel's top edge to the stripe's centre
local FOOT_H = 0.4
local FOOT_W = 1.2
local FOOT_REACH = 1.1 -- how far a foot sticks out each side of the box
local FOOT_INSET = 2.2 -- from the box's end to the foot's centre

-- Floor marks.
local MARK_BORDER = 0.35
local MARK_BASE_H = 0.06
local MARK_FILL_H = 0.1
local MARK_INNER_H = 0.14
local MARK_INNER_FRACTION = 0.55
local MARK_RING_FRACTION = 0.75

-- What each pad's mark is filled with, by name prefix. The first match wins.
local PAD_FILL = {
	{ prefix = "LobbyReturnPad", fill = "GymWainscot", inner = "GymPaint" },
	{ prefix = "BotSpawn", fill = "GymPaint", inner = "GymVinylLight" },
	{ prefix = "", fill = "GymPaint", inner = "GymWainscot" },
}

local template = ServerStorage:FindFirstChild("ArenaTemplates")
	and ServerStorage.ArenaTemplates:FindFirstChild("BotDuel")
assert(template, "ServerStorage.ArenaTemplates.BotDuel is missing")
local dressing = template:FindFirstChild("Dressing")
assert(dressing, "the template has no Dressing folder")

local function fresh(name: string): Folder
	local old = dressing:FindFirstChild(name)
	if old then
		old:Destroy()
	end
	local folder = Instance.new("Folder")
	folder.Name = name
	folder.Parent = dressing
	return folder
end

-- One screen over one cover box, as the box's children. Built in a frame
-- whose Z runs along the box's long side, origin at the centre of its base.
local function buildScreen(box: BasePart): number
	for _, child in box:GetChildren() do
		if string.find(child.Name, BreakableWallConstants.Art.DECO_PATTERN) then
			child:Destroy()
		end
	end
	local built = 0

	local size = box.Size
	local alongX = size.X > size.Z
	local thick = if alongX then size.Z else size.X
	local long = if alongX then size.X else size.Z
	local tall = size.Y
	local origin = box.CFrame
		* CFrame.new(0, -tall / 2, 0)
		* (if alongX then CFrame.Angles(0, math.pi / 2, 0) else CFrame.identity)

	local function put(role: string, partSize: Vector3, at: Vector3)
		built += 1
		ART.prim(box, { role = role, size = partSize, cf = origin * CFrame.new(at), name = "Deco_" .. built })
	end

	put("GymSteel", V3(thick + SKID_PROUD * 2, SKID_H, long + SKID_PROUD * 2), V3(0, SKID_H / 2, 0))
	put(
		"GymSteelLight",
		V3(thick + CAP_PROUD * 2, CAP_H, long + CAP_PROUD * 2),
		V3(0, tall - CAP_H / 2 + CAP_PROUD, 0)
	)

	local bodyBottom = SKID_H
	local bodyTop = tall - CAP_H + CAP_PROUD
	local bodyH = bodyTop - bodyBottom
	local bodyLong = long - POST_W * 2
	local bodyThick = thick - BODY_INSET * 2
	put("GymVinyl", V3(bodyThick, bodyH, bodyLong), V3(0, bodyBottom + bodyH / 2, 0))

	for _, side in { -1, 1 } do
		put(
			"GymSteel",
			V3(thick + POST_PROUD * 2, tall - CAP_PROUD, POST_W),
			V3(0, (tall - CAP_PROUD) / 2, side * (long - POST_W) / 2)
		)
		put(
			"GymSteel",
			V3(thick + FOOT_REACH * 2, FOOT_H, FOOT_W),
			V3(0, FOOT_H / 2, side * (long / 2 - FOOT_INSET))
		)
	end

	local panels = math.max(1, math.round(bodyLong / PANEL_TARGET_W))
	local panelW = (bodyLong - PANEL_GAP * (panels + 1)) / panels
	local panelH = bodyH - PANEL_MARGIN * 2
	local panelY = bodyBottom + bodyH / 2
	for index = 1, panels do
		local z = -bodyLong / 2 + PANEL_GAP + panelW / 2 + (index - 1) * (panelW + PANEL_GAP)
		for _, face in { -1, 1 } do
			local x = face * (bodyThick / 2 + PANEL_PROUD / 2)
			put("GymVinylLight", V3(PANEL_PROUD, panelH, panelW), V3(x, panelY, z))
			put(
				"GymLine",
				V3(STRIPE_PROUD, STRIPE_H, panelW),
				V3(x + face * (PANEL_PROUD + STRIPE_PROUD) / 2, panelY + panelH / 2 - STRIPE_DROP, z)
			)
		end
	end
	return built
end

-- A painted mark over one pad: a white border, a filled square and a smaller
-- shape inside it.
local function buildMark(parent: Instance, pad: BasePart)
	local model = Instance.new("Model")
	model.Name = pad.Name
	model.Parent = parent

	local roles = PAD_FILL[#PAD_FILL]
	for _, entry in PAD_FILL do
		if pad.Name:sub(1, #entry.prefix) == entry.prefix then
			roles = entry
			break
		end
	end

	-- From the pad's underside, which lies on the floor.
	local origin = pad.CFrame * CFrame.new(0, -pad.Size.Y / 2, 0)
	local w, d = pad.Size.X, pad.Size.Z
	local function put(role: string, partSize: Vector3, name: string, shape: string?)
		local cf = origin * CFrame.new(0, partSize.Y / 2, 0)
		if shape == "Cylinder" then
			-- A cylinder's axis is its X: stand it up, and its height is Size.X.
			cf = origin * CFrame.new(0, partSize.X / 2, 0) * CFrame.Angles(0, 0, math.pi / 2)
		end
		ART.prim(model, { role = role, size = partSize, cf = cf, name = name, shape = shape, shadow = false })
	end
	put("GymLine", V3(w + MARK_BORDER * 2, MARK_BASE_H, d + MARK_BORDER * 2), "Border")
	put(roles.fill, V3(w, MARK_FILL_H, d), "Fill")
	local across = math.min(w, d)
	put("GymLine", V3(MARK_INNER_H, across * MARK_RING_FRACTION, across * MARK_RING_FRACTION), "Ring", "Cylinder")
	put(
		roles.inner,
		V3(MARK_INNER_H + 0.04, across * MARK_INNER_FRACTION, across * MARK_INNER_FRACTION),
		"Spot",
		"Cylinder"
	)
end

local screens, marks, artParts = 0, 0, 0
ART.run("Bot duel cover and pads", function()
	local oldArt = dressing:FindFirstChild(OLD_COVER_ART)
	if oldArt then
		oldArt:Destroy()
	end
	for _, box in template.Cover:GetChildren() do
		if box:IsA("BasePart") then
			artParts += buildScreen(box)
			box.Transparency = 1
			box:SetAttribute(SkillConstants.BLOCKS_SIGHT_ATTRIBUTE, true)
			screens += 1
		end
	end
	local padArt = fresh(PAD_ART)
	for _, pad in template.Pads:GetChildren() do
		if pad:IsA("BasePart") then
			buildMark(padArt, pad)
			pad.Transparency = 1
			marks += 1
		end
	end
	for _, part in padArt:GetDescendants() do
		if part:IsA("BasePart") then
			artParts += 1
		end
	end
end)

-- The same checks the island's audit makes, on what this file built.
local problems = 0
for _, root in { template.Cover, dressing[PAD_ART] } do
	for _, part in root:GetDescendants() do
		if part:IsA("BasePart") and part.Parent ~= template.Cover then
			if part.CanCollide or part.CanQuery or part.CanTouch or not part.Anchored then
				problems += 1
			end
			if next(part:GetAttributes()) ~= nil then
				problems += 1
			end
		end
	end
end
return string.format(
	"Bot duel: %d screens, %d floor marks, %d art parts\nproblems: %d",
	screens, marks, artParts, problems
)
