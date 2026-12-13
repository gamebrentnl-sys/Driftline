--[[
	Client entry point for audio. Everything audio is client side: the server
	never creates or replicates sounds (gameplay events already replicate).

	Systems: AudioEngine (mixer, voices, occlusion), WeaponAudio, Footsteps,
	CombatAudio, AbilityAudio, Soundscape, MusicDirector, UiAudio.
	See docs/AUDIO.md.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local AudioConfig = require(ReplicatedStorage.Shared.Audio.AudioConfig)
local AudioSettings = require(ReplicatedStorage.Shared.Audio.AudioSettings)

if not AudioConfig.Enabled then
	return
end

local Audio = script.Parent.Audio
local AudioEngine = require(Audio.AudioEngine)

-- The settings menu stores sliders as Player attributes DL_Volume_<id>; pick up
-- values set before we loaded and follow later changes.
local player = Players.LocalPlayer
for _, category in AudioSettings.Categories do
	local attribute = "DL_Volume_" .. category.id
	local value = player:GetAttribute(attribute)
	if type(value) == "number" then
		AudioSettings.set(category.id, value)
	end
	player:GetAttributeChangedSignal(attribute):Connect(function()
		local newValue = player:GetAttribute(attribute)
		if type(newValue) == "number" then
			AudioSettings.set(category.id, newValue)
		end
	end)
end

AudioEngine.start()

for _, name in
	{ "UiAudio", "MusicDirector", "Soundscape", "WeaponAudio", "CombatAudio", "AbilityAudio", "Footsteps" }
do
	local ok, err = pcall(function()
		require(Audio[name]).start()
	end)
	if not ok then
		warn("[Audio] " .. name .. " failed to start: " .. tostring(err))
	end
end
