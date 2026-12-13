--[[
	Server entry point.
	- Applies world settings from MovementConfig.
	- Builds the greybox movement test course.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local MovementConfig = require(ReplicatedStorage.Shared.MovementConfig)
local Greybox = require(script.Parent.Greybox)

workspace.Gravity = MovementConfig.Gravity

Greybox.build()
