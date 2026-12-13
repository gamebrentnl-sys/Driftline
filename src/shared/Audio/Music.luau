--[[
	Music

	Original music cues (see docs/AUDIO.md). From any LocalScript:

	  local Music = require(ReplicatedStorage.Shared.Audio.Music)
	  Music.play("MainMenu")   -- MainMenu, Lobby, MatchIntro, Victory, Defeat, Training
	  Music.stop()

	Loops (MainMenu, Lobby, Training) crossfade; stingers (MatchIntro, Victory,
	Defeat) play once. No music plays during a match unless something asks for
	it, so competitive audio stays clear.
]]

local AudioEvents = require(script.Parent.AudioEvents)

local Music = {}

function Music.play(name: string)
	AudioEvents.emit("Music", { name = name })
end

function Music.stop()
	AudioEvents.emit("Music", { name = nil })
end

return Music
