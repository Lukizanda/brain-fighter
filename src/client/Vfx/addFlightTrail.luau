--!strict

----------------------------------------------------------------------
-- addFlightTrail
----------------------------------------------------------------------
-- A ribbon behind something a Pootunia's drawing code throws: its bombs, and
-- the seed it grows from. Call it once the model is in place, or the trail
-- starts at the world's middle.
----------------------------------------------------------------------

local function addFlightTrail(model: Model, color: Color3, widthStuds: number, lifeSec: number)
	local body = model:FindFirstChildWhichIsA("BasePart")
	if not body then
		return
	end
	local ends: { Attachment } = {}
	for _, side in { 0.5, -0.5 } do
		local attachment = Instance.new("Attachment")
		attachment.Position = Vector3.xAxis * (side * widthStuds)
		attachment.Parent = body
		table.insert(ends, attachment)
	end
	local trail = Instance.new("Trail")
	trail.Attachment0 = ends[1]
	trail.Attachment1 = ends[2]
	trail.Color = ColorSequence.new(color)
	trail.Transparency = NumberSequence.new(0.35, 1)
	trail.Lifetime = lifeSec
	trail.LightInfluence = 0
	trail.FaceCamera = true
	trail.Parent = body
end

return addFlightTrail
