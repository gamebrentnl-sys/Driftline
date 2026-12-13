--[[
	LootService (server)

	Wires the loot remotes to the Inventory, with every argument treated as hostile.
	Client -> server remotes (see docs/NETWORK_SECURITY.md):
	  Pickup(itemId, force?)   take a floor item (force = hold-to-swap armor/backpack)
	  Drop(slot, count)        slot 1-16 stack slots, 101-102 weapons, 201 armor
	  Use(itemId | nil)        start a consumable, nil cancels
	  EquipSlot(slot)          0 fists, 1-2 weapons
	  BoxTake(boxId, entry, force?)  take one entry of a death box
	Server -> client: InventorySnapshot, InventoryDiff, Feedback, LootNear (2 Hz, nearest 30 items and boxes within 40 studs).

	Live matches: with LootConfig.EnabledInMatches the inventory activates when a player's
	MatchAlive attribute turns true and deactivates when it turns false. Match code needs no
	changes. Studio loot room: see TestRoom.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local InventoryMath = require(ReplicatedStorage.Shared.Loot.InventoryMath)
local ItemCatalog = require(ReplicatedStorage.Shared.Loot.ItemCatalog)
local LootConfig = require(ReplicatedStorage.Shared.Loot.LootConfig)
local LootNet = require(ReplicatedStorage.Shared.Loot.LootNet)
local MatchShared = require(ReplicatedStorage.Shared.Match.MatchShared)
local Combat = require(script.Parent.Parent.Gunplay.Combat)
local RemoteGuard = require(script.Parent.Parent.Security.RemoteGuard)
local SecurityConfig = require(script.Parent.Parent.Security.SecurityConfig)
local Inventory = require(script.Parent.Inventory)
local LootRegistry = require(script.Parent.LootRegistry)
local LootSpawner = require(script.Parent.LootSpawner)
local DeathBox = require(script.Parent.DeathBox)
local UseItems = require(script.Parent.UseItems)

local LootService = {}

local remotes: { [string]: RemoteEvent }

local function limiter(name: string)
	local cfg = SecurityConfig.RateLimits[name]
	return RemoteGuard.newLimiter(cfg.rate, cfg.burst)
end

local limiters = {
	Pickup = limiter("LootPickup"),
	Drop = limiter("LootDrop"),
	Use = limiter("LootUse"),
	EquipSlot = limiter("LootEquip"),
	BoxTake = limiter("LootBox"),
}

local USABLE = {}
for _, id in ItemCatalog.usableIds() do
	USABLE[id] = true
end

local function feedback(player: Player, kind: string, a: any?, b: any?)
	remotes.Feedback:FireClient(player, kind, a, b)
end

-- Alive, loot active, not riding the ship or skydiving.
local function canAct(player: Player, remote: string): (Model?, BasePart?)
	if not Inventory.isActive(player) then
		RemoteGuard.reject(player, "Loot." .. remote, "inventory not active")
		return nil, nil
	end
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	if not character or not root or not root:IsA("BasePart") or not Combat.isAlive(character) then
		return nil, nil
	end
	local flags = MatchShared.CharacterAttributes
	if character:GetAttribute(flags.InShip) == true or character:GetAttribute(flags.Skydiving) == true then
		RemoteGuard.reject(player, "Loot." .. remote, "in ship or skydiving")
		return nil, nil
	end
	return character, root
end

local function onPickup(player: Player, itemId: any, force: any)
	if not RemoteGuard.isInteger(itemId, 1, 2 ^ 31) or (force ~= nil and type(force) ~= "boolean") then
		return RemoteGuard.reject(player, "Loot.Pickup", "malformed request")
	end
	if not limiters.Pickup:allow(player) then
		return RemoteGuard.reject(player, "Loot.Pickup", "rate limit")
	end
	local character, root = canAct(player, "Pickup")
	if not character or not root then
		return
	end
	if UseItems.isUsing(player) then
		return feedback(player, "Rejected", "Busy")
	end
	local floor = LootRegistry.get(itemId)
	if not floor then
		return feedback(player, "Rejected", "Gone")
	end
	if floor.kind ~= "Item" then
		return RemoteGuard.reject(player, "Loot.Pickup", "boxes are opened with BoxTake")
	end
	if (floor.position - root.Position).Magnitude > LootConfig.Pickup.MaxDistance then
		return RemoteGuard.reject(player, "Loot.Pickup", "too far from the item")
	end
	-- No yields from here to the end: the item is taken or left, never both.
	local item = floor.item
	local before = item.count
	local result = Inventory.give(player, item, { force = force == true })
	if result.taken > 0 then
		if result.leftover > 0 then
			LootRegistry.setCount(itemId, result.leftover)
		else
			LootRegistry.remove(itemId)
		end
		feedback(player, "Pickup", item.id, result.taken)
	else
		feedback(player, "Rejected", result.reason or "InventoryFull")
	end
	return before
end

local function onDrop(player: Player, slot: any, count: any)
	if not RemoteGuard.isInteger(slot, 1, 201) or not RemoteGuard.isInteger(count, 1, 999) then
		return RemoteGuard.reject(player, "Loot.Drop", "malformed request")
	end
	if not limiters.Drop:allow(player) then
		return RemoteGuard.reject(player, "Loot.Drop", "rate limit")
	end
	local character = canAct(player, "Drop")
	if not character then
		return
	end
	if Inventory.drop(player, slot, count) then
		UseItems.cancel(player, "drop")
	end
end

local function onUse(player: Player, itemId: any)
	if itemId ~= nil and not (type(itemId) == "string" and USABLE[itemId]) then
		return RemoteGuard.reject(player, "Loot.Use", "malformed request")
	end
	if not limiters.Use:allow(player) then
		return RemoteGuard.reject(player, "Loot.Use", "rate limit")
	end
	if itemId == nil then
		UseItems.cancel(player, "client")
		return
	end
	if not canAct(player, "Use") then
		return
	end
	local ok, why = UseItems.start(player, itemId)
	if not ok then
		feedback(player, "Rejected", why)
	end
end

local function onEquipSlot(player: Player, slot: any)
	if not RemoteGuard.isOneOf(slot, { 0, 1, 2 }) then
		return RemoteGuard.reject(player, "Loot.EquipSlot", "malformed request")
	end
	if not limiters.EquipSlot:allow(player) then
		return RemoteGuard.reject(player, "Loot.EquipSlot", "rate limit")
	end
	if not canAct(player, "EquipSlot") then
		return
	end
	if Inventory.equipSlot(player, slot) then
		UseItems.cancel(player, "weapon")
	end
end

local function onBoxTake(player: Player, boxId: any, entry: any, force: any)
	if
		not RemoteGuard.isInteger(boxId, 1, 2 ^ 31)
		or not RemoteGuard.isInteger(entry, 0, LootConfig.DeathBox.MaxEntries)
		or (force ~= nil and type(force) ~= "boolean")
	then
		return RemoteGuard.reject(player, "Loot.BoxTake", "malformed request")
	end
	if not limiters.BoxTake:allow(player) then
		return RemoteGuard.reject(player, "Loot.BoxTake", "rate limit")
	end
	local character, root = canAct(player, "BoxTake")
	if not character or not root then
		return
	end
	if UseItems.isUsing(player) then
		return feedback(player, "Rejected", "Busy")
	end
	local floor = LootRegistry.get(boxId)
	if not floor or floor.kind ~= "Box" then
		return feedback(player, "Rejected", "Gone")
	end
	if (floor.position - root.Position).Magnitude > LootConfig.Pickup.MaxDistance then
		return RemoteGuard.reject(player, "Loot.BoxTake", "too far from the box")
	end
	if entry == 0 then
		-- take everything that fits
		if DeathBox.takeAll(player, floor) > 0 then
			feedback(player, "Pickup", "Box", 1)
		else
			feedback(player, "Rejected", "InventoryFull")
		end
		LootService.pushNear(player)
		return
	end
	local entryItem = floor.entries and floor.entries[entry]
	local itemId = if entryItem then entryItem.id else nil
	local result = DeathBox.take(player, floor, entry, force == true)
	if not result then
		return feedback(player, "Rejected", "Gone")
	elseif result.taken > 0 then
		feedback(player, "Pickup", itemId, result.taken)
	else
		feedback(player, "Rejected", result.reason or "InventoryFull")
	end
	LootService.pushNear(player) -- the open box list refreshes at once
end

local lastPosition: { [Player]: Vector3 } = {}

local function matchInProgress(): boolean
	local folder = ReplicatedStorage:FindFirstChild(MatchShared.FOLDER_NAME)
	local state = folder and folder:GetAttribute("State")
	return state == MatchShared.States.Dropping or state == MatchShared.States.Playing
end

local function watchPlayer(player: Player)
	local attribute = MatchShared.PlayerAttributes.MatchAlive
	local function onMatchAlive()
		if not LootConfig.EnabledInMatches then
			return
		end
		if player:GetAttribute(attribute) == true then
			task.spawn(Inventory.activate, player, LootConfig.StartingKit.Match)
		elseif Inventory.isActive(player) then
			UseItems.cancel(player, "out")
			-- Out of the match mid-game (killed, ring): the inventory becomes a box. At the end
			-- of a match the floor is cleared anyway, so nothing is dropped then.
			if matchInProgress() then
				DeathBox.drop(player, lastPosition[player])
			end
			Inventory.deactivate(player)
		end
	end
	player:GetAttributeChangedSignal(attribute):Connect(onMatchAlive)
	player.CharacterRemoving:Connect(function()
		UseItems.cancel(player, "respawn")
	end)
end

-- Floor loot appears when the ship launches and disappears when the match ends.
local function watchMatch()
	local folder = ReplicatedStorage:WaitForChild(MatchShared.FOLDER_NAME)
	local states = MatchShared.States
	local function onState()
		local state = folder:GetAttribute("State")
		if state == states.Dropping then
			if LootConfig.EnabledInMatches then
				task.spawn(LootSpawner.spawn)
			end
		elseif state == states.Waiting or state == states.Ending then
			LootSpawner.clear()
		end
	end
	folder:GetAttributeChangedSignal("State"):Connect(onState)
	onState()
end

-- Tells one player about the closest floor items and boxes (up to 30 within 40 studs).
function LootService.pushNear(player: Player)
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	if not root or not root:IsA("BasePart") or not Inventory.isActive(player) then
		return
	end
	local list = {}
	for _, floor in
		LootRegistry.near(root.Position, LootConfig.Pickup.NearRadius, LootConfig.Pickup.NearListSize)
	do
		if floor.kind == "Box" then
			table.insert(list, {
				id = floor.id,
				kind = "Box",
				itemId = "Box",
				count = #(floor.entries or {}),
				rarity = floor.part:GetAttribute("Rarity") or 1,
				pos = floor.position,
				owner = floor.ownerName,
				entries = DeathBox.entriesOf(floor),
			})
		else
			table.insert(list, {
				id = floor.id,
				kind = "Item",
				itemId = floor.item.id,
				count = floor.item.count,
				rarity = ItemCatalog.Items[floor.item.id].Rarity,
				pos = floor.position,
			})
		end
	end
	remotes.LootNear:FireClient(player, list)
end

-- Every 0.5 s each active player hears about what lies around them.
local function streamNear()
	while true do
		task.wait(1 / LootConfig.Pickup.NearListHz)
		for _, player in Players:GetPlayers() do
			LootService.pushNear(player)
		end
	end
end

function LootService.start()
	remotes = LootNet.get()
	Inventory.init(remotes)
	Inventory.start()

	remotes.Pickup.OnServerEvent:Connect(onPickup)
	remotes.Drop.OnServerEvent:Connect(onDrop)
	remotes.Use.OnServerEvent:Connect(onUse)
	remotes.EquipSlot.OnServerEvent:Connect(onEquipSlot)
	remotes.BoxTake.OnServerEvent:Connect(onBoxTake)

	task.spawn(watchMatch)
	task.spawn(streamNear)

	for _, player in Players:GetPlayers() do
		watchPlayer(player)
	end
	Players.PlayerAdded:Connect(watchPlayer)
	task.spawn(function()
		while true do
			task.wait(0.5)
			for _, player in Players:GetPlayers() do
				local character = player.Character
				local root = character and character:FindFirstChild("HumanoidRootPart")
				if root and root:IsA("BasePart") and Inventory.isActive(player) then
					lastPosition[player] = root.Position
				end
			end
		end
	end)
	Players.PlayerRemoving:Connect(function(player)
		-- Leaving mid-match drops the inventory once (takeAll is once per life).
		if Inventory.isActive(player) and matchInProgress() then
			DeathBox.drop(player, lastPosition[player])
		end
		lastPosition[player] = nil
		UseItems.forget(player)
		for _, l in limiters do
			l:forget(player)
		end
	end)
end

LootService.Inventory = Inventory
LootService.Math = InventoryMath

return LootService
