--[[
	Client entry point. Starts the first-person movement controller and gunplay.
	Gunplay reads the movement controller's public state (state, sprinting,
	crouching) and talks back through Shared.MovementModifiers.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local MovementConfig = require(ReplicatedStorage.Shared.MovementConfig)
local MovementController = require(script.Parent.Movement.MovementController)
local GunplayController = require(script.Parent.Gunplay.GunplayController)
local CharacterPresentation = require(script.Parent.Characters.CharacterPresentation)

local player = Players.LocalPlayer
player.CameraMode = Enum.CameraMode.LockFirstPerson

local controller = MovementController.new(player, MovementConfig)
controller:start()

local gunplay = GunplayController.new(player, controller)
gunplay:start()

-- Third-person procedural animation layers and hero armor visibility.
CharacterPresentation.start(controller)
