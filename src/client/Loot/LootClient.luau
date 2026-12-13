--[[
	LootClient

	The client's mirror of the server inventory plus the loot remotes. Everything in
	here is display state; the server decides. Other client modules read it:

	  LootClient.get()          the singleton
	  :inventory()              InventoryMath-shaped table (mirror)
	  :isActive()               true in a live match / loot test room (inventory rules apply)
	  :near()                   list of nearby floor items from the server (LootNear)
	  :reserveOf(ammoType)      spare rounds of a type
	  :weaponInSlot(1|2)        weapon id or nil
	  :moveMultiplier()         < 1 while using an item
	  :changed                  event fired after every snapshot or diff
	  :feedback                 event (kind, a, b) from the server: "Pickup", "Rejected"
	  :request*                 pickup, drop, use, equipSlot (all go through the server)

	The inventory screen sets `inventoryOpen`; gunplay reads it to stop firing.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local InventoryMath = require(ReplicatedStorage.Shared.Loot.InventoryMath)
local ItemCatalog = require(ReplicatedStorage.Shared.Loot.ItemCatalog)
local LootConfig = require(ReplicatedStorage.Shared.Loot.LootConfig)
local LootNet = require(ReplicatedStorage.Shared.Loot.LootNet)

local LootClient = {}
LootClient.__index = LootClient

local instance: any = nil

function LootClient.get()
	if not instance then
		instance = setmetatable({}, LootClient)
		instance:_init()
	end
	return instance
end

function LootClient:_init()
	self._player = Players.LocalPlayer
	self._inv = InventoryMath.new()
	self._active = false
	self._near = {} :: { any }
	self.inventoryOpen = false
	local changed = Instance.new("BindableEvent")
	self.changed = changed.Event
	self._changedFire = changed
	local feedback = Instance.new("BindableEvent")
	self.feedback = feedback.Event
	self._feedbackFire = feedback
	-- Fired when something other than the number keys asks for a weapon slot (the inventory
	-- screen); GunplayController answers it, so the gun and the server stay in step.
	local slotSelected = Instance.new("BindableEvent")
	self.slotSelected = slotSelected.Event
	self._slotSelectedFire = slotSelected
	-- Fired when the player presses the pickup key at a death box; the inventory screen opens it.
	local boxRequested = Instance.new("BindableEvent")
	self.boxRequested = boxRequested.Event
	self._boxRequestedFire = boxRequested
	self._remotes = LootNet.get()

	self._remotes.InventorySnapshot.OnClientEvent:Connect(function(inv, active)
		if type(inv) ~= "table" or type(inv.slots) ~= "table" or type(inv.weapons) ~= "table" then
			return
		end
		self._inv = inv
		self._active = active == true
		changed:Fire()
	end)
	self._remotes.InventoryDiff.OnClientEvent:Connect(function(ops)
		if type(ops) ~= "table" then
			return
		end
		LootNet.applyDiff(self._inv, ops)
		changed:Fire()
	end)
	self._remotes.LootNear.OnClientEvent:Connect(function(list)
		if type(list) == "table" then
			self._near = list
		end
	end)
	self._remotes.Feedback.OnClientEvent:Connect(function(kind, a, b)
		feedback:Fire(kind, a, b)
	end)
end

function LootClient:inventory(): InventoryMath.Inventory
	return self._inv
end

function LootClient:isActive(): boolean
	return self._active
end

function LootClient:near(): { any }
	return self._near
end

function LootClient:reserveOf(ammoType: string): number
	return InventoryMath.reserveOf(self._inv, ammoType)
end

function LootClient:weaponInSlot(slot: number): string?
	local weapon = self._inv.weapons[slot]
	return if weapon then weapon.id else nil
end

function LootClient:countOf(id: string): number
	return InventoryMath.countOf(self._inv, id)
end

-- Item being used right now and when it ends (server time), from the character attributes.
function LootClient:using(): (string?, number?)
	local character = self._player.Character
	if not character then
		return nil, nil
	end
	local id = character:GetAttribute("DriftlineUsing")
	local endsAt = character:GetAttribute("DriftlineUseEndsAt")
	if type(id) == "string" and type(endsAt) == "number" then
		return id, endsAt
	end
	return nil, nil
end

function LootClient:moveMultiplier(): number
	if self._active and self:using() then
		return LootConfig.Use.MoveSpeedMultiplier
	end
	return 1
end

function LootClient:selectSlot(slot: number)
	self._slotSelectedFire:Fire(slot)
end

function LootClient:openBox(boxId: number)
	self._boxRequestedFire:Fire(boxId)
end

function LootClient:requestBoxTake(boxId: number, entry: number, force: boolean?)
	self._remotes.BoxTake:FireServer(boxId, entry, force == true)
end

-- The nearby-list entry for one floor id (a box carries its `entries`).
function LootClient:nearEntry(id: number): any?
	for _, entry in self._near do
		if entry.id == id then
			return entry
		end
	end
	return nil
end

function LootClient:requestPickup(id: number, force: boolean?)
	self._remotes.Pickup:FireServer(id, force == true)
end

function LootClient:requestDrop(slot: number, count: number)
	self._remotes.Drop:FireServer(slot, count)
end

function LootClient:requestUse(id: string?)
	self._remotes.Use:FireServer(id)
end

function LootClient:requestEquipSlot(slot: number)
	self._remotes.EquipSlot:FireServer(slot)
end

function LootClient.nameOf(id: string): string
	local def = ItemCatalog.get(id)
	return if def then def.Name else id
end

return LootClient
