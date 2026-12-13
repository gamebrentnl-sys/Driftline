--[[
	MusicDirector (client)

	Plays the original music cues on request (Shared.Audio.Music) and on a few
	match moments. One music voice at a time; loops crossfade, stingers play
	once and then return to silence (or to the loop that was playing in menus).

	Automatic (from the match loop's Player attributes, listen only):
	  SquadId goes from 0 to a squad -> MatchIntro stinger
	  Placement set: 1 -> Victory, otherwise -> Defeat

	No music during regular gameplay: competitive audio stays clear.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local AudioEvents = require(ReplicatedStorage.Shared.Audio.AudioEvents)
local SoundLibrary = require(ReplicatedStorage.Shared.Audio.SoundLibrary)
local AudioEngine = require(script.Parent.AudioEngine)

local MusicDirector = {}

local FADE = 1.5

local currentName: string? = nil
local currentHandle: AudioEngine.Handle? = nil

local function stop(fade: number?)
	if currentHandle then
		currentHandle:stop(fade or FADE)
	end
	currentHandle = nil
	currentName = nil
end

function MusicDirector.play(name: string?)
	if name == nil then
		stop()
		return
	end
	if name == currentName and currentHandle and currentHandle:isPlaying() then
		return
	end
	local cue = SoundLibrary.get("Music." .. name)
	if not cue then
		warn("[Audio] unknown music " .. tostring(name))
		return
	end
	stop()
	currentName = name
	currentHandle = AudioEngine.play("Music." .. name)
end

function MusicDirector.current(): string?
	return currentName
end

function MusicDirector.start()
	AudioEvents.on("Music", function(payload)
		MusicDirector.play(payload.name)
	end)

	local player = Players.LocalPlayer
	local lastSquad = player:GetAttribute("SquadId") or 0
	player:GetAttributeChangedSignal("SquadId"):Connect(function()
		local squad = player:GetAttribute("SquadId") or 0
		if lastSquad == 0 and type(squad) == "number" and squad > 0 then
			MusicDirector.play("MatchIntro")
		end
		lastSquad = squad
	end)
	player:GetAttributeChangedSignal("Placement"):Connect(function()
		local placement = player:GetAttribute("Placement")
		if type(placement) == "number" and placement > 0 then
			MusicDirector.play(if placement == 1 then "Victory" else "Defeat")
		end
	end)
end

return MusicDirector
