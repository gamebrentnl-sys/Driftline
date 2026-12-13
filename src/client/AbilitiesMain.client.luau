--[[
	Client entry point for legends and abilities (separate from Main, which
	runs movement).
]]

local Players = game:GetService("Players")

local AbilityController = require(script.Parent.Abilities.AbilityController)

AbilityController.new(Players.LocalPlayer):start()
