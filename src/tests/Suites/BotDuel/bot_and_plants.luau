--!strict

----------------------------------------------------------------------
-- bot_and_plants — the bot with its own Pootunia, and with the human's
----------------------------------------------------------------------
-- Hurt, it plants one, once, and stays beside it. At the human's plant it
-- shoots one Firebolt: only when it noticed the plant, can pay, has a line
-- and there is time left on it. It walks out from under a bomb it noticed, and
-- stands under one it did not.
----------------------------------------------------------------------

local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")
local ServerStorage = game:GetService("ServerStorage")

local PlaytestPersonas = require(ReplicatedStorage.Shared.Playtest.PlaytestPersonas)
local Pootunia = require(ReplicatedStorage.Shared.Skills.Pootunia)
local PootuniaConstants = require(ReplicatedStorage.Shared.Vfx.PootuniaConstants)
local SpellRegistry = require(ReplicatedStorage.Shared.SpellRegistry)
local brainFixture = require(ServerStorage.Tests.Helpers.botBrainFixture)
local duelFixture = require(ServerStorage.Tests.Helpers.botDuelFixture)

local ARENA = "BT_plants"
local START = 1000
local LATER = START + 10
local HURT = 40
local FULL = 100
local FAR_STUDS = 25
-- Off its spawn pad, which is raised.
local OFF_PAD = Vector3.new(0, 0, 12)
local WALK_SEC = 4
local TICK_SEC = 0.1
local FLIGHT_SEC = 2
local WALL_SIZE = Vector3.new(2, 14, 40)

type Ctx = { player: Player?, opened: brainFixture.Brain?, problems: { string } }

