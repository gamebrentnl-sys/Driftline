--[[
	Reveal

	Shows enemies to a squad for a while (scans). The server decides who is
	revealed and tells only that squad's clients, which draw an outline that
	shows through walls.

	Also sends one-shot visual effects (`Reveal.effect`) to every client, used
	for the tells enemies need to see: sonar pings, the Tideline wave.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local AbilityRemotes = require(ReplicatedStorage.Shared.Abilities.AbilityRemotes)
local Targets = require(ReplicatedStorage.Shared.Abilities.Targets)

local Reveal = {}

function Reveal.squadMembers(squad: string): { Player }
	local list = {}
	for _, player in Players:GetPlayers() do
		if Targets.squadOfPlayer(player) == squad then
			table.insert(list, player)
		end
	end
	return list
end

function Reveal.toSquad(squad: string, models: { Model }, duration: number)
	if #models == 0 then
		return
	end
	local remotes = AbilityRemotes.get()
	for _, player in Reveal.squadMembers(squad) do
		remotes.Reveal:FireClient(player, models, duration)
	end
end

function Reveal.effect(kind: string, data: { [string]: any }, except: Player?)
	local remotes = AbilityRemotes.get()
	for _, player in Players:GetPlayers() do
		if player ~= except then
			remotes.Effect:FireClient(player, kind, data)
		end
	end
end

return Reveal
