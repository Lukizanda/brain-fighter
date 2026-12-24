--!strict

----------------------------------------------------------------------
-- Combatant
----------------------------------------------------------------------
-- A fighter that is not a `Player`: today, a bot duel's opponent. It has
-- the two fields scoring reads off a Player (`UserId`, `Name`) plus the
-- rig it is currently embodied by.
--
-- One per session, created by its `RoundManager`; read it with
-- `session:getOpponent()`. The table's identity is its score-row key, so
-- never send it through a BindableEvent (tables are copied). Consumers
-- that only have a damaged or damaging rig match on `Character`.
--
-- `UserId` is unique per combatant and never reused within a server: it keys
-- server-wide state (pop rate limit, energy ledger, collect stream), so two
-- sessions' bots must not share one. Read it off the combatant; there is no
-- constant that identifies "the bot".
--
-- `Character` has one writer: whatever owns the bot's body.
----------------------------------------------------------------------

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local GameModeConstants = require(ReplicatedStorage.Shared.GameMode.GameModeConstants)

export type Combatant = {
	UserId: number,
	Name: string,
	Character: Model?,
	isBot: true,
}

local Combatant = {}

-- Counts down from the constant. Server-wide because this module is required
-- once per VM and only the server creates combatants.
local nextUserId = GameModeConstants.BOT_OPPONENT_FIRST_USER_ID

function Combatant.new(): Combatant
	local userId = nextUserId
	nextUserId -= 1
	return {
		UserId = userId,
		Name = GameModeConstants.BOT_OPPONENT_NAME,
		Character = nil,
		isBot = true,
	}
end

-- Safe on any score key. Reading `.isBot` directly off a real Player is an
-- error, so ask here.
function Combatant.isBot(key: any): boolean
	return typeof(key) ~= "Instance" and key.isBot == true
end

return Combatant