return {
	name = "bot_and_plants",

	setup = function(ctx: Ctx)
		ctx.problems = {}
	end,

	run = function(ctx: Ctx)
		local player = ctx.player
		if not player then
			return
		end
		local function check(condition: any, message: string)
			if not condition then
				table.insert(ctx.problems, message)
			end
		end
		local CastPipeline = require(ServerScriptService.Server.SpellCast.CastPipeline) :: any
		local opened = brainFixture.open(ARENA, player)
		ctx.opened = opened
		local brain, body = opened.brain, opened.body
		local botId = opened.duel.combatant.UserId
		local energy = brainFixture.energy()
		local green = SpellRegistry.getSpell("green", 3)
		local firebolt = SpellRegistry.getSpell("red", 1)
		brainFixture.waitUnprotected(player)
		local character = player.Character
		if not character then
			check(false, "no character")
			return
		end

		-- Thinking for as long as this test lasts: on the spot, or walking.
		local function think(roaming: boolean)
			brain.state = "think"
			brain._deadline = math.huge
			brain._roaming = roaming
		end

		-- Its own.
		energy.devSetCeiling(botId, "green", green.cost)
		body.humanoid.Health = HURT
		local choice = brain:choose(body, START)
		check(choice and choice.color == "green" and choice.tier == 3, "hurt, it does not plant one")
		body.model:PivotTo(body.model:GetPivot() + OFF_PAD)
		task.wait()
		check(brain:cast(body, "green", 3, START), "its Pootunia was refused")
		local own = Pootunia.plantOf(body.model)
		check(own, "no plant of its own stands")
		energy.devSetCeiling(botId, "green", green.cost)
		choice = brain:choose(body, LATER)
		check(not choice or choice.color ~= "green" or choice.tier ~= 3, "it plants a second beside the first")
		energy.devSetCeiling(botId, "green", 0)
		if own then
			local foot = own:GetPivot().Position
			body.model:PivotTo(body.model:GetPivot() + Vector3.new(0, 0, FAR_STUDS))
			think(true)
			local startedAt = os.clock()
			while os.clock() - startedAt < WALK_SEC do
				brain:tick(body, os.clock())
				task.wait(TICK_SEC)
			end
			local offset = (body.root.Position - foot) * Vector3.new(1, 0, 1)
			check(offset.Magnitude <= PlaytestPersonas.BESIDE_PLANT_STUDS + 1, "hurt, it walked to " .. offset.Magnitude .. " from its plant")
			Pootunia.endArena(ARENA)
		end

		-- The human's.
		body.humanoid.Health = FULL
		energy.devSetCeiling(player.UserId, "green", green.cost)
		local ok, reason = CastPipeline.cast(player.UserId, character, "green", 3, nil, nil)
		check(ok, "the human's Pootunia was refused: " .. tostring(reason))
		local plant = Pootunia.plantOf(character)
		if not plant then
			check(false, "no plant of the human's stands")
			return
		end
		local realChance = brain._persona.reactChance
		local persona = table.clone(brain._persona)
		brain._persona = persona
		persona.reactChance = 0
		brain:_watchPlant(body, START)
		check(brain._shootPlantAt == nil, "it reacts to a plant it did not notice")
		persona.reactChance = 1
		brain._seenPlant = nil
		brain:_watchPlant(body, START)
		persona.reactChance = realChance
		local mana = { red = firebolt.cost, green = 0, blue = 0 }
		check(not brain:_wantsPlant(body, mana, START), "it reacts at once")
		check(brain:_wantsPlant(body, mana, LATER), "it leaves the human's plant alone")
		check(not brain:_wantsPlant(body, { red = firebolt.cost - 1, green = 0, blue = 0 }, LATER), "it wants a shot it cannot pay for")
		local middle = (body.root.Position + plant:GetPivot().Position) / 2 - duelFixture.ORIGIN
		local wall = duelFixture.wall(opened.duel, WALL_SIZE, middle)
		task.wait()
		check(not brain:_wantsPlant(body, mana, LATER), "it wants to shoot through a wall")
		wall:Destroy()
		task.wait()

		-- The caster steps out of the way.
		character:PivotTo(character:GetPivot() + Vector3.new(0, 0, -FAR_STUDS))
		energy.devSetCeiling(botId, "red", firebolt.cost)
		check(brain:cast(body, "red", 1, LATER, plant), "its Firebolt at the plant was refused")
		task.wait(FLIGHT_SEC)
		local plantHumanoid = plant:FindFirstChildOfClass("Humanoid")
		check(plantHumanoid and plantHumanoid.Health < plantHumanoid.MaxHealth, "its Firebolt did not hurt the plant")

		-- Its bombs, at a bot that stands thinking, so only a bomb moves it.
		energy.devSetCeiling(player.UserId, "green", green.cost)
		check(CastPipeline.cast(player.UserId, character, "green", 3, nil, nil), "the human's second Pootunia was refused")
		think(false)
		local story = "unhurt"
		local function takenFromNextBomb(chance: number): number
			local noticing = table.clone(brain._persona)
			noticing.reactChance = chance
			local before = brain._persona
			brain._persona = noticing
			-- The one before it may still be a cloud under the bot.
			for _, old in CollectionService:GetTagged(PootuniaConstants.BOMB_TAG) do
				old:Destroy()
			end
			local bomb = CollectionService:GetInstanceAddedSignal(PootuniaConstants.BOMB_TAG):Wait()
			local health = body.humanoid.Health
			local centre = (bomb :: BasePart).Position
			local firedAt = os.clock()
			story = "unhurt"
			while bomb.Parent do
				brain:tick(body, os.clock())
				if story == "unhurt" and body.humanoid.Health < health then
					local out = ((body.root.Position - centre) * Vector3.new(1, 0, 1)).Magnitude
					story = string.format("hurt %.2f s after the shot, %.1f studs from the middle", os.clock() - firedAt, out)
				end
				task.wait()
			end
			task.wait()
			brain._persona = before
			return health - body.humanoid.Health
		end
		check(takenFromNextBomb(0) > 0, "a bomb it did not notice missed it")
		check(takenFromNextBomb(1) == 0, "a bomb it noticed: " .. story)
	end,

	teardown = function(ctx: Ctx)
		brainFixture.close(ctx.opened)
	end,

	verify = function(ctx: Ctx): (boolean, string?)
		if not ctx.player then
			return false, "no player on the server"
		end
		if #ctx.problems > 0 then
			return false, table.concat(ctx.problems, "; ")
		end
		return true, nil
	end,
}
