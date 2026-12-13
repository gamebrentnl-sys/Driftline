--[[
	AudioAssetIds

	Manual fallback for audio asset ids. Normally you don't need this file:
	the game reads ids from the Sound objects you put in
	ReplicatedStorage.DriftlineAudio (see docs/AUDIO.md, "Import the sounds").

	Only fill this in if you uploaded sounds some other way. Key = file name
	without ".ogg" (as in assets/audio/manifest.json), value = the id:

	  wpn_kestrel_fire_01 = "rbxassetid://1234567890",

	Entries here win over the DriftlineAudio folder.
]]

return {} :: { [string]: string }
