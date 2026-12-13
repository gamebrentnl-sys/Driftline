--[[
	LegendSelect

	Kept for AbilityController, which opens it with L / D-pad up and blocks
	casting while it is open. The screen itself is now the LEGENDS tab of the
	shared menu (Menu/Menu.luau): legend list, ability overview with icons,
	the Play button (same server request as before) and, in Studio, the test
	tools (ultimate accelerant, reset cooldowns).
]]

local Menu = require(script.Parent.Parent.Menu.Menu)

local LegendSelect = {}
LegendSelect.__index = LegendSelect

function LegendSelect.new(_player: Player)
	return setmetatable({}, LegendSelect)
end

function LegendSelect:isOpen(): boolean
	return Menu.get():isOpen()
end

function LegendSelect:setOpen(open: boolean)
	if open then
		Menu.get():open("Legends")
	else
		Menu.get():close()
	end
end

function LegendSelect:toggle()
	Menu.get():toggle("Legends")
end

return LegendSelect
