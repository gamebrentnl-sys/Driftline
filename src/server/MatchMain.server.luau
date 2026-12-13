--[[
	Match server entry point: builds the test arena and starts the battle royale
	loop. See Match/MatchService.luau for how a match runs and
	ReplicatedStorage.Shared.Match.MatchConfig for every timing.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local MatchConfig = require(ReplicatedStorage.Shared.Match.MatchConfig)
local Arena = require(script.Parent.Match.Arena)
local MatchService = require(script.Parent.Match.MatchService)

-- The map builds in its own thread: writing the terrain takes a few seconds, the lobby (movement
-- course) is usable meanwhile and the countdown waits for Workspace.DriftlineMapReady.
if MatchConfig.Map.BuildGreybox then
	task.spawn(Arena.build)
end

local service = MatchService.new()
service:start()
