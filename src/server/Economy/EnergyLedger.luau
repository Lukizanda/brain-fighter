--!strict

----------------------------------------------------------------------
-- EnergyLedger
----------------------------------------------------------------------
-- The server's answer to "could this player afford that spell?".
--
-- Energy itself still lives client-side in client/PlayerSession — this
-- module does not mirror EnergyReservoirs. It tracks two things per
-- player, both derived from traffic the server already sees or is now
-- told about:
--
--   held    — the letters consumed since that player's last memorize,
--             credited from accepted ConsumeBlock fires;
--   ceiling — per-color energy earned minus spent, credited from
--             validated memorizes and debited on accepted casts.
--
-- The pairing is the point. Crediting energy from block traffic alone
-- (the rejected energy-ceiling ledger) saturates the cap within seconds
-- of shooting and passes every cast an active client makes; requiring
-- the player to name the word they spelled, and checking it against the
-- letters they actually took, is what makes spelling non-optional.
--
-- Deliberately NOT authoritative: this refuses casts a player provably
-- could not have paid for, and is silent about everything else. The
-- full mirror (LetterBlock -> WordBuffer -> Dictionary -> EnergyEconomy
-- server-side) remains the real fix, and this is a stepping stone to it
-- rather than a replacement.
--
-- Keyed by UserId rather than Player so the suite can drive it without
-- a real Players entry.
--
-- See wiki/systems/SpellCastService.md § Validated memorize.
----------------------------------------------------------------------

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Colors = require(ReplicatedStorage.Shared.Core.Colors)
local Logger = require(ReplicatedStorage.Shared.Core.Logger)
-- Only for CAP_PER_COLOR (line ~282) — the color list itself now comes
-- from Core.Colors, not this require.
local EnergyReservoirs = require(ReplicatedStorage.Shared.EnergyReservoirs)
local MemorizeAction = require(ReplicatedStorage.Shared.MemorizeAction)
local WordBuffer = require(ReplicatedStorage.Shared.WordBuffer)
local Wildcard = require(ReplicatedStorage.Shared.Wildcard)

local EconomyConstants = require(script.Parent.EconomyConstants)

local log = Logger.new("EnergyLedger")

local EMPTY = 0
local SINGLE_LETTER_LENGTH = 1
local FIRST_TILE = 1
local NON_ARRAY_REASON = "tiles are not a plain list"

-- The three reservoir colors plus "wild", which is a legal tile color
-- but never a cast color — see EnergyEconomy.splitByColor.
local VALID_TILE_COLORS: { [string]: true } = {
	red = true,
	green = true,
	blue = true,
	[Wildcard.COLOR] = true,
}

export type Verdict = {
	ok: boolean,
	reason: string?,
	-- The tiles were covered by the held set but spell no word. An
	-- ordinary fizzle, not a cheat signal — the distinction matters
	-- because shadow mode's whole output is its failure log, and a
	-- player mistyping FROG as FRGO must not read as an exploit.
	fizzle: boolean?,
	-- Present when ok: what the server independently resolved the
	-- reported tiles to, and what it credited.
	word: string?,
	energyByColor: { [string]: number }?,
}

type Account = {
	-- color -> letter -> count. A wild tile is held under Wildcard.COLOR
	-- with Wildcard.CHAR as its letter, exactly as the buffer holds it.
	held: { [string]: { [string]: number } },
	heldCount: number,
	ceiling: { [string]: number },
}

local accounts: { [number]: Account } = {}

local EnergyLedger = {}

local function newAccount(): Account
	return {
		held = {},
		heldCount = EMPTY,
		ceiling = {},
	}
end

local function accountFor(userId: number): Account
	local account = accounts[userId]
	if not account then
		account = newAccount()
		accounts[userId] = account
	end
	return account
end

-- Normalize a reported tile into the (letter, color) pair the held set
-- is keyed by, or nil if it could not have come from a real block.
--
-- The glyph normalization matters: the buffer stores wildcards as "*"
-- but a hand-rolled payload might send "★", and the two must not be
-- able to name different entries in the same multiset.
local function normalizeTile(tile: any): (string?, string?)
	if typeof(tile) ~= "table" then
		return nil, nil
	end

	local letter = tile.letter
	local color = tile.color
	if typeof(letter) ~= "string" or typeof(color) ~= "string" then
		return nil, nil
	end
	if not VALID_TILE_COLORS[color] then
		return nil, nil
	end

	letter = Wildcard.normalize(string.upper(letter))
	if #letter ~= SINGLE_LETTER_LENGTH then
		return nil, nil
	end

	return letter, color
