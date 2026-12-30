--!strict

----------------------------------------------------------------------
-- BotDuelAnalytics
----------------------------------------------------------------------
-- The bot duel's analytics events, sent through the Analytics system's sink.
-- `BotDuelService` calls it. See wiki/design/bot-duel.md § Honesty, rewards,
-- analytics.
--
-- `pvp_queue_after_bot` counts a human duel actually starting for someone who
-- practised against the bot in this server: the queue press itself is the
-- Lobby's and is not observed here.
----------------------------------------------------------------------

local ServerScriptService = game:GetService("ServerScriptService")

local AnalyticsConstants = require(ServerScriptService.Server.Analytics.AnalyticsConstants)
local AnalyticsSink = require(ServerScriptService.Server.Analytics.AnalyticsSink)

local BotDuelAnalytics = {}

BotDuelAnalytics.Event = {
	Start = "bot_duel_start",
	End = "bot_duel_end",
	PvpAfterBot = "pvp_queue_after_bot",
}

BotDuelAnalytics.Outcome = {
	Win = "win",
	Loss = "loss",
	Draw = "draw",
	Abandoned = "abandoned",
}

local Field = AnalyticsConstants.Field

local COUNT_VALUE = 1

local replacementSink: AnalyticsSink.Sink? = nil

-- Test seam: nil restores the server's shared sink.
function BotDuelAnalytics.setSink(replacement: AnalyticsSink.Sink?)
	replacementSink = replacement
end

local function send(player: Player, event: string, value: number, fields: AnalyticsSink.Fields?)
	local sink = replacementSink or AnalyticsSink.shared()
	sink:custom(player, event, value, fields)
end

function BotDuelAnalytics.started(player: Player, tier: string, source: string)
	send(player, BotDuelAnalytics.Event.Start, COUNT_VALUE, { [Field.One] = tier, [Field.Two] = source })
end

-- The value is the duel's length in seconds.
function BotDuelAnalytics.ended(player: Player, tier: string, outcome: string, durationSec: number)
	send(player, BotDuelAnalytics.Event.End, durationSec, { [Field.One] = tier, [Field.Two] = outcome })
end

function BotDuelAnalytics.pvpAfterBot(player: Player)
	send(player, BotDuelAnalytics.Event.PvpAfterBot, COUNT_VALUE, nil)
end

return BotDuelAnalytics
