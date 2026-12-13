--[[
	Loot entry point: the inventory service, its remotes, and the Studio loot room.
	See Server/Loot/LootService.luau and docs/LOOT.md.
]]

local LootService = require(script.Parent.Loot.LootService)
local TestRoom = require(script.Parent.Loot.TestRoom)

LootService.start()
TestRoom.start()