end

----------------------------------------------------------------------
-- Credit: a block the player actually took
----------------------------------------------------------------------

-- Record one consumed block. Called only from the branch of the
-- ConsumeBlock handler that has already accepted the fire, so a
-- rejected consume never credits — which is what keeps this in step
-- with the client buffer, since Phase 5.7 stage 4 rolls a rejected
-- letter back out of that buffer.
function EnergyLedger.creditBlock(userId: number, letter: string, color: string)
	local normLetter, normColor = normalizeTile({ letter = letter, color = color })
	if not normLetter or not normColor then
		-- A block whose attributes we cannot read is not the player's
		-- fault; stay silent rather than penalizing them for it.
		log:warn(string.format("unreadable block attributes (letter=%s color=%s)", tostring(letter), tostring(color)))
		return
	end

	local account = accountFor(userId)
	local byLetter = account.held[normColor]
	if not byLetter then
		byLetter = {}
		account.held[normColor] = byLetter
	end
	byLetter[normLetter] = (byLetter[normLetter] or EMPTY) + 1
	account.heldCount += 1

	-- Banking telemetry, not a gate. See EconomyConstants.
	if account.heldCount == EconomyConstants.HELD_BANKING_LOG_THRESHOLD then
		log:warn(string.format(
			"userId %d holding %d letters without memorizing (threshold %d) — banking signal, not a rejection",
			userId, account.heldCount, EconomyConstants.HELD_BANKING_LOG_THRESHOLD
		))
	end
end

----------------------------------------------------------------------
-- Memorize: the word, checked against the letters
----------------------------------------------------------------------

-- Validate a reported memorize and credit the energy it was worth.
--
-- `creditOnFailure` credits anyway when the check fails, which is what
-- shadow mode passes: a coverage bug that silently starved the ceiling
-- would cascade into cast rejections and drown the signal this mode
-- exists to collect.
--
-- On success the ENTIRE held set is cleared, not just the letters the
-- word used. That mirrors MemorizeAction.tryMemorize draining the whole
-- buffer — there is no such thing as memorizing a sub-word — and it is
-- also how discards are handled without a second remote: letters the
-- player threw away are cleared on the same event they cleared them.
-- Any resulting divergence leaves the server holding MORE than the
-- client, which is the direction that cannot reject honest play.
function EnergyLedger.reportMemorize(
	userId: number,
	tiles: any,
	creditOnFailure: boolean
): Verdict
	if typeof(tiles) ~= "table" then
		return { ok = false, reason = "payload is not a table" }
	end

	-- Refused before the account is even looked up, so an oversized
	-- payload cannot conjure an account or clear an existing one. This is
	-- the one memorize shape the client is physically incapable of
	-- producing — the buffer drops letters past its cap rather than
	-- growing — so unlike every other check here it refuses in shadow
	-- mode too, and it runs ahead of the per-tile normalization so a
	-- looping client cannot make the ledger walk an unbounded list.
	local reported = #(tiles :: { any })
	if reported > EconomyConstants.MEMORIZE_TILE_CAP then
		return {
			ok = false,
			reason = string.format(
				"reported %d tiles, buffer holds at most %d",
				reported, EconomyConstants.MEMORIZE_TILE_CAP
			),
		}
	end

	-- `#` does not see a string key or one past a gap, so such a table would
	-- walk past the cap. Stops at the first bad key.
	for key in tiles :: { [any]: any } do
		if typeof(key) ~= "number" or key < FIRST_TILE or key > reported or key ~= math.floor(key) then
			return { ok = false, reason = NON_ARRAY_REASON }
		end
	end

	local account = accountFor(userId)

	local normalized: { WordBuffer.Tile } = {}
	local required: { [string]: { [string]: number } } = {}

	for index = FIRST_TILE, reported do
		local letter, color = normalizeTile((tiles :: { any })[index])
		if not letter or not color then
			return { ok = false, reason = "malformed tile" }
		end

		table.insert(normalized, { letter = letter, color = color :: any })

		local byLetter = required[color]
		if not byLetter then
			byLetter = {}
			required[color] = byLetter
		end
		byLetter[letter] = (byLetter[letter] or EMPTY) + 1
	end

	if #normalized == EMPTY then
		return { ok = false, reason = "empty memorize" }
	end

	-- Coverage: every reported tile must be a letter this player took.
	for color, byLetter in required do
		local heldByLetter = account.held[color]
		for letter, count in byLetter do
			local heldCount = heldByLetter and heldByLetter[letter] or EMPTY
			if heldCount < count then
				local verdict: Verdict = {
					ok = false,
					reason = string.format(
						"claimed %d x %s/%s, holds %d",
						count, letter, color, heldCount
					),
				}
				if creditOnFailure then
					EnergyLedger._applyMemorize(account, normalized)
				end
				return verdict
			end
		end
	end

	-- The word is resolved HERE, from the letters, rather than taken
	-- from the client. A payload only names the tiles it holds; which
	-- word a wildcard helped spell is the server's to decide, using the
	-- same scoring the client ran.
	local scored = MemorizeAction.scoreTiles(normalized)
	if not scored then
		-- Covered by the held set, but spells nothing. The client cleared
		-- its buffer on this same event (tryMemorize destroys the letters
		-- on an invalid word), so clear ours and credit nothing — in both
		-- modes, because this is what honest play looks like rather than
		-- something shadow mode is measuring.
		EnergyLedger._applyMemorize(account, normalized)
		return { ok = false, fizzle = true, reason = "tiles spell no word" }
	end

	EnergyLedger._applyMemorize(account, normalized)

	return {
		ok = true,
		word = scored.word,
		energyByColor = scored.energyByColor,
	}
