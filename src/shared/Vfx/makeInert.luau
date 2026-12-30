--!strict

----------------------------------------------------------------------
-- makeInert
----------------------------------------------------------------------
-- Makes `part` something only the eye meets: every part an effect draws.
-- Returns the same part.
--
--   CanQuery off: spell targeting, projectile sweeps and block taps all ray
--     through workspace, and a shell round a body would swallow them.
--   Massless: the part joins the rig's assembly and must not weigh it down.
--
-- Unanchored unless `anchored` is true: a shell is welded to its rig, while an
-- effect that flies or parks its parts by hand anchors them.
----------------------------------------------------------------------

local function makeInert<T>(part: T & BasePart, anchored: boolean?): T
	part.Anchored = anchored == true
	part.CanCollide = false
	part.CanQuery = false
	part.CanTouch = false
	part.CastShadow = false
	part.Massless = true
	return part
end

return makeInert
