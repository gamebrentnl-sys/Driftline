--[[
	Inventory (server)

	One InventoryMath table per player, plus everything that keeps the rest of the
	game consistent with it:

	  - the player's AmmoLedger (weapons held, magazines, reserve ammo) in matches,
	  - the worn armor on the character (Combat shield tier and fill),
	  - the player attributes AmmoReserve<Type> (HUD), and
	  - the client mirror (InventorySnapshot + coalesced InventoryDiff).

	Active vs inactive
	  An inventory is *active* in a live match (when LootConfig.EnabledInMatches) or in the
	  Studio loot room. While active the inventory is the single source of truth: weapons,
	  reserve ammo and armor come from it. While inactive (lobby, training range, normal
	  Studio play) nothing here changes the old behaviour: full loadout, endless ammo.

	The AmmoLedger changes things behind our back (a reload takes ammo from the reserve,
	firing empties a magazine), so every mutation goes through Inventory.mutate:
	pull from the ledger -> change the table -> push to the ledger -> replicate.

	Never call InventoryMath on a player's table directly from outside this module.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local GunplayConfig = require(ReplicatedStorage.Shared.Gunplay.GunplayConfig)
local InventoryMath = require(ReplicatedStorage.Shared.Loot.InventoryMath)
local ItemCatalog = require(ReplicatedStorage.Shared.Loot.ItemCatalog)
local LedgerSync = require(ReplicatedStorage.Shared.Loot.LedgerSync)
local LootConfig = require(ReplicatedStorage.Shared.Loot.LootConfig)
local LootNet = require(ReplicatedStorage.Shared.Loot.LootNet)
local Combat = require(script.Parent.Parent.Gunplay.Combat)
local GunplayServer = require(script.Parent.Parent.Gunplay.GunplayServer)
local LootRegistry = require(script.Parent.LootRegistry)

type State = {
	inv: InventoryMath.Inventory,
	active: boolean,
	sent: InventoryMath.Inventory, -- what the client mirror holds
	dirty: boolean,
	lastSend: number,
	boxDropped: boolean,
	infiniteAmmo: boolean?, -- range mode: reloads never run dry (see setInfiniteAmmo)
}

local Inventory = {}

local states: { [Player]: State } = {}
local remotes: { [string]: RemoteEvent }? = nil

local function now(): number
	return Workspace:GetServerTimeNow()
end

local function ping(player: Player): number
	local ok, value = pcall(function()
		return player:GetNetworkPing()
	end)
	return if ok and type(value) == "number" then math.clamp(value, 0, 1) else 0.1
end

local function stateOf(player: Player): State
	local state = states[player]
	if not state then
		local inv = InventoryMath.new()
		state = {
			inv = inv,
			active = false,
			sent = InventoryMath.clone(inv),
			dirty = false,
			lastSend = 0,
			boxDropped = false,
		}
		states[player] = state
	end
	return state :: State
end

-- ─── Ledger and character sync ──────────────────────────────────────────────

-- Magazines, reserve and equipped weapon as the ledger has them now -> into the table.
local function pull(player: Player, state: State)
	if not state.active then
		return
	end
	local ledger = GunplayServer.getLedger(player)
	local inv = state.inv
	if ledger then
		LedgerSync.pull(inv, ledger, now())
	end
	local character = player.Character
	if character and inv.armorTier > 0 then
		local _, max, tier = Combat.getShield(character)
		if max > 0 and tier == inv.armorTier then
			inv.armorFraction = math.clamp((character:GetAttribute("Shield") or 0) / max, 0, 1)
		end
	end
end

local function applyArmor(player: Player, state: State)
	local character = player.Character
	if not character then
		return
	end
	local tier = state.inv.armorTier
	if Combat.getArmorTier(character) ~= tier then
		Combat.setShield(character, tier, true)
	end
	local _, max = Combat.getShield(character)
	character:SetAttribute("Shield", math.floor(max * state.inv.armorFraction + 0.5))
end

-- Table -> ledger, character and attributes.
local function push(player: Player, state: State)
	local inv = state.inv
	if state.active then
		local ledger = GunplayServer.getLedger(player)
		local changed = ledger ~= nil and LedgerSync.push(inv, ledger, now(), ping(player))
		if ledger and state.infiniteAmmo then
			ledger.infiniteReserve = true -- LedgerSync.push cleared it
		end
		if ledger and changed then
			for i = 1, LootConfig.Inventory.WeaponSlots do
				local weapon = inv.weapons[i]
				if weapon then
					GunplayServer.sendAmmo(player, weapon.id)
				end
			end
		end
		applyArmor(player, state)
	end
	for _, ammoType in ItemCatalog.AmmoTypes do
		player:SetAttribute("AmmoReserve" .. ammoType, InventoryMath.reserveOf(inv, ammoType))
	end
end

-- ─── Replication ────────────────────────────────────────────────────────────

local function sendSnapshot(player: Player, state: State)
	if not remotes then
		return
	end
	remotes.InventorySnapshot:FireClient(player, LootNet.snapshot(state.inv), state.active)
	state.sent = InventoryMath.clone(state.inv)
	state.dirty = false
	state.lastSend = now()
end

local function flush(player: Player, state: State)
	if not remotes or not state.dirty then
		return
	end
	local ops = LootNet.diff(state.sent, state.inv)
	state.dirty = false
	state.lastSend = now()
	if #ops > 0 then
		remotes.InventoryDiff:FireClient(player, ops)
		state.sent = InventoryMath.clone(state.inv)
	end
end

local function markDirty(player: Player, state: State)
	state.dirty = true
	-- Coalesce: send now if the last send is old enough, else on the next tick.
	if now() - state.lastSend >= LootConfig.DiffCoalesceSeconds then
		flush(player, state)
	end
end

-- ─── Public API ─────────────────────────────────────────────────────────────

function Inventory.init(loot: { [string]: RemoteEvent })
	remotes = loot
	task.spawn(function()
		while true do
			task.wait(LootConfig.DiffCoalesceSeconds)
			for player, state in states do
				if state.dirty then
					flush(player, state)
				end
			end
		end
	end)
	task.spawn(function()
		while true do
			task.wait(LootConfig.SnapshotResyncSeconds)
			for player, state in states do
				if state.active then
					pull(player, state)
					sendSnapshot(player, state)
				end
			end
		end
	end)
end

function Inventory.isActive(player: Player): boolean
	local state = states[player]
	return state ~= nil and state.active
end

-- The contract: a copy of the player's inventory (pulled up to date first).
function Inventory.get(player: Player): InventoryMath.Inventory
	local state = stateOf(player)
	pull(player, state)
	return InventoryMath.clone(state.inv)
end

-- Runs fn(inv) on the live table with the sync steps around it. Returns fn's result.
function Inventory.mutate(player: Player, fn: (InventoryMath.Inventory) -> any): any
	local state = stateOf(player)
	pull(player, state)
	local result = fn(state.inv)
	push(player, state)
	markDirty(player, state)
	return result
end

-- Turns the inventory on (match start or loot room) with an empty kit, off-ground items
-- cleared. Weapons, ammo and armor now come only from the inventory.
function Inventory.activate(player: Player, kit: { InventoryMath.Item }?)
	local state = stateOf(player)
	state.inv = InventoryMath.new()
	state.active = true
	state.boxDropped = false
	state.infiniteAmmo = nil
	for _, item in kit or {} do
		InventoryMath.add(state.inv, item)
	end
	-- The ledger and shield of a fresh character appear a moment after spawn.
	local character = player.Character
	if character then
		for _ = 1, 30 do
			if character:GetAttribute("MaxShield") ~= nil then
				break
			end
			task.wait(0.1)
		end
	end
	push(player, state)
	sendSnapshot(player, state)
end

-- Back to the plain loadout world (lobby, training). Keeps nothing.
function Inventory.deactivate(player: Player)
	local state = states[player]
	if not state then
		return
	end
	state.active = false
	state.infiniteAmmo = nil
	state.inv = InventoryMath.new()
	local ledger = GunplayServer.getLedger(player)
	if ledger then
		ledger.infiniteReserve = GunplayConfig.InfiniteReserveOutsideMatch
		ledger:setLoadout(GunplayConfig.Loadout)
		ledger.equipped = GunplayConfig.Loadout[1]
	end
	for _, ammoType in ItemCatalog.AmmoTypes do
		player:SetAttribute("AmmoReserve" .. ammoType, nil)
	end
	sendSnapshot(player, state)
end

-- Range mode: reloads draw nothing from the reserve while on (the client mirrors it through
-- the RangeInfiniteAmmo player attribute). Cleared by activate and deactivate.
function Inventory.setInfiniteAmmo(player: Player, on: boolean)
	local state = states[player]
	if not state or not state.active then
		return
	end
	state.infiniteAmmo = if on then true else nil
	Inventory.mutate(player, function() end)
end

-- Adds an item. Floor weapons that carry no magazine yet come with a full one.
-- Items pushed out by a swap go to the floor at the player's feet.
function Inventory.give(
	player: Player,
	item: InventoryMath.Item,
	opts: { force: boolean?, replaceWeapon: number? }?
): InventoryMath.AddResult
	local def = ItemCatalog.get(item.id)
	local payload = { id = item.id, count = item.count, mag = item.mag, fraction = item.fraction }
	if def and def.Kind == "Weapon" and payload.mag == nil then
		payload.mag = GunplayConfig.Weapons[item.id].MagSize
	end
	local result = Inventory.mutate(player, function(inv)
		return InventoryMath.add(inv, payload, opts)
	end)
	Inventory.dropToFloor(player, result.drops)
	return result
end

function Inventory.dropToFloor(player: Player, items: { InventoryMath.Item })
	if #items == 0 then
		return
	end
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
	local origin = if root then root.Position - Vector3.new(0, 2.5, 0) else Vector3.new(0, 5, 0)
	LootRegistry.dropAround(items, origin, if character then { character } else nil)
end

-- Slot ids for the Drop remote: 1..16 stack slots, 101-102 weapon slots, 201 armor.
function Inventory.drop(player: Player, slot: number, count: number): boolean
	local dropped: InventoryMath.Item? = nil
	Inventory.mutate(player, function(inv)
		if slot >= 1 and slot <= 16 then
			dropped = InventoryMath.dropSlot(inv, slot, count)
		elseif slot == 101 or slot == 102 then
			dropped = InventoryMath.dropWeapon(inv, slot - 100)
		elseif slot == 201 then
			dropped = InventoryMath.dropArmor(inv)
		end
	end)
	if dropped then
		Inventory.dropToFloor(player, { dropped })
		return true
	end
	return false
end

-- 0 = fists, 1..2 = a held weapon. Returns whether it changed.
function Inventory.equipSlot(player: Player, slot: number): boolean
	local changed = false
	Inventory.mutate(player, function(inv)
		changed = InventoryMath.equip(inv, slot)
	end)
	return changed
end

function Inventory.countOf(player: Player, id: string): number
	return InventoryMath.countOf(stateOf(player).inv, id)
end

-- Takes one unit of a consumable (after its use time). False if it is gone.
function Inventory.consume(player: Player, id: string): boolean
	return Inventory.mutate(player, function(inv)
		return InventoryMath.consume(inv, id)
	end) == true
end

-- Empties the inventory and returns the contents (death box, leaving the game).
-- Only the first call per life returns items, so leaving + dying cannot dupe.
function Inventory.takeAll(player: Player): { InventoryMath.Item }
	local state = stateOf(player)
	if state.boxDropped then
		return {}
	end
	pull(player, state)
	state.boxDropped = true
	local held = InventoryMath.clear(state.inv)
	push(player, state)
	markDirty(player, state)
	return held
end

function Inventory.resend(player: Player)
	local state = states[player]
	if state then
		sendSnapshot(player, state)
	end
end

function Inventory.start()
	Players.PlayerRemoving:Connect(function(player)
		states[player] = nil
	end)
	for _, player in Players:GetPlayers() do
		stateOf(player)
	end
	Players.PlayerAdded:Connect(function(player)
		stateOf(player)
		task.defer(function()
			if player.Parent then
				sendSnapshot(player, stateOf(player))
			end
		end)
	end)
end

return Inventory
