--[[
	Ping client entry point (docs/PING.md). Builds the modules in
	src/client/Ping and wires events to presentation.
]]

local Players = game:GetService("Players")

local player = Players.LocalPlayer

local HudStyle = require(script.Parent.Hud.HudStyle)
local UiTheme = require(game:GetService("ReplicatedStorage").Shared.Ui.UiTheme)
local PingClient = require(script.Parent.Ping.PingClient)
local PingFeed = require(script.Parent.Ping.PingFeed)
local PingInput = require(script.Parent.Ping.PingInput)
local PingMarkers = require(script.Parent.Ping.PingMarkers)
local PingTarget = require(script.Parent.Ping.PingTarget)
local PingVoice = require(script.Parent.Ping.PingVoice)
local PingWheel = require(script.Parent.Ping.PingWheel)

PingClient.start()
PingTarget.start()

local markersGui = HudStyle.screenGui(player, "DriftlinePings", UiTheme.Layer.Prompts, false)
local markers = PingMarkers.new(markersGui, PingClient)
local feed = PingFeed.new(player)
local voice = PingVoice.new(feed, PingClient)
local wheel = PingWheel.new(player)
PingInput.new(PingClient, wheel, markers, voice)

PingClient.events.added:Connect(function(record, isLocalPrediction)
	voice:onAdded(record, isLocalPrediction)
end)
PingClient.events.replied:Connect(function(record, userId, kind)
	voice:onReplied(record, userId, kind)
end)
PingClient.events.denied:Connect(function()
	voice:onDenied()
end)
