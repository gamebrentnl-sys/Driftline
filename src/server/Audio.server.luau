--[[
	Server side of audio: only engine settings. All sounds are client side.

	Roblox acoustic simulation (occlusion / diffraction / reverb from the
	world's geometry) is a SoundService property. It is opt-in through
	AudioConfig.UseAcousticSimulation; pcall keeps older engines happy.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local SoundService = game:GetService("SoundService")

local AudioConfig = require(ReplicatedStorage.Shared.Audio.AudioConfig)

if AudioConfig.UseAcousticSimulation then
	local ok, err = pcall(function()
		(SoundService :: any).AcousticSimulationEnabled = true
	end)
	if ok then
		print("[Audio] acoustic simulation enabled")
	else
		warn("[Audio] could not enable acoustic simulation: " .. tostring(err))
	end
end
