--[[
	Frontend entry point: the main menu in the hangar, the match intro and the
	end-of-match screen, driven by the match state.

	  Join            loading screen (ReplicatedFirst) → main menu with a short
	                  flythrough into the hangar
	  Play / M        main menu ↔ lobby (M only works in the lobby, outside a match)
	  Match starts    menu closes, the camera goes back to the game, the drop
	                  intro card plays over the ship view
	  Match ends      lineup and results; back in the lobby the main menu opens again

	Presentation never holds the player: the match loop moves everyone into the
	ship whether a menu is open or not, and every screen here closes itself when
	the state moves on.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")

local HangarLayout = require(ReplicatedStorage.Shared.Frontend.HangarLayout)
local MatchShared = require(ReplicatedStorage.Shared.Match.MatchShared)
local Stage = require(script.Parent.Frontend.Stage)
local DeployFade = require(script.Parent.Frontend.DeployFade)
local MainMenu = require(script.Parent.Frontend.MainMenu)
local MatchIntro = require(script.Parent.Frontend.MatchIntro)
local MatchEnd = require(script.Parent.Frontend.MatchEnd)
local UiKit = require(script.Parent.Frontend.UiKit)

local player = Players.LocalPlayer
local States = MatchShared.States
local A = MatchShared.PlayerAttributes

local match = MatchShared.waitForFolder()

local function state(): string?
	return match:GetAttribute("State")
end

local function inMatch(): boolean
	return (player:GetAttribute(A.SquadId) or 0) ~= 0 and player:GetAttribute(A.MatchAlive) == true
end

local menu
menu = MainMenu.new(function()
	-- PLAY: leave the menu for the lobby.
	UiKit.music("Lobby")
	menu:close()
end)

local function canShowMenu(): boolean
	local s = state()
	if s == States.Dropping or s == States.Playing then
		return not inMatch()
	end
	return s == States.Waiting
end

local function openMenu(flythrough: boolean)
	if menu:isOpen() or not canShowMenu() or not Stage.isReady() then
		return
	end
	menu:open(flythrough)
end

-- ─── Start-up ───────────────────────────────────────────────────────────────

local function waitFor(check: () -> boolean, timeout: number)
	local deadline = os.clock() + timeout
	while not check() and os.clock() < deadline do
		task.wait(0.1)
	end
end

task.spawn(function()
	-- The hangar is built by the server; the character must exist so the
	-- menu can park it and dress the preview in the player's avatar.
	waitFor(function()
		return Workspace:FindFirstChild(HangarLayout.FolderName) ~= nil and player.Character ~= nil
	end, 20)
	-- Let the loading screen finish first (it sets DL_LoadingDone; it gives up by itself if stuck).
	waitFor(function()
		return player:GetAttribute("DL_LoadingDone") == true
	end, 30)
	openMenu(true)
	player:SetAttribute("DL_FrontendReady", true)
end)

-- ─── Match flow ─────────────────────────────────────────────────────────────

local lastState = state()

match:GetAttributeChangedSignal("State"):Connect(function()
	local s = state()
	if s == lastState then
		return
	end
	local previous = lastState
	lastState = s

	if s == States.LegendSelect then
		-- The match started: leave the menu for the legend select overlay.
		task.defer(function()
			if (player:GetAttribute(A.SquadId) or 0) ~= 0 then
				DeployFade.play(
					"DEPLOYING  ·  " .. string.upper(tostring(match:GetAttribute("MapName") or "")),
					1.4
				)
				MatchEnd.close()
				menu:close()
			end
		end)
	elseif s == States.Dropping then
		-- Squad attributes are set just before the state flips; give them a frame.
		task.defer(function()
			if (player:GetAttribute(A.SquadId) or 0) ~= 0 then
				MatchEnd.close()
				menu:close()
				Stage.release()
				MatchIntro.play()
			end
		end)
	elseif s == States.Ending then
		MatchIntro.dismiss()
		if not menu:isOpen() then
			MatchEnd.open()
		end
	elseif s == States.Waiting then
		MatchIntro.dismiss()
		MatchEnd.close()
		if previous == States.Ending then
			-- Everyone respawns in the lobby; open the menu once the new character is in.
			local respawned = false
			local connection = player.CharacterAdded:Connect(function()
				respawned = true
			end)
			waitFor(function()
				return respawned
			end, 6)
			connection:Disconnect()
			task.wait(0.3)
			openMenu(false)
		end
	end
end)

-- If a character dies while it is parked under the menu, the stage re-parks the new one.
-- If the player leaves mid-presentation nothing needs cleaning: all of it is local.

-- ─── M: back to the main menu from the lobby ────────────────────────────────

UserInputService.InputBegan:Connect(function(input, processed)
	if processed then
		return
	end
	if input.KeyCode == Enum.KeyCode.M then
		if menu:isOpen() then
			UiKit.music("Lobby")
			menu:close()
		elseif state() == States.Waiting then
			openMenu(false)
		end
	end
end)
