--[[
	Tideline (Lumen, ultimate) - server side.

	A sonar wave spreads from where Lumen stood over `travelTime` seconds. Each
	enemy is revealed at the moment the wave reaches them, so the wave reads as
	a real sweep instead of an instant wallhack. Everyone sees the wave.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Targets = require(ReplicatedStorage.Shared.Abilities.Targets)

local Reveal = require(script.Parent.Parent.Reveal)

return {
	cast = function(ctx)
		local p = ctx.params
		local origin = ctx.root.Position
		Reveal.effect("TidelineWave", { position = origin, radius = p.radius, travelTime = p.travelTime })
		local found = Targets.enemiesInRadius(ctx.squad, origin, p.radius)
		for _, model in found do
			local root = model:FindFirstChild("HumanoidRootPart") :: BasePart?
			if root then
				local delay = (root.Position - origin).Magnitude / p.radius * p.travelTime
				task.delay(delay, function()
					if model.Parent then
						Reveal.toSquad(ctx.squad, { model }, p.revealDuration)
					end
				end)
			end
		end
	end,
}
