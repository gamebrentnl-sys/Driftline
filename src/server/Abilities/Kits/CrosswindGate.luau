--[[
	Crosswind Gate (Kestrel, ultimate) - server side.

	Plants the gate on the ground in front of you. Passing through it is
	detected on each client for its own character (clients own their physics),
	which then launches through MovementLink. Enemies can use the gate too, and
	can shoot it down.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local KitModels = require(ReplicatedStorage.Shared.Abilities.KitModels)
local Placement = require(ReplicatedStorage.Shared.Abilities.Placement)

local Deployables = require(script.Parent.Parent.Deployables)

return {
	validate = function(ctx)
		local p = ctx.params
		local spot = Placement.groundInFront(ctx.feet, ctx.aimDirection, p.placeDistance, ctx.worldParams)
		if not spot then
			return false, "No room for a gate here"
		end
		ctx.data.spot = spot
		return true
	end,

	cast = function(ctx)
		local p = ctx.params
		local model = KitModels.gate(ctx.data.spot, p.width, p.height, ctx.legend.color)
		for _, descendant in model:GetDescendants() do
			if descendant:IsA("BasePart") and descendant.Name == "Field" then
				descendant:SetAttribute("BoostSpeed", p.boostSpeed)
				descendant:SetAttribute("BoostLift", p.boostLift)
				descendant:SetAttribute("ReuseDelay", p.reuseDelay)
			end
		end
		Deployables.spawn({
			owner = ctx.player,
			squad = ctx.squad,
			kind = "CrosswindGate",
			model = model,
			health = p.health,
			lifetime = p.lifetime,
			maxActive = p.maxActive,
		})
	end,
}
