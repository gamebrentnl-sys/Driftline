--[[
	Server entry point for legends and abilities. Kept separate from Main so
	the movement, gunplay and ability systems can be worked on side by side.
]]

local AbilityService = require(script.Parent.Abilities.AbilityService)
local TestRange = require(script.Parent.Abilities.TestRange)

AbilityService.start()
TestRange.start()
