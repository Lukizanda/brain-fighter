--!strict

----------------------------------------------------------------------
-- ChargeWarningConstants
----------------------------------------------------------------------
-- The duel warning that a rival is charging Inferno
-- (wiki/design/pvp-spells.md § The warning): what the server
-- (server/SpellCast/ChargeWarning) and the client
-- (client/Vfx/ChargeWarningController) must agree on.
----------------------------------------------------------------------

local ChargeWarningConstants = {}

-- On the caster's character: the UserId of the player being warned about it.
-- Absent while nobody is. ChargeWarning is its one writer.
ChargeWarningConstants.ATTRIBUTE = "_chargeWarning"

-- The spell warned of (Inferno). Blizzard's floor ring is its own warning.
ChargeWarningConstants.COLOR = "red"
ChargeWarningConstants.TIER = 3

-- How long before the spell can be released the warning starts: 1.7 s into
-- Inferno's 3 s hold. Past the 1.5 s the duel bot holds a Fireball, so that
-- one raises no false alarm, and long enough to notice and tap Shield twice.
ChargeWarningConstants.LEAD_SEC = 1.3

-- How often the server looks again, at the hold, the mana and the sight.
ChargeWarningConstants.CHECK_INTERVAL_SEC = 0.1

return ChargeWarningConstants
