--[[
	Server entry point for hero characters: third-person hero armor
	(HeroArmor) and the cosmetic pose relay for third-person animation layers
	(PoseRelay). Neither changes gameplay, hitboxes or collisions.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local HeroArmor = require(ReplicatedStorage.Shared.Characters.HeroArmor)
local PoseRelay = require(script.Parent.Characters.PoseRelay)

PoseRelay.start()
HeroArmor.start()
