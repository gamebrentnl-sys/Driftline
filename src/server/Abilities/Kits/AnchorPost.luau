--[[
	Anchor Post (Halden, tactical) - server side.

	Thrown like the Sonar Dart. Where it lands it projects a field: enemies
	inside are slowed (a SlowMultiplier/SlowUntil attribute pair on their
	character that MovementLink and the test dummies read). The post glows and
	the field is visible to everyone; shoot the post to end it early.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local AbilityConfig = require(ReplicatedStorage.Shared.Abilities.AbilityConfig)
local Ballistics = require(ReplicatedStorage.Shared.Abilities.Ballistics)
local KitModels = require(ReplicatedStorage.Shared.Abilities.KitModels)
local Targets = require(ReplicatedStorage.Shared.Abilities.Targets)

local Deployables = require(script.Parent.Parent.Deployables)

local Attr = AbilityConfig.Attr
local TICK = 0.1
local SLOW_HOLD = 0.3 -- the slow lingers this long after you leave the field

-- Fortified legends ignore slows.
local function isFortified(model: Model): boolean
	return model:GetAttribute("Fortified") == true
end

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
			return
		end
		-- Posts stand upright on whatever they land on.
		local model = KitModels.stake("AnchorPost", throw.position, Vector3.yAxis, 3.5, ctx.legend.color)
		local disc = KitModels.areaDisc(throw.position, p.radius, ctx.legend.color)
		disc.Parent = model
		Deployables.spawn({
			owner = ctx.player,
			squad = ctx.squad,
			kind = "AnchorPost",
			model = model,
			health = p.health,
			lifetime = p.lifetime,
			maxActive = p.maxActive,
		})

		local elapsed = 0
		local connection
		connection = RunService.Heartbeat:Connect(function(dt)
			if not Deployables.isAlive(model) then
				connection:Disconnect()
				return
			end
			elapsed += dt
			if elapsed < TICK then
				return
			end
			elapsed = 0
			local now = workspace:GetServerTimeNow()
			for _, target in Targets.enemiesInRadius(ctx.squad, throw.position, p.radius) do
				if not isFortified(target) then
					target:SetAttribute(Attr.SlowMultiplier, p.slowMultiplier)
					target:SetAttribute(Attr.SlowUntil, now + SLOW_HOLD)
				end
			end
		end)
	end,
}
