--[[
	Server entry point.
	- Applies world settings from MovementConfig.
	- Builds the greybox movement test course.
	- Starts gunplay (hit validation, damage) and builds the firing range.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local MovementConfig = require(ReplicatedStorage.Shared.MovementConfig)
local Greybox = require(script.Parent.Greybox)
local GunplayServer = require(script.Parent.Gunplay.GunplayServer)
local FiringRange = require(script.Parent.Gunplay.FiringRange)

workspace.Gravity = MovementConfig.Gravity

Greybox.build()

GunplayServer.start()
FiringRange.build(GunplayServer.registerCharacter)