end

-- Clear the held set and credit what the tiles were worth. Split out so
-- the shadow-mode failure path applies exactly the same state change as
-- the success path, rather than an approximation of it.
function EnergyLedger._applyMemorize(account: Account, tiles: { WordBuffer.Tile })
	local scored = MemorizeAction.scoreTiles(tiles)

	account.held = {}
	account.heldCount = EMPTY

	if not scored then
		return
	end

	for color, amount in scored.energyByColor do
		-- Clamped for the same reason the real reservoir clamps: energy
		-- above the cap is discarded on add, so a ceiling that kept it
		-- would price casts the player could never have paid for.
		local credited = (account.ceiling[color] or EMPTY) + amount
		account.ceiling[color] = math.min(credited, EnergyReservoirs.CAP_PER_COLOR)
	end
end

----------------------------------------------------------------------
-- Grant: a word credited without passing through the buffer
----------------------------------------------------------------------

-- Credit a share of `word`'s energy in the single colour `color` (the
-- scramble bomb's defuse). Scored by MemorizeAction.scoreTiles, the same
-- function a memorize uses, so the same dictionary check and the same
-- minimum-energy floor apply; each colour's amount is then
-- math.floor(amount * scale). Floor, so a grant never pays more than its
-- stated share (0.5 of a floored 5 is 2, not 3).
--
-- Touches ONLY the ceiling: the held letters and held count are the
-- player's half-built word and a grant must not disturb them (contrast
-- _applyMemorize, which clears them). The clamp at the reservoir cap is
-- the same one _applyMemorize applies.
--
-- Returns the amounts credited so the caller can send the client exactly
-- these numbers instead of having it recompute them.
function EnergyLedger.creditWordGrant(userId: number, word: string, color: string, scale: number): Verdict
	if typeof(word) ~= "string" or typeof(color) ~= "string" or typeof(scale) ~= "number" then
		return { ok = false, reason = "grant arguments have the wrong types" }
	end
	if not Colors.isSpellColor(color) then
		return { ok = false, reason = string.format("%q is not a reservoir colour", color) }
	end
	if scale ~= scale or scale <= EMPTY or scale > EconomyConstants.WORD_GRANT_SCALE_MAX then
		return { ok = false, reason = string.format("grant scale %s is outside (0, %d]", tostring(scale), EconomyConstants.WORD_GRANT_SCALE_MAX) }
	end

	local tiles: { WordBuffer.Tile } = {}
	for i = 1, #word do
		table.insert(tiles, { letter = string.upper(string.sub(word, i, i)), color = color :: any })
	end

	local scored = MemorizeAction.scoreTiles(tiles)
	if not scored then
		return { ok = false, reason = string.format("%q is not a dictionary word", word) }
	end

	local account = accountFor(userId)
	local amounts: { [string]: number } = {}
	for amountColor, amount in scored.energyByColor do
		local share = math.floor(amount * scale)
		amounts[amountColor] = share
		local credited = (account.ceiling[amountColor] or EMPTY) + share
		account.ceiling[amountColor] = math.min(credited, EnergyReservoirs.CAP_PER_COLOR)
	end

	return { ok = true, word = scored.word, energyByColor = amounts }
