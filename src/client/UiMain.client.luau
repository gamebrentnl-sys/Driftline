--[[
	Interface entry point: Roblox core UI switches and world text (signs and
	developer labels). The HUD modules themselves start from their own mains.
]]

local CoreUi = require(script.Parent.Ui.CoreUi)
local WorldText = require(script.Parent.Ui.WorldText)

CoreUi.start()
WorldText.start()
