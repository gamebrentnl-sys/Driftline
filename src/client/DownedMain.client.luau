--[[
	Knockdown client entry point: movement lock and camera while downed, the downed
	HUD and the spectator view for a dead player whose squad can bring them back.
]]

local Players = game:GetService("Players")

local DownedClient = require(script.Parent.Downed.DownedClient)
local DownedHud = require(script.Parent.Downed.DownedHud)
local Spectate = require(script.Parent.Downed.Spectate)

local player = Players.LocalPlayer

DownedClient.new(player):start()
local hud = DownedHud.new(player)
hud:start()
Spectate.new(player, hud):start()
