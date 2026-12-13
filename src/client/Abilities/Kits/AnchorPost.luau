--[[
	Anchor Post (Halden, tactical) - client side: flies a predicted post along the
	same Ballistics path the server uses.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Ballistics = require(ReplicatedStorage.Shared.Abilities.Ballistics)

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
		return ctx.effects:throwGhost("AnchorPost", throw, ctx.legend.color)
	end,
}
