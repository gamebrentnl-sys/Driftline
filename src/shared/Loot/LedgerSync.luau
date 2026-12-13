--[[
	LedgerSync

	Keeps an inventory table and a player's AmmoLedger agreeing. Pure (the ledger and
	inventory are plain tables), so Lune tests the reload/swap/drop interplay.

	pull: ledger -> inventory   magazines, reserve spent by reloads, equipped weapon
	push: inventory -> ledger   weapon list, magazines of new weapons, reserve, equipped weapon

	The server calls pull before and push after every inventory change (Inventory.mutate).
]]

local InventoryMath = require(script.Parent.InventoryMath)
local ItemCatalog = require(script.Parent.ItemCatalog)
local LootConfig = require(script.Parent.LootConfig)

local LedgerSync = {}

function LedgerSync.pull(inv: InventoryMath.Inventory, ledger: any, now: number)
	ledger:settle(now)
	for i = 1, LootConfig.Inventory.WeaponSlots do
		local weapon = inv.weapons[i]
		if weapon and ledger.ammo[weapon.id] ~= nil then
			weapon.mag = ledger.ammo[weapon.id]
		end
	end
	for _, ammoType in ItemCatalog.AmmoTypes do
		local inInventory = InventoryMath.reserveOf(inv, ammoType)
		local inLedger = ledger:reserveOf(ammoType)
		if inLedger < inInventory then
			InventoryMath.remove(inv, ItemCatalog.ammoItemId(ammoType), inInventory - inLedger)
		end
	end
	local equipped = ledger.equipped
	if equipped then
		local slot = InventoryMath.weaponSlotOf(inv, equipped)
		if slot then
			inv.activeWeapon = slot
		end
	elseif inv.activeWeapon ~= 0 and ledger.reloadWeapon == nil then
		inv.activeWeapon = 0
	end
end

-- Returns true when the equipped weapon, the weapon list or a magazine changed (the
-- client should be told the magazines again).
function LedgerSync.push(
	inv: InventoryMath.Inventory,
	ledger: any,
	now: number,
	extraTolerance: number
): boolean
	ledger.infiniteReserve = false
	local ids, mags = {}, {}
	for i = 1, LootConfig.Inventory.WeaponSlots do
		local weapon = inv.weapons[i]
		if weapon then
			table.insert(ids, weapon.id)
			mags[weapon.id] = weapon.mag
		end
	end
	local before = ledger.equipped
	local magsBefore = table.clone(ledger.ammo)
	ledger:setLoadout(ids, mags)
	for _, ammoType in ItemCatalog.AmmoTypes do
		ledger:setReserve(ammoType, InventoryMath.reserveOf(inv, ammoType))
	end
	local want = InventoryMath.activeWeaponId(inv)
	if want and ledger.equipped ~= want then
		ledger:equip(want, now, extraTolerance)
	elseif not want then
		ledger.equipped = nil
		ledger.reloadWeapon = nil
	end
	if ledger.equipped ~= before then
		return true
	end
	for weaponId, mag in ledger.ammo do
		if magsBefore[weaponId] ~= mag then
			return true
		end
	end
	for weaponId in magsBefore do
		if ledger.ammo[weaponId] == nil then
			return true
		end
	end
	return false
end

return LedgerSync
