--[[
	Menu entry point: keys for the shared menu (Menu/Menu.luau), and the
	Driftline look for interaction prompts (Hud/Prompts).
	  P / gamepad Select   SETTINGS
	  Gamepad B            close
	(L and D-pad up for LEGENDS stay bound by the ability system.)
]]

local Players = game:GetService("Players")
local UserInputService = game:GetService("UserInputService")

local Menu = require(script.Parent.Menu.Menu)
local Prompts = require(script.Parent.Hud.Prompts)

Prompts.start(Players.LocalPlayer)

local menu = Menu.get()

UserInputService.InputBegan:Connect(function(input, processed)
	if input.KeyCode == Enum.KeyCode.ButtonB and menu:isOpen() then
		menu:close()
		return
	end
	if processed then
		return
	end
	if input.KeyCode == Enum.KeyCode.P or input.KeyCode == Enum.KeyCode.ButtonSelect then
		menu:toggle("Settings")
	end
end)
