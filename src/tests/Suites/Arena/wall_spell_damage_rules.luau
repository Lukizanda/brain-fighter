--!strict

----------------------------------------------------------------------
-- wall_spell_damage_rules
----------------------------------------------------------------------
-- A wall with `SpellDamage` (duel cover) wears down by SPELL_WALL_DAMAGE from
-- a caster of its own arena, and by nothing else: not from another arena, not
-- from a spell with no entry, not from a slam that is not the boss's. The
-- same shots leave a wall without the attribute alone. Every shot in the
-- spell roster has an entry, so a new one cannot be forgotten.
----------------------------------------------------------------------

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerStorage = game:GetService("ServerStorage")

local C = require(ReplicatedStorage.Shared.Arena.BreakableWallConstants)
local SpellRegistry = require(ReplicatedStorage.Shared.SpellRegistry)
local breakableWallFixture = require(ServerStorage.Tests.Helpers.breakableWallFixture)

local TEST_ARENA = "BreakableWallTestSpells"
local OTHER_ARENA = "BreakableWallTestSpellsOther"
local MAX_HEALTH = 4
local SLAM_RADIUS = 30
local COLORS: { SpellRegistry.Color } = { "red", "green", "blue" }

type Ctx = {
	bwFixture: breakableWallFixture.Fixture?,
	bwFailure: string?,
}

local function missingShot(): string?
	for _, color in COLORS do
		for tier = 1, SpellRegistry.tierCount(color) do
			local spec = SpellRegistry.getSpell(color, tier)
			for _, skill in { spec.skill, spec.duelSkill or spec.skill } do
				if skill.delivery == "projectile" and C.SPELL_WALL_DAMAGE[skill.name] == nil then
					return skill.name
				end
			end
		end
	end
	return nil
end

return {
	name = "wall_spell_damage_rules",

	setup = function(ctx: Ctx)
		ctx.bwFixture = breakableWallFixture.new(TEST_ARENA)
	end,

	run = function(ctx: Ctx)
		local fixture = ctx.bwFixture :: breakableWallFixture.Fixture
		local missing = missingShot()
		if missing then
			ctx.bwFailure = missing .. " is a shot with no SPELL_WALL_DAMAGE entry"
			return
		end

		local cover = fixture:wall("Cover", { maxHealth = MAX_HEALTH, spellDamage = true })
		local bossOnly = fixture:wall("BossOnly", { maxHealth = MAX_HEALTH })
		local duelist = fixture:duelist()
		local outsider = fixture:duelist(OTHER_ARENA)
		fixture:settle()

		local function expect(label: string, wall: BasePart, health: number, state: string): boolean
			if fixture:healthOf(wall) == health and fixture:stateOf(wall) == state then
				return true
			end
			ctx.bwFailure = string.format("%s: health=%s state=%s, expected %d/%s",
				label, tostring(fixture:healthOf(wall)), tostring(fixture:stateOf(wall)), health, state)
			return false
		end

		fixture:shots(cover, "Fireball", outsider, 1)
		if not expect("a shot from another arena", cover, MAX_HEALTH, C.State.Intact) then
			return
		end
		fixture:shots(cover, "Fireball", nil, 1)
		if not expect("a shot with no caster", cover, MAX_HEALTH, C.State.Intact) then
			return
		end
		fixture:shots(cover, "Inferno", duelist, 1)
		if not expect("a spell with no entry", cover, MAX_HEALTH, C.State.Intact) then
			return
		end
		fixture:slam(cover.Position, SLAM_RADIUS, duelist)
		if not expect("a duelist's slam", cover, MAX_HEALTH, C.State.Intact) then
			return
		end
		fixture:shots(bossOnly, "Fireball", duelist, 1)
		if not expect("a shot at a boss-only wall", bossOnly, MAX_HEALTH, C.State.Intact) then
			return
		end

		-- Four Firebolts or two Fireballs, a stage at a time.
		fixture:shots(cover, "Firebolt", duelist, 1)
		if not expect("one Firebolt", cover, 3, C.State.Intact) then
			return
		end
		fixture:shots(cover, "Firebolt", duelist, 1)
		if not expect("two Firebolts", cover, 2, C.State.Cracked) then
			return
		end
		fixture:shots(cover, "Firebolt", duelist, 1)
		if not expect("three Firebolts", cover, 1, C.State.Critical) then
			return
		end
		fixture:shots(cover, "Fireball", duelist, 1)
		if not expect("a last Fireball", cover, 0, C.State.Broken) then
			return
		end
		if cover.CanCollide or cover.CanQuery or cover.CanTouch then
			ctx.bwFailure = "broken cover is still solid"
		end
	end,

	verify = function(ctx: Ctx): (boolean, string?)
		return ctx.bwFailure == nil, ctx.bwFailure
	end,

	teardown = function(ctx: Ctx)
		if ctx.bwFixture then
			ctx.bwFixture:destroy()
		end
	end,
}
