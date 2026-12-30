-- Gym dress pass: points of interest. Takes the old rock landmarks (Dress_POI)
-- off the island and puts the five school landmarks on their spots. Claims no
-- greybox part; every Collide_ proxy is dropped. Run gym/kits/poi.luau first:
--   return require(game.ServerStorage.LevelArtRun:Clone())("gym/dress/poi.luau")
local ART = require(game.ServerStorage.LevelArtPrelude:Clone())

local PASS = "Gym_POI"
local KIT = "Kit_GymPOI"

-- ART.POI_SPOTS adjusted for the gym pieces. x / z / yaw start from the old spot;
-- `ground` is where the asset origin goes, in studs over the court (the pivot is
-- half the footprint height above it).
local SPOTS = {
	-- Old arch spot moved 9 along its wall and squared to it: clear of the roof
	-- post at truss z+110 and 14 short of Hold_Stones, which caps the clearance:
	-- any further from the post and the goal is inside that 14.
	{ poi = "POI_GoalFrame", x = 839.45, z = 647.11, yaw = 47.4, ground = 16, why = "marks the Stones exit" },
	-- Old geode spot moved 10 along its wall: clear of the post at truss z-110.
	{ poi = "POI_TrophyCase", x = 847.19, z = 424.42, yaw = 148.7, ground = 18, why = "marks the Overhang" },
	-- 1.4 toward the court, up to the back of the lip: less of its base past the floor's edge.
	{ poi = "POI_Grandstand", x = 902.63, z = 496.49, yaw = 102, ground = 0, why = "home landmark by the arrival point" },
	{ poi = "POI_SchoolBell", x = 614.1, z = 625.7, yaw = 41, ground = -0.6, why = "lies along the Spit" },
	{ poi = "POI_ClockTower", x = 546.6, z = 491.7, yaw = 260, ground = 0, why = "opposite the arrival, past the dais" },
}

ART.run("LevelArt: remove rock POIs", function()
	ART.undress("Dress_POI")
end)

return ART.dress(PASS, function(folder)
	local floorY = ART.islandCenter().Y
	for _, spot in SPOTS do
		local source = ART.root():FindFirstChild(KIT) and ART.root()[KIT]:FindFirstChild(spot.poi)
		assert(source, "run gym/kits/poi.luau first: no " .. spot.poi)
		local height = source.PrimaryPart.Size.Y
		local at = Vector3.new(spot.x, floorY + spot.ground + height / 2, spot.z)
		ART.placePoi(folder, spot.poi, at, spot.yaw, spot.why, KIT)
	end
end)
