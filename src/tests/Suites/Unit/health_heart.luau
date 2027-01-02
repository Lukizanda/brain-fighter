--!strict
-- The health heart: when health counts as low, and that the heart empties,
-- shows its shield and warns.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local HealthHeartBuilder = require(ReplicatedStorage.Shared.Hud.HealthHeartBuilder)
local LowHealth = require(ReplicatedStorage.Shared.Hud.LowHealth)

local MAX = 100
local TWEEN_SEC = 0.6

return {
	name = "health_heart",

	verify = function(): (boolean, string?)
		local problems: { string } = {}
		local function check(condition: any, message: string)
			if not condition then
				table.insert(problems, message)
			end
		end

		check(not LowHealth.isLow(MAX, MAX), "full health is low")
		check(LowHealth.isLow(MAX * LowHealth.FRACTION, MAX), "the threshold itself is not low")
		check(not LowHealth.isLow(0, MAX), "a dead player is warned")
		check(not LowHealth.isLow(0, 0), "no health at all is low")

		local heart = HealthHeartBuilder.build()
		heart.gui.Parent = ReplicatedStorage
		local function piece(name: string): Frame
			return heart.gui:FindFirstChild(name) :: Frame
		end
		local function cutOf(name: string): NumberSequence
			return (piece(name):FindFirstChildOfClass("UIGradient") :: UIGradient).Transparency
		end

		heart:setValue(0, MAX)
		heart:setShield(0)
		heart:setLow(false, false)
		task.wait(TWEEN_SEC)
		check(cutOf("FillPoint").Keypoints[1].Value == 1 and #cutOf("FillPoint").Keypoints == 2, "an empty heart has fill")
		check((heart.gui:FindFirstChild("Number") :: TextLabel).Text == "0", "the number is wrong")
		check(not piece("ShieldPoint").Visible and not piece("GlowPoint").Visible, "a rim shows with nothing to say")

		heart:setValue(MAX, MAX)
		heart:setShield(1)
		heart:setLow(true, true)
		task.wait(TWEEN_SEC)
		for _, name in { "FillPoint", "FillLeft", "FillRight" } do
			check(cutOf(name).Keypoints[1].Value == 0, name .. " is not full")
		end
		check(piece("ShieldPoint").Visible and piece("GlowPoint").Visible, "a rim is missing")
		check((heart.gui:FindFirstChildOfClass("UIScale") :: UIScale).Scale == 1, "it beats with reduced effects")
		heart:destroy()

		if #problems > 0 then
			return false, table.concat(problems, "; ")
		end
		return true, "the heart empties, shows its shield and warns when health is low"
	end,
}
