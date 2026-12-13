--[[
	Tailwind (Kestrel, tactical) - server side.

	The dash itself runs on the client, which owns its character's physics
	today; the server only checks and spends the charge, and tells other players
	to draw the dash streak. When movement moves to Server Authority, the
	impulse will be simulated there too (see MovementLink).
]]

local Reveal = require(script.Parent.Parent.Reveal)

return {
	cast = function(ctx)
		Reveal.effect("TailwindStreak", {
			position = ctx.root.Position,
			direction = ctx.moveDirection,
		}, ctx.player)
	end,
}
