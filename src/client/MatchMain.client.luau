--[[
	Match client entry point: the drop ship view, the skydive, the ring and the
	match HUD. Movement itself is started by Main.client.luau.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local MatchShared = require(ReplicatedStorage.Shared.Match.MatchShared)
local KillEvent = require(ReplicatedStorage.Shared.Match.KillEvent)
local DropClient = require(script.Parent.Match.DropClient)
local SkydiveClient = require(script.Parent.Match.SkydiveClient)
local RingClient = require(script.Parent.Match.RingClient)
local MatchHud = require(script.Parent.Match.MatchHud)
local LegendSelectClient = require(script.Parent.Match.LegendSelectClient)
local LobbySquadPanel = require(script.Parent.Match.LobbySquadPanel)
local DropPanel = require(script.Parent.Match.DropPanel)
local DebugControls = require(script.Parent.Match.DebugControls)
local DiveTrails = require(script.Parent.Match.DiveTrails)
local SquadCards = require(script.Parent.Hud.SquadCards)
local Nameplates = require(script.Parent.Hud.Nameplates)

local folder = MatchShared.waitForFolder()
local remote = folder:WaitForChild(MatchShared.REMOTE_NAME) :: RemoteEvent

-- The skydive first: balloon redeploys (Traversal) need it even when another match
-- client part fails to start.
local skydive = SkydiveClient.new(remote)
skydive:start()

local drop = DropClient.new(folder, remote)
local ring = RingClient.new(folder)
local hud = MatchHud.new(folder, ring, drop, skydive)
local legendSelect = LegendSelectClient.new(folder, remote)

drop:start()
ring:start()
hud:start()
legendSelect:start()
local lobbyPanel = LobbySquadPanel.new(folder, remote)
lobbyPanel:start()
DropPanel.new(folder):start()
DiveTrails.new():start()
DebugControls.new(folder, remote):start()
SquadCards.new(folder):start()
Nameplates.new(folder):start()

remote.OnClientEvent:Connect(function(event, text, kind)
	if event == MatchShared.Events.Banner then
		hud:showBanner(text, kind)
	elseif event == MatchShared.Events.Feed then
		hud:addFeed(text)
	elseif event == MatchShared.Events.Kill then
		-- Structured kill line from the server; `text` carries the payload.
		local line = KillEvent.sanitize(text)
		if line then
			hud:addKill(line)
		end
	elseif event == MatchShared.Events.SquadInvite and type(text) == "number" then
		lobbyPanel:onInvite(text)
	end
end)
