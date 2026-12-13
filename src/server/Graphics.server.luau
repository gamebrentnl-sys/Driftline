--[[
	Graphics (server)
	- Applies the default lighting preset so every player starts with the same look.
	- Tells clients which preset is active through an attribute on Lighting.
	- Builds the lookdev area behind the spawn.

	To change the game's default look, change LightingPresets.Default
	(src/shared/Graphics/LightingPresets.luau).
]]

local Lighting = game:GetService("Lighting")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local LightingApplier = require(ReplicatedStorage.Shared.Graphics.LightingApplier)
local LightingPresets = require(ReplicatedStorage.Shared.Graphics.LightingPresets)
local Lookdev = require(script.Parent.Lookdev)

LightingApplier.apply(LightingPresets.Default, "High")
Lighting:SetAttribute(LightingApplier.PresetAttribute, LightingPresets.Default)

Lookdev.build()
