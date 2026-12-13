--[[
	Crosswind Gate (Kestrel, ultimate) - client side: a see-through gate where
	the real one will appear, shown during the wind-up.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local KitModels = require(ReplicatedStorage.Shared.Abilities.KitModels)
local Placement = require(ReplicatedStorage.Shared.Abilities.Placement)

return {
	precheck = function(ctx)
		local spot =
			Placement.groundInFront(ctx.feet, ctx.aimDirection, ctx.params.placeDistance, ctx.worldParams)
		if not spot then
			return false, "No room for a gate here"
		end
		ctx.data.spot = spot
		return true
	end,

	cast = function(ctx)
		local p = ctx.params
		local ghost = KitModels.gate(ctx.data.spot, p.width, p.height, ctx.legend.color)
		KitModels.ghostify(ghost)
		local removeWindup = ctx.effects:windup(ctx.root, ctx.legend.color, ctx.def.castTime or 0)
		local removeGhost = ctx.effects:addGhost("CrosswindGate", ghost, (ctx.def.castTime or 0) + 1.5)
		return function()
			removeWindup()
			removeGhost()
		end
	end,
}
