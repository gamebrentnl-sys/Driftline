--[[
	Breakwall (Halden, ultimate) - server side.

	After the wind-up, a solid wall rises out of the ground in front of Halden
	(the rise is the tell). It blocks bullets and movement until it expires or
	its health runs out.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")

local KitModels = require(ReplicatedStorage.Shared.Abilities.KitModels)
local Placement = require(ReplicatedStorage.Shared.Abilities.Placement)

local Deployables = require(script.Parent.Parent.Deployables)

return {
	validate = function(ctx)
		local p = ctx.params
		local spot = Placement.groundInFront(ctx.feet, ctx.aimDirection, p.placeDistance, ctx.worldParams)
		if not spot then
			return false, "No room for a wall here"
		end
		ctx.data.spot = spot
		return true
	end,

	cast = function(ctx)
		local p = ctx.params
		local spot: CFrame = ctx.data.spot
		local model = KitModels.wall(spot, p.width, p.height, p.thickness, ctx.legend.color)
		-- Start buried and rise up.
		local targets = {}
		for _, descendant in model:GetDescendants() do
			if descendant:IsA("BasePart") then
				targets[descendant] = descendant.CFrame
				descendant.CFrame -= Vector3.new(0, p.height, 0)
			end
		end
		Deployables.spawn({
			owner = ctx.player,
			squad = ctx.squad,
			kind = "Breakwall",
			model = model,
			health = p.health,
			lifetime = p.lifetime,
			maxActive = p.maxActive,
		})
		local info = TweenInfo.new(p.riseTime, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
		for basePart, cframe in targets do
			TweenService:Create(basePart, info, { CFrame = cframe }):Play()
		end
	end,
}
