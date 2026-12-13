--[[
	Loot client entry point: pickup prompt and beams (LootScanner), consumable bar and
	use progress (InventoryHud), and the Tab inventory screen. State comes from
	Loot/LootClient (a mirror of the server inventory). Does nothing visible unless the
	server turned the inventory on (live match with loot enabled, or the Studio loot room).
]]

local Players = game:GetService("Players")

local InventoryHud = require(script.Parent.Loot.InventoryHud)
local InventoryScreen = require(script.Parent.Loot.InventoryScreen)
local LootScanner = require(script.Parent.Loot.LootScanner)

local player = Players.LocalPlayer

InventoryHud.start(player)
LootScanner.start(player)
InventoryScreen.new(player):start()
