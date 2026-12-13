--[[
	Tailwind (Kestrel, tactical) - client side.

	Predicted instantly: the dash goes out through MovementLink the moment you
	press the key. The server only confirms the charge, so there is nothing to
	roll back except the charge display (handled by the controller).
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local MovementLink = require(ReplicatedStorage.Shared.MovementLink)

return {
	cast = function(ctx)
		local p = ctx.params
		local direction: Vector3 = ctx.moveDirection
		local velocity = ctx.root.AssemblyLinearVelocity
		local horizontal = Vector3.new(velocity.X, 0, velocity.Z)
		local speed = p.dashSpeed
		if p.keepFasterSpeed then
			speed = math.max(speed, horizontal:Dot(direction))
		end
		local newVelocity = direction * speed + Vector3.new(0, math.max(velocity.Y, p.lift), 0)
		MovementLink.applyImpulse({ velocity = newVelocity, mode = "Set", source = "Tailwind" })
		ctx.effects:streak(ctx.root.Position, direction, ctx.legend.color)
		return nil
	end,
}
