--!strict

----------------------------------------------------------------------
-- BotDuelLossTip
----------------------------------------------------------------------
-- Tells a beaten human what killed them; `BotDuelTipGui` words and draws it.
----------------------------------------------------------------------

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local remote = ReplicatedStorage.Shared.BotDuel.Remotes.BotDuelLossTip :: RemoteEvent

local BotDuelLossTip = {}

local function deliver(player: Player, cause: string)
	if player.Parent then
		remote:FireClient(player, cause)
	end
end

local sender: (Player, string) -> () = deliver

-- Test seam: nil restores the remote.
function BotDuelLossTip.setSender(replacement: ((Player, string) -> ())?)
	sender = replacement or deliver
end

-- `cause` is the killing blow's damage cause (a spell's name).
function BotDuelLossTip.send(player: Player, cause: string)
	sender(player, cause)
end

return BotDuelLossTip
