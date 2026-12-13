--[[
	UiSounds

	Interface sounds for menus and HUD. Call from any LocalScript:

	  local UiSounds = require(ReplicatedStorage.Shared.Audio.UiSounds)
	  UiSounds.play("Confirm")

	Names: Hover, Select, Confirm, Back, Tab, Slider, LegendSelect,
	WeaponSelect, Notify, MatchStart, Countdown, Error.

	Or tag a GuiButton with "DriftlineUiSound" (CollectionService) and it gets
	Hover and Select automatically. Optional string attributes on the button:
	UiSoundHover and UiSoundClick override the two names ("" = none).
]]

local AudioEvents = require(script.Parent.AudioEvents)

local UiSounds = {}

UiSounds.Tag = "DriftlineUiSound"

function UiSounds.play(name: string)
	AudioEvents.emit("Ui", { name = name })
end

return UiSounds
