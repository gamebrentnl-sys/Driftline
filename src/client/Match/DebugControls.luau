--[[
	DebugControls

	Studio-only keys for the short debug match, plus a small hint in the top-left column:
	  F6  start the match (while the lobby waits)
	  F7  abort the running match and go back to the lobby
	Keys live in MatchConfig.DebugControls. The server decides whether the keys work at all
	(Studio + debug mode only); this module just sends the request and shows the hint when the
	server says the controls exist (folder attribute DebugControls).
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")

local HudStyle = require(script.Parent.Parent.Hud.HudStyle)
local UiTheme = require(game:GetService("ReplicatedStorage").Shared.Ui.UiTheme)
local MatchConfig = require(ReplicatedStorage.Shared.Match.MatchConfig)
local MatchShared = require(ReplicatedStorage.Shared.Match.MatchShared)
local HudRects = require(script.Parent.Parent.Ui.HudRects)

local States = MatchShared.States

local Requests = MatchShared.Requests

local DebugControls = {}
DebugControls.__index = DebugControls

function DebugControls.new(folder: Folder, remote: RemoteEvent)
	local self = setmetatable({}, DebugControls)
	self._folder = folder
	self._remote = remote
	return self
end

function DebugControls:_refresh()
	local hint = MatchConfig.debugHint(
		self._folder:GetAttribute("DebugControls") == true,
		self._folder:GetAttribute("ManualStart") == true,
		self._folder:GetAttribute("State") or States.Waiting
	)
	local shown = hint ~= nil and not Players.LocalPlayer:GetAttribute("DL_InPractice")
	self._label.Text = hint or ""
	-- Its own line in the top-left column (HudLayout "DebugHint"), clear of the vitals.
	HudRects.setState({ debugHint = shown })
	local rect = HudRects.get("DebugHint")
	self._label.Visible = shown and rect ~= nil
	if rect then
		HudRects.place(self._label, rect)
	end
end

function DebugControls:start()
	local gui = HudStyle.screenGui(Players.LocalPlayer, "DriftlineDebugControls", UiTheme.Layer.Prompts, true)
	HudStyle.hideDuringPresentation(gui)
	self._label = HudStyle.text(gui, {
		TextSize = 15,
		TextTruncate = Enum.TextTruncate.AtEnd,
		TextXAlignment = Enum.TextXAlignment.Left,
		TextColor3 = HudStyle.Colors.Amber,
		Visible = false,
	})
	Players.LocalPlayer:GetAttributeChangedSignal("DL_InPractice"):Connect(function()
		self:_refresh()
	end)
	for _, name in { "DebugControls", "ManualStart", "State" } do
		self._folder:GetAttributeChangedSignal(name):Connect(function()
			self:_refresh()
		end)
	end
	HudRects.Changed:Connect(function()
		self:_refresh()
	end)
	self:_refresh()

	-- gameProcessed is ignored on purpose: during legend select and in the ship another GUI
	-- sinks the key, and F6/F7 are Studio-only keys the server validates anyway.
	UserInputService.InputBegan:Connect(function(input)
		if self._folder:GetAttribute("DebugControls") ~= true then
			return
		end
		local keys = MatchConfig.DebugControls
		if input.KeyCode == keys.StartKey then
			self._remote:FireServer(Requests.DebugStart)
		elseif input.KeyCode == keys.AbortKey then
			self._remote:FireServer(Requests.DebugAbort)
		end
	end)
end

return DebugControls
