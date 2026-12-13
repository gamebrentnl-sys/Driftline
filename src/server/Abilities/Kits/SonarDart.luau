--[[
	Sonar Dart (Lumen, tactical) - server side.

	Simulates the throw with the same Ballistics maths as the client's
	predicted dart, plants the dart where it lands, then pings a few times.
	Each ping reveals enemies in range to Lumen's squad, and every player sees
	the ping ring (the tell). Shooting the dart stops the pings.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Ballistics = require(ReplicatedStorage.Shared.Abilities.Ballistics)
local KitModels = require(ReplicatedStorage.Shared.Abilities.KitModels)
local Targets = require(ReplicatedStorage.Shared.Abilities.Targets)

local Deployables = require(script.Parent.Parent.Deployables)
local Reveal = require(script.Parent.Parent.Reveal)

return {
	cast = function(ctx)
		local p = ctx.params
		local throw = Ballistics.throw(
			ctx.aimOrigin,
			ctx.aimDirection * p.throwSpeed,
			workspace.Gravity * p.gravityScale,
			ctx.worldParams,
			p.maxFlightTime
		)
		task.wait(throw.flightTime)
		if not throw.instance then
			return -- flew off into nothing: fizzles, like a missed throw
		end
		local model = KitModels.stake("SonarDart", throw.position, throw.normal, 1.6, ctx.legend.color)
		Deployables.spawn({
			owner = ctx.player,
			squad = ctx.squad,
			kind = "SonarDart",
			model = model,
			health = p.health,
			lifetime = p.firstPulseDelay + p.pulseInterval * (p.pulses - 1) + 1,
			maxActive = p.maxActive,
		})
		task.wait(p.firstPulseDelay)
		for i = 1, p.pulses do
			if not Deployables.isAlive(model) then
				return
			end
			Reveal.effect("SonarPing", { position = throw.position, radius = p.radius })
			local found = Targets.enemiesInRadius(ctx.squad, throw.position, p.radius)
			Reveal.toSquad(ctx.squad, found, p.revealDuration)
			if i < p.pulses then
				task.wait(p.pulseInterval)
			end
		end
	end,
}