end

----------------------------------------------------------------------
-- Cast: the price check
----------------------------------------------------------------------

-- True when the player has provably earned enough of `color` to pay
-- `cost`. Pure — the caller decides what to do with a false, which is
-- what lets shadow mode log a verdict without acting on it.
function EnergyLedger.checkCast(userId: number, color: string, cost: number): (boolean, string?)
	local account = accounts[userId]
	local available = account and account.ceiling[color] or EMPTY
	if available < cost then
		return false, string.format("%s cast costs %d, ledger has %d", color, cost, available)
	end
	return true, nil
end

function EnergyLedger.debitCast(userId: number, color: string, cost: number)
	local account = accountFor(userId)
	local available = account.ceiling[color] or EMPTY
	account.ceiling[color] = math.max(EMPTY, available - cost)
end

----------------------------------------------------------------------
-- Dev seam
----------------------------------------------------------------------

-- Set a colour's ceiling outright, bypassing the earn path.
--
-- The dev mana cheat exists because a playtester needs a loaded spell
-- bar in seconds, and spelling four words to get one is not a test of
-- the thing being tested. It fills the client's reservoirs directly, so
-- without a matching write here the two halves disagree and every cheat
-- cast dies at `checkCast` — which is exactly what happened when
-- ENFORCE flipped to true.
--
-- Set rather than add, mirroring the client's fill: pressing 2 after 4
-- must take you down to T2 on both sides, or the cheat quietly leaves
-- the server richer than the player.
--
-- Callers are responsible for the guard. `EconomyService` is the only
-- one, and it refuses outside Studio.
function EnergyLedger.devSetCeiling(userId: number, color: string, amount: number)
	local account = accountFor(userId)
	account.ceiling[color] = math.clamp(amount, EMPTY, EnergyReservoirs.CAP_PER_COLOR)
end

----------------------------------------------------------------------
-- Lifecycle
----------------------------------------------------------------------

function EnergyLedger.forget(userId: number)
	accounts[userId] = nil
end

-- Clear the accounts of everyone who is starting a round, and report how
-- many of them actually had state to clear.
--
-- The client zeroes its reservoirs on the same transition, so without
-- this the server's ceiling accumulates across rounds and lobby banking
-- while the client's does not — leaving the ledger permanently richer
-- than the thing it is meant to price, which is a check that can never
-- refuse anything. Reset rather than forget, because a player mid-round
-- is not leaving: the entry is theirs again the moment they shoot.
function EnergyLedger.resetRound(userIds: { number }): number
	local cleared = EMPTY
	for _, userId in userIds do
		local account = accounts[userId]
		if account then
			cleared += 1
			account.ceiling = {}
		end
	end
	return cleared
end

-- Test seam: the ledger is a per-server singleton because there is one
-- economy per server, so a suite needs a way back to a clean slate.
function EnergyLedger.reset()
	accounts = {}
end

-- Read-only view for tests and telemetry.
function EnergyLedger.snapshot(userId: number): { heldCount: number, ceiling: { [string]: number } }
	local account = accounts[userId]
	if not account then
		return { heldCount = EMPTY, ceiling = {} }
	end
	return {
		heldCount = account.heldCount,
		ceiling = table.clone(account.ceiling),
	}
end

return EnergyLedger
