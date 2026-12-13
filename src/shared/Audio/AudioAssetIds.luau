--[[
	AudioAssetIds

	Manual fallback for audio asset ids. Normally you don't need this file:
	the game reads ids from the Sound objects you put in
	ReplicatedStorage.DriftlineAudio (see docs/AUDIO.md, "Import the sounds").

	Filled with the 25 sounds uploaded through Open Cloud on 2026-12-13 (moderation "Reviewing" at
	upload time; procedural fallbacks stay for any asset that does not load).
	Add more here if you upload sounds some other way. Key = file name
	without ".ogg" (as in assets/audio/manifest.json), value = the id:

	  wpn_kestrel_fire_01 = "rbxassetid://1234567890",

	Entries here win over the DriftlineAudio folder.
]]

return {
	sheet_abilities = "rbxassetid://91577074204327",
	sheet_combat = "rbxassetid://136459735424627",
	sheet_environment = "rbxassetid://126998082441026",
	sheet_footsteps = "rbxassetid://79290325416401",
	sheet_interface = "rbxassetid://126920841653733",
	sheet_interface_stereo = "rbxassetid://118533944372977",
	sheet_music_stereo = "rbxassetid://124360039352788",
	sheet_weapons = "rbxassetid://92797850987466",
	ab_anchor_loop = "rbxassetid://111239203532665",
	ab_crosswind_loop = "rbxassetid://137083859855468",
	amb_climate_loop = "rbxassetid://125297288988892",
	amb_generator_loop = "rbxassetid://110183238844262",
	amb_glasshouse_bed = "rbxassetid://127127806441500",
	amb_interior_bed = "rbxassetid://82423780131656",
	amb_observatory_bed = "rbxassetid://115480693267426",
	amb_outdoor_bed = "rbxassetid://79435432155797",
	amb_pump_loop = "rbxassetid://74862149640289",
	amb_tidewall_bed = "rbxassetid://132480516573176",
	amb_turbine_loop = "rbxassetid://126518533780655",
	amb_vent_loop = "rbxassetid://78843729904247",
	amb_waterflow_loop = "rbxassetid://103348761320155",
	cb_low_health_loop = "rbxassetid://72717511727922",
	mus_lobby = "rbxassetid://86265919879389",
	mus_main_menu = "rbxassetid://122939046078341",
	mv_slide_loop = "rbxassetid://118123206941854",
} :: { [string]: string }
