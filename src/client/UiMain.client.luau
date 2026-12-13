--[[
	Interface entry point: Roblox core UI switches and world text (signs and
	developer labels). The HUD modules themselves start from their own mains.
]]

local CoreUi = require(script.Parent.Ui.CoreUi)
local WorldText = require(script.Parent.Ui.WorldText)

local Players = game:GetService("Players")

local UiTheme = require(game:GetService("ReplicatedStorage").Shared.Ui.UiTheme)

CoreUi.start()
WorldText.start()

-- Colour-blind mode (DL_ColorblindMode, spec 9): swaps the shared colour sets in place.
local player = Players.LocalPlayer
local function applyMode()
	local mode = player:GetAttribute("DL_ColorblindMode")
	UiTheme.applyColorblind(if type(mode) == "string" then mode else "Off")
end
applyMode()
player:GetAttributeChangedSignal("DL_ColorblindMode"):Connect(applyMode)
