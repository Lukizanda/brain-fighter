--!strict

----------------------------------------------------------------------
-- BotDuelTags
----------------------------------------------------------------------
-- The names a bot duel's rig is published under, shared because the
-- server stamps them (`BotDuel/BotRig`) and clients read them
-- (`NameplateGui`). Tunables live server-side in `BotDuelConstants`.
--
-- The rig also carries the `NPC` tag, which is what makes it a combatant
-- to the skill pipeline, the status VFX and the client auto-target.
-- `RIG_TAG` only says which of those rigs is a duel bot.
----------------------------------------------------------------------

local BotDuelTags = {}

-- CollectionService tag on the bot's rig.
BotDuelTags.RIG_TAG = "DuelBot"

-- The combatant's `UserId` (negative), on the rig. The one id its score
-- row, energy ledger and collect stream are keyed by.
BotDuelTags.ACTOR_ID_ATTRIBUTE = "ActorId"

-- Player-facing name a nameplate shows; the same attribute the training
-- dummy carries.
BotDuelTags.NAMEPLATE_LABEL_ATTRIBUTE = "NameplateLabel"

-- What the brain is doing (think, pop, memorize, decide, charge, hunt), so a
-- pause can be told from a stall. `DuelBot` is the sole writer.
BotDuelTags.STATE_ATTRIBUTE = "BotState"

return BotDuelTags
