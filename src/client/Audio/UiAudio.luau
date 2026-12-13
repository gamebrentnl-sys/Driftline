--[[
	UiAudio (client)

	Plays interface sounds asked for through Shared.Audio.UiSounds, and gives
	every GuiButton tagged "DriftlineUiSound" hover and click sounds (override
	with string attributes UiSoundHover / UiSoundClick, "" = none).
]]

local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local AudioEvents = require(ReplicatedStorage.Shared.Audio.AudioEvents)
local SoundLibrary = require(ReplicatedStorage.Shared.Audio.SoundLibrary)
local UiSounds = require(ReplicatedStorage.Shared.Audio.UiSounds)
local AudioEngine = require(script.Parent.AudioEngine)

local UiAudio = {}

local function play(name: any)
	if type(name) ~= "string" or name == "" then
		return
	end
	local cue = "Ui." .. name
	if SoundLibrary.get(cue) then
		AudioEngine.play(cue)
	end
end

local function bindButton(button: Instance)
	if not button:IsA("GuiButton") then
		return
	end
	button.MouseEnter:Connect(function()
		local name = button:GetAttribute("UiSoundHover")
		play(if name == nil then "Hover" else name)
	end)
	button.Activated:Connect(function()
		local name = button:GetAttribute("UiSoundClick")
		play(if name == nil then "Select" else name)
	end)
end

function UiAudio.start()
	AudioEvents.on("Ui", function(payload)
		play(payload.name)
	end)
	for _, button in CollectionService:GetTagged(UiSounds.Tag) do
		bindButton(button)
	end
	CollectionService:GetInstanceAddedSignal(UiSounds.Tag):Connect(bindButton)
end

return UiAudio
