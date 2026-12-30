--!strict

----------------------------------------------------------------------
-- makeInert
----------------------------------------------------------------------
-- Makes `part` something only the eye meets, for geometry a status visual
-- welds onto a live rig. Returns the same part.
--
--   CanQuery off: spell targeting, projectile sweeps and block taps all ray
--     through workspace, and a shell round a body would swallow them.
--   Massless: the part joins the rig's assembly and must not weigh it down.
--
-- Unanchored, because it is welded; an effect that flies its parts by hand
-- anchors them itself.
----------------------------------------------------------------------

local function makeInert<T>(part: T & BasePart): T
	part.Anchored = false
	part.CanCollide = false
	part.CanQuery = false
	part.CanTouch = false
	part.CastShadow = false
	part.Massless = true
	return part
end

return makeInert
