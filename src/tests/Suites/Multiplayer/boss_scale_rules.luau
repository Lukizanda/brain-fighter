--!strict

----------------------------------------------------------------------
-- boss_scale_rules — the scaling arithmetic
----------------------------------------------------------------------
-- Health for N fighters, and the line past which a new one adds none.
----------------------------------------------------------------------

local ServerScriptService = game:GetService("ServerScriptService")

local Rules = require(ServerScriptService.Server.Boss.Scripts.BossScaleRules)

type Ctx = { failures: { string } }

return {
	name = "boss_scale_rules",

	run = function(ctx: Ctx)
		ctx.failures = {}
		local function expect(label: string, actual: any, expected: any)
			if actual ~= expected then
				table.insert(ctx.failures, string.format("%s: expected %s, got %s", label, tostring(expected), tostring(actual)))
			end
		end

		for n, health in { [1] = 1500, [2] = 2625, [4] = 4875, [6] = 7125 } do
			expect("health for " .. n, Rules.maxHealth(1500, n), health)
		end
		expect("health for nobody", Rules.maxHealth(1500, 0), 1500)

		expect("late under 10%", Rules.isLateStart(0.09), true)
		expect("not late at 10%", Rules.isLateStart(0.10), false)
		expect("health band", Rules.healthBand(0.5), "25-50")
		expect("health band at full", Rules.healthBand(1), "75-100")
	end,

	verify = function(ctx: Ctx): (boolean, string?)
		return #ctx.failures == 0, table.concat(ctx.failures, "; ")
	end,
}
