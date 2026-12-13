--[[
	Tideline (Lumen, ultimate) - client side: wind-up ring right away. The wave
	itself comes from the server so everyone sees the same thing.
]]

return {
	cast = function(ctx)
		return ctx.effects:windup(ctx.root, ctx.legend.color, ctx.def.castTime or 0)
	end,
}
