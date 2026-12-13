--[[
	Client entry point. Starts the first-person movement controller.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local MovementConfig = require(ReplicatedStorage.Shared.MovementConfig)
local MovementController = require(script.Parent.Movement.MovementController)

local player = Players.LocalPlayer
player.CameraMode = Enum.CameraMode.LockFirstPerson

local controller = MovementController.new(player, MovementConfig)
controller:start()
