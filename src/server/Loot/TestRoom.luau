--[[
	TestRoom (Studio only)

	A loot room so you can try the inventory alone, without a match:
	  1. In Studio, select Workspace and add a Boolean attribute  DriftlineLootTest = true
	     (before pressing Play, or while playing).
	  2. Set Workspace attribute DriftlineLootTestAction (a string) to one of:
	       teleport   moves you into the room (platform at -3200, 5, -400)
	       fill       gives a full test kit
	       clear      empties your inventory
	       box        fills your inventory, turns it into a death box at your feet, empties you
       hurt       takes 60 health and your whole shield
	       worldloot  spawns the arena loot (as at match start); clearloot removes ALL floor loot
       off        turns the loot test off again (back to the normal loadout)
	  The room lays out one of every item on the floor. Walk up and use the pickup key.

	Never runs in a live server and never when Workspace.DriftlineDisableCheats is true.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local ItemCatalog = require(ReplicatedStorage.Shared.Loot.ItemCatalog)
local LootConfig = require(ReplicatedStorage.Shared.Loot.LootConfig)
local Combat = require(script.Parent.Parent.Gunplay.Combat)
local Inventory = require(script.Parent.Inventory)
local LootRegistry = require(script.Parent.LootRegistry)
local DeathBox = require(script.Parent.DeathBox)
local LootSpawner = require(script.Parent.LootSpawner)

local TestRoom = {}

local CENTER = Vector3.new(-3200, 5, -400)
local ENABLE = "DriftlineLootTest"
local ACTION = "DriftlineLootTestAction"

local built = false
local enabled = false

local function allowed(): boolean
	return RunService:IsStudio() and Workspace:GetAttribute("DriftlineDisableCheats") ~= true
end

local function build()
	if built then
		return
	end
	built = true
	local floor = Instance.new("Part")
	floor.Name = "LootTestRoom"
	floor.Anchored = true
	floor.Size = Vector3.new(120, 2, 90)
	floor.Position = CENTER - Vector3.new(0, 1.5, 0)
	floor.Material = Enum.Material.Concrete
	floor.Color = Color3.fromRGB(70, 74, 82)
	floor.Parent = Workspace
end

-- One of everything that can spawn, in rows by kind (restocked on teleport).
local function stockRoom()
	if #LootRegistry.near(CENTER, 80, 1) > 0 then
		return
	end
	local row = 0
	for _, kind in { "Weapon", "Ammo", "Heal", "Shield", "Armor", "Backpack" } do
		local ids = ItemCatalog.idsOfKind(kind)
		for i, id in ids do
			local def = ItemCatalog.Items[id]
			local count = 1
			if def.Kind == "Ammo" then
				count = LootConfig.FloorAmmo[def.AmmoType :: string]
			elseif def.StackSize > 1 then
				count = def.StackSize
			end
			local position = CENTER + Vector3.new(-50 + (i - 1) * 7, 0.8, -35 + row * 10)
			LootRegistry.spawn({ id = id, count = count }, position)
		end
		row += 1
	end
end

local function fill(player: Player)
	for _, item in
		{
			{ id = "Backpack2", count = 1 },
			{ id = "Kestrel", count = 1 },
			{ id = "Wisp", count = 1 },
			{ id = "AmmoLight", count = 120 },
			{ id = "Patch", count = 4 },
			{ id = "FieldKit", count = 2 },
			{ id = "Cell", count = 4 },
			{ id = "Battery", count = 2 },
			{ id = "Armor3", count = 1 },
		}
	do
		Inventory.give(player, item)
	end
end

local function activateAll()
	for _, player in Players:GetPlayers() do
		if not Inventory.isActive(player) then
			task.spawn(Inventory.activate, player, {})
		end
	end
end

local function runAction(action: string)
	if action == "teleport" then
		stockRoom()
		for _, player in Players:GetPlayers() do
			local character = player.Character
			if character then
				character:PivotTo(CFrame.new(CENTER + Vector3.new(0, 4, 40)))
			end
		end
	elseif action == "fill" then
		for _, player in Players:GetPlayers() do
			fill(player)
		end
	elseif action == "clear" then
		for _, player in Players:GetPlayers() do
			Inventory.takeAll(player)
			Inventory.activate(player, {})
		end
	elseif action == "hurt" then
		for _, player in Players:GetPlayers() do
			local character = player.Character
			if character then
				local _, max = Combat.getShield(character)
				Combat.applyDamage(character, 60 + max, { source = "Test" })
			end
		end
	elseif action == "box" then
		for _, player in Players:GetPlayers() do
			fill(player)
			DeathBox.drop(player)
			task.wait(0.5)
			Inventory.activate(player, {})
		end
	elseif action == "worldloot" then
		task.spawn(LootSpawner.spawn)
	elseif action == "clearloot" then
		LootSpawner.clear()
	elseif action == "off" then
		Workspace:SetAttribute(ENABLE, false)
	end
end

local function refresh()
	local want = allowed() and Workspace:GetAttribute(ENABLE) == true
	if want and not enabled then
		enabled = true
		build()
		stockRoom()
		activateAll()
	elseif not want and enabled then
		enabled = false
		for _, player in Players:GetPlayers() do
			if Inventory.isActive(player) and not LootConfig.EnabledInMatches then
				Inventory.deactivate(player)
			end
		end
	end
end

function TestRoom.start()
	if not RunService:IsStudio() then
		return
	end
	Workspace:GetAttributeChangedSignal(ENABLE):Connect(refresh)
	Workspace:GetAttributeChangedSignal(ACTION):Connect(function()
		local action = Workspace:GetAttribute(ACTION)
		if allowed() and enabled and type(action) == "string" and action ~= "" then
			runAction(action)
			Workspace:SetAttribute(ACTION, "")
		end
	end)
	Players.PlayerAdded:Connect(function(player)
		player.CharacterAdded:Connect(function()
			if enabled then
				task.wait(0.5) -- the gunplay ledger and shield are rebuilt on spawn
				task.spawn(Inventory.activate, player, {})
			end
		end)
	end)
	refresh()
end

return TestRoom
