--!strict

----------------------------------------------------------------------
-- BossHudSync
----------------------------------------------------------------------
-- Catches up a player who joins an arena whose boss is already fighting.
-- BossService's broadcasts are events, so without this a late joiner has
-- no boss bar until the boss is next hurt or changes phase.
--
-- Watches each player's `ArenaId` attribute (SessionRegistry publishes it
-- after the roster move) and hands the arena's live boss state to `send`.
-- What "live" means and how it is sent belong to BossService, which passes
-- both in.
----------------------------------------------------------------------

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Arena = require(ReplicatedStorage.Shared.GameMode.Arena)

export type State = {
	health: number,
	maxHealth: number,
	phaseIndex: number,
	-- The fight's scale, for the bar's "×N".
	fighters: number,
}

type Lookup = (arenaId: string) -> State?
type Send = (player: Player, state: State) -> ()

local BossHudSync = {}
BossHudSync.__index = BossHudSync

export type Watcher = typeof(setmetatable(
	{} :: {
		_lookup: Lookup,
		_send: Send,
		_connections: { [Player]: RBXScriptConnection },
	},
	BossHudSync
))

function BossHudSync.new(lookup: Lookup, send: Send): Watcher
	return setmetatable({
		_lookup = lookup,
		_send = send,
		_connections = {},
	}, BossHudSync)
end

function BossHudSync.watch(self: Watcher, player: Player)
	if self._connections[player] then
		return
	end
	self._connections[player] = player:GetAttributeChangedSignal(Arena.ID_ATTRIBUTE):Connect(function()
		local arenaId = player:GetAttribute(Arena.ID_ATTRIBUTE)
		if type(arenaId) ~= "string" then
			return
		end
		local state = self._lookup(arenaId)
		if state then
			self._send(player, state)
		end
	end)
end

function BossHudSync.forget(self: Watcher, player: Player)
	local connection = self._connections[player]
	if connection then
		connection:Disconnect()
		self._connections[player] = nil
	end
end

function BossHudSync.destroy(self: Watcher)
	for _, connection in self._connections do
		connection:Disconnect()
	end
	table.clear(self._connections)
end

return BossHudSync
