--[[
	Breakwall (Halden, ultimate) - client side: a see-through wall where the
	real one will rise, shown during the wind-up.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local KitModels = require(ReplicatedStorage.Shared.Abilities.KitModels)
local Placement = require(ReplicatedStorage.Shared.Abilities.Placement)

return {
	precheck = function(ctx)
		local spot =
			Placement.groundInFront(ctx.feet, ctx.aimDirection, ctx.params.placeDistance, ctx.worldParams)
		if not spot then
			return false, "No room for a wall here"
		end
		ctx.data.spot = spot
		return true
	end,

	cast = function(ctx)
		local p = ctx.params
		local ghost = KitModels.wall(ctx.data.spot, p.width, p.height, p.thickness, ctx.legend.color)
		KitModels.ghostify(ghost, 0.7)
		local removeWindup = ctx.effects:windup(ctx.root, ctx.legend.color, ctx.def.castTime or 0)
		local removeGhost = ctx.effects:addGhost("Breakwall", ghost, (ctx.def.castTime or 0) + 1.5)
		return function()
			removeWindup()
			removeGhost()
		end
	end,
}
