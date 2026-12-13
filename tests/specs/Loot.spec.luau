-- Loot: item catalog, inventory rules, spawn tables (LootSim), wire diffs and the
-- reserve-ammo rules of AmmoLedger / WeaponStateMachine.
return function(t, place)
	local function shared(path)
		return place.require(place.find("ReplicatedStorage.Shared." .. path))
	end
	local Catalog = shared("Loot.ItemCatalog")
	local Config = shared("Loot.LootConfig")
	local Inv = shared("Loot.InventoryMath")
	local Tables = shared("Loot.LootTables")
	local Net = shared("Loot.LootNet")
	local AmmoLedger = shared("Gunplay.AmmoLedger")
	local Machine = shared("Gunplay.WeaponStateMachine")
	local Gun = shared("Gunplay.GunplayConfig")
	local Random = require("../lib/FakeRandom")

	local function ok(inv)
		local problems = Inv.violations(inv)
		t.eq(#problems, 0, table.concat(problems, "; "))
	end

	-- ── Catalog ─────────────────────────────────────────────────────────────
	t.test("catalog: sane stacks, use times and links to weapons/armor", function()
		for _, id in Catalog.ids() do
			local def = Catalog.get(id)
			t.ok(def.StackSize >= 1, id .. " stack")
			t.ok(def.Rarity >= 1 and def.Rarity <= 4, id .. " rarity")
			if def.Usable then
				t.ok(def.UseTime > 0, id .. " use time")
			end
			if def.Kind == "Weapon" then
				t.ok(Gun.Weapons[id] ~= nil, id .. " exists in GunplayConfig")
				t.eq(Gun.Weapons[id].AmmoType, def.AmmoType, id .. " ammo type matches")
				t.ok(Catalog.get(Catalog.ammoItemId(def.AmmoType)) ~= nil)
			end
			if def.Kind == "Armor" then
				t.ok(Gun.ShieldTiers[def.Tier] ~= nil)
			end
		end
	end)
	t.test("catalog: usable ids are exactly the consumables", function()
		local usable = Catalog.usableIds()
		table.sort(usable)
		t.eq(table.concat(usable, ","), "Battery,Cell,FieldKit,Patch")
	end)
	t.test("catalog: reference stack sizes", function()
		t.eq(Catalog.get("AmmoLight").StackSize, 60)
		t.eq(Catalog.get("AmmoShell").StackSize, 20)
		t.eq(Catalog.get("Patch").StackSize, 4)
		t.eq(Catalog.get("Battery").StackSize, 2)
	end)

	-- ── Inventory: stacks and slots ─────────────────────────────────────────
	t.test("slot capacity grows with the backpack", function()
		t.eq(Inv.slotCapacity(0), 10)
		t.eq(Inv.slotCapacity(1), 12)
		t.eq(Inv.slotCapacity(2), 14)
		t.eq(Inv.slotCapacity(3), 16)
	end)
	t.test("ammo stacks fill then open new slots", function()
		local inv = Inv.new()
		local r = Inv.add(inv, { id = "AmmoLight", count = 100 })
		t.eq(r.taken, 100)
		t.eq(#inv.slots, 2)
		t.eq(inv.slots[1].count, 60)
		t.eq(inv.slots[2].count, 40)
		Inv.add(inv, { id = "AmmoLight", count = 30 })
		t.eq(inv.slots[2].count, 60)
		t.eq(inv.slots[3].count, 10)
		t.eq(Inv.reserveOf(inv, "Light"), 130)
		ok(inv)
	end)
	t.test("full inventory refuses and reports leftover; partial pickup takes what fits", function()
		local inv = Inv.new()
		for _ = 1, 10 do
			Inv.add(inv, { id = "AmmoShell", count = 20 })
		end
		t.eq(#inv.slots, 10)
		local r = Inv.add(inv, { id = "Patch", count = 1 })
		t.eq(r.taken, 0)
		t.eq(r.leftover, 1)
		t.eq(r.reason, "InventoryFull")
		-- free one slot of shells, then 5 patches only 4 fit
		Inv.dropSlot(inv, 1, 20)
		local r2 = Inv.add(inv, { id = "Patch", count = 5 })
		t.eq(r2.taken, 4)
		t.eq(r2.leftover, 1)
		ok(inv)
	end)
	t.test("roomFor matches what add can take", function()
		local inv = Inv.new()
		Inv.add(inv, { id = "AmmoLight", count = 50 })
		t.eq(Inv.roomFor(inv, "AmmoLight"), 9 * 60 + 10)
	end)
	t.test("add rejects unknown ids and bad counts without changes", function()
		local inv = Inv.new()
		t.eq(Inv.add(inv, { id = "Nope", count = 1 }).reason, "UnknownItem")
		t.eq(Inv.add(inv, { id = "Patch", count = 0 }).reason, "BadCount")
		t.eq(Inv.add(inv, { id = "Patch", count = -5 }).reason, "BadCount")
		t.eq(#inv.slots, 0)
	end)
	t.test("drop clamps to the stack and removes empty slots", function()
		local inv = Inv.new()
		Inv.add(inv, { id = "Cell", count = 3 })
		local item = Inv.dropSlot(inv, 1, 999)
		t.eq(item.count, 3)
		t.eq(#inv.slots, 0)
		local none, why = Inv.dropSlot(inv, 1, 1)
		t.eq(none, nil)
		t.eq(why, "NoSuchSlot")
		local neg = Inv.add(inv, { id = "Cell", count = 4 })
		t.eq(neg.taken, 4)
		t.eq(Inv.dropSlot(inv, 1, -9).count, 1) -- never negative
	end)
	t.test("consume takes one and fails when none left", function()
		local inv = Inv.new()
		Inv.add(inv, { id = "Patch", count = 2 })
		t.ok(Inv.consume(inv, "Patch"))
		t.ok(Inv.consume(inv, "Patch"))
		t.eq(Inv.consume(inv, "Patch"), false)
		t.eq(#inv.slots, 0)
	end)

	-- ── Inventory: weapons ──────────────────────────────────────────────────
	t.test("two weapon slots; first pickup becomes active", function()
		local inv = Inv.new()
		Inv.add(inv, { id = "Kestrel", count = 1, mag = 25 })
		t.eq(inv.activeWeapon, 1)
		Inv.add(inv, { id = "Wisp", count = 1, mag = 10 })
		t.eq(inv.activeWeapon, 1)
		t.eq(Inv.weaponSlotOf(inv, "Wisp"), 2)
		ok(inv)
	end)
	t.test("third weapon swaps with the active one and drops it with its magazine", function()
		local inv = Inv.new()
		Inv.add(inv, { id = "Kestrel", count = 1, mag = 17 })
		Inv.add(inv, { id = "Wisp", count = 1, mag = 10 })
		local r = Inv.add(inv, { id = "Breaker", count = 1, mag = 6 })
		t.eq(#r.drops, 1)
		t.eq(r.drops[1].id, "Kestrel")
		t.eq(r.drops[1].mag, 17)
		t.eq(inv.weapons[1].id, "Breaker")
		t.eq(inv.activeWeapon, 1)
		local r2 = Inv.add(inv, { id = "Kestrel", count = 1, mag = 3 }, { replaceWeapon = 2 })
		t.eq(r2.drops[1].id, "Wisp")
		t.eq(inv.weapons[2].id, "Kestrel")
		t.eq(inv.weapons[2].mag, 3)
	end)
	t.test("drop weapon then re-pick keeps the magazine (no refill exploit)", function()
		local inv = Inv.new()
		Inv.add(inv, { id = "Kestrel", count = 1, mag = 4 })
		local item = Inv.dropWeapon(inv, 1)
		t.eq(inv.activeWeapon, 0)
		Inv.add(inv, item)
		t.eq(inv.weapons[1].mag, 4)
	end)
	t.test("equip only held weapons or fists", function()
		local inv = Inv.new()
		Inv.add(inv, { id = "Wisp", count = 1 })
		t.eq(Inv.equip(inv, 2), false)
		t.eq(Inv.equip(inv, 0), true)
		t.eq(inv.activeWeapon, 0)
		t.eq(Inv.equip(inv, 1), true)
	end)

	-- ── Inventory: armor and backpack ───────────────────────────────────────
	t.test("better armor swaps; old armor drops with its remaining shield", function()
		local inv = Inv.new()
		Inv.add(inv, { id = "Armor1", count = 1 })
		Inv.setArmorFraction(inv, 0.4)
		local r = Inv.add(inv, { id = "Armor3", count = 1 })
		t.eq(inv.armorTier, 3)
		t.eq(#r.drops, 1)
		t.eq(r.drops[1].id, "Armor1")
		t.near(r.drops[1].fraction, 0.4)
	end)
	t.test("worse or equal armor is refused unless forced", function()
		local inv = Inv.new()
		Inv.add(inv, { id = "Armor3", count = 1 })
		local r = Inv.add(inv, { id = "Armor2", count = 1 })
		t.eq(r.reason, "BetterArmorEquipped")
		t.eq(inv.armorTier, 3)
		local forced = Inv.add(inv, { id = "Armor2", count = 1 }, { force = true })
		t.eq(inv.armorTier, 2)
		t.eq(forced.drops[1].id, "Armor3")
	end)
	t.test("armor swap cannot refill the shield (damage stays with the piece)", function()
		local inv = Inv.new()
		Inv.add(inv, { id = "Armor2", count = 1 })
		Inv.setArmorFraction(inv, 0.1)
		local drop = Inv.dropArmor(inv)
		t.near(drop.fraction, 0.1)
		Inv.add(inv, drop)
		t.near(inv.armorFraction, 0.1)
	end)
	t.test("backpack upgrades grow slots; forced downgrade drops overflow", function()
		local inv = Inv.new()
		Inv.add(inv, { id = "Backpack3", count = 1 })
		t.eq(Inv.slotCapacity(inv.backpack), 16)
		for _ = 1, 16 do
			Inv.add(inv, { id = "AmmoShell", count = 20 })
		end
		t.eq(#inv.slots, 16)
		t.eq(Inv.add(inv, { id = "Backpack2", count = 1 }).reason, "BetterBackpackEquipped")
		local r = Inv.add(inv, { id = "Backpack1", count = 1 }, { force = true })
		t.eq(#inv.slots, 12)
		t.eq(#r.drops, 1 + 4) -- old bag plus four overflow slots
		ok(inv)
	end)

	-- ── Inventory: conservation (dupe / loss) ───────────────────────────────
	t.test("clear returns everything and nothing is duplicated", function()
		local inv = Inv.new()
		Inv.add(inv, { id = "Kestrel", count = 1, mag = 9 })
		Inv.add(inv, { id = "Armor2", count = 1 })
		Inv.add(inv, { id = "Backpack1", count = 1 })
		Inv.add(inv, { id = "AmmoLight", count = 90 })
		Inv.add(inv, { id = "Patch", count = 3 })
		local before = Inv.totals(inv)
		local held = Inv.clear(inv)
		local sum = {}
		for _, item in held do
			sum[item.id] = (sum[item.id] or 0) + item.count
		end
		for id, n in before do
			t.eq(sum[id], n, id)
		end
		t.eq(#Inv.contents(inv), 0)
		t.eq(inv.activeWeapon, 0)
		ok(inv)
	end)
	t.test("random operation fuzz never breaks inventory rules or creates items", function()
		local rng = Random.new(77)
		local inv = Inv.new()
		local ids = Catalog.ids()
		local made, lost = {}, {}
		for _ = 1, 4000 do
			local action = rng:NextInteger(1, 4)
			if action <= 2 then
				local id = ids[rng:NextInteger(1, #ids)]
				local def = Catalog.get(id)
				local count = if def.StackSize > 1 then rng:NextInteger(1, def.StackSize * 2) else 1
				local r = Inv.add(inv, { id = id, count = count, mag = 5 })
				made[id] = (made[id] or 0) + r.taken
				for _, d in r.drops do
					lost[d.id] = (lost[d.id] or 0) + d.count
				end
			elseif action == 3 and #inv.slots > 0 then
				local item = Inv.dropSlot(inv, rng:NextInteger(1, #inv.slots), rng:NextInteger(1, 80))
				lost[item.id] = (lost[item.id] or 0) + item.count
			else
				local item = Inv.dropWeapon(inv, rng:NextInteger(1, 2))
				if item then
					lost[item.id] = (lost[item.id] or 0) + 1
				end
			end
			ok(inv)
		end
		local totals = Inv.totals(inv)
		for id, n in totals do
			t.ok(n <= (made[id] or 0), id .. " has more than ever entered")
		end
	end)

	-- ── Loot tables / LootSim ───────────────────────────────────────────────
	t.test("rolls are deterministic per seed", function()
		local a = Tables.simulate("Mid", Random.new(5), 200)
		local b = Tables.simulate("Mid", Random.new(5), 200)
		t.eq(a.items, b.items)
		for id, n in a.byId do
			t.eq(b.byId[id], n, id)
		end
	end)
	t.test("zero-weight items never spawn", function()
		for _, tier in Tables.Tiers do
			local report = Tables.simulate(tier, Random.new(11), 3000)
			for id, n in report.byId do
				t.ok(
					Catalog.get(id).Weight > 0 or Catalog.get(id).Kind == "Ammo",
					id .. " spawned with weight 0"
				)
				if n > 0 then
					t.ok(id ~= "Frag" and id ~= "AttachmentCrate" and id ~= "Armor5", id)
					t.ok(id ~= "AmmoHeavy" and id ~= "AmmoEnergy" and id ~= "AmmoLong", id)
				end
			end
		end
	end)
	t.test("better zones roll better rarity", function()
		local function share(tier)
			local r = Tables.simulate(tier, Random.new(3), 6000)
			return (r.byRarity[3] + r.byRarity[4]) / r.items
		end
		t.ok(share("Low") < share("Mid"), "Low < Mid")
		t.ok(share("Mid") < share("High"), "Mid < High")
	end)
	t.test("every roll names a real item with a positive count", function()
		local rng = Random.new(42)
		for _, tier in Tables.Tiers do
			for _ = 1, 2000 do
				for _, roll in Tables.rollPoint(tier, rng) do
					t.ok(Catalog.get(roll.id) ~= nil)
					t.ok(roll.count >= 1)
				end
			end
		end
	end)
	t.test("hot zone adds rolls and uses the High tables", function()
		local rng = Random.new(8)
		local normal = Tables.simulate("Low", rng, 2000)
		local hot = Tables.simulate("Low", Random.new(8), 2000, { hot = true })
		t.ok(hot.items > normal.items * 1.5)
		t.ok(hot.byRarity[3] + hot.byRarity[4] > normal.byRarity[3] + normal.byRarity[4])
	end)
	t.test("weapons come with bonus ammo of their type", function()
		local rng = Random.new(21)
		local seen = false
		for _ = 1, 500 do
			local rolls = Tables.rollPoint("High", rng)
			for i, roll in rolls do
				if Catalog.get(roll.id).Kind == "Weapon" then
					local nxt = rolls[i + 1]
					t.ok(nxt ~= nil and nxt.id == Catalog.ammoItemId(Catalog.get(roll.id).AmmoType))
					seen = true
				end
			end
		end
		t.ok(seen)
	end)
	t.test("point count follows density", function()
		t.ok(Tables.pointsForArea("High", 100000) > Tables.pointsForArea("Mid", 100000))
		t.ok(Tables.pointsForArea("Mid", 100000) > Tables.pointsForArea("Low", 100000))
		t.ok(Tables.pointsForArea("Low", 1) >= 1)
	end)
	t.test("LootSim: items per category stay in a sane band (Mid)", function()
		local r = Tables.simulate("Mid", Random.new(100), 10000)
		local function frac(kind)
			return (r.byCategory[kind] or 0) / r.items
		end
		t.ok(frac("Ammo") > 0.2 and frac("Ammo") < 0.5, "ammo share " .. frac("Ammo"))
		t.ok(frac("Weapon") > 0.1 and frac("Weapon") < 0.35, "weapon share " .. frac("Weapon"))
		t.ok(frac("Armor") > 0.03 and frac("Armor") < 0.2, "armor share " .. frac("Armor"))
	end)

	t.test("planSpots stays inside the part budget and keeps every area", function()
		local areas = {}
		for i = 1, 7 do
			table.insert(
				areas,
				{ name = "A" .. i, tier = ({ "High", "Mid", "Low" })[i % 3 + 1], area = math.pi * 140 ^ 2 }
			)
		end
		local plan = Tables.planSpots(areas, Config.Spawn.WildernessPoints, Config.Budget.MaxFloorParts)
		t.ok(plan.items <= Config.Budget.MaxFloorParts)
		for _, area in areas do
			t.ok(plan.points[area.name] >= 1, area.name)
		end
		-- a tiny budget scales everything down but never to zero points per area
		local tight = Tables.planSpots(areas, 100, 50)
		t.ok(tight.scale < 1)
		t.ok(tight.items <= 50)
		for _, area in areas do
			t.ok(tight.points[area.name] >= 1)
		end
	end)
	t.test("configured arena areas fit the budget without scaling too hard", function()
		local areas = {}
		for name, tier in Config.Spawn.PoiTiers do
			table.insert(areas, { name = name, tier = tier, area = math.pi * Config.Spawn.PoiRadius ^ 2 })
		end
		local plan = Tables.planSpots(areas, Config.Spawn.WildernessPoints, Config.Budget.MaxFloorParts)
		t.ok(plan.scale > 0.7, "scale " .. plan.scale)
	end)

	-- ── Death box ───────────────────────────────────────────────────────────
	local Box = shared("Loot.LootBox")
	local function packed()
		local inv = Inv.new()
		Inv.add(inv, { id = "Backpack3", count = 1 })
		Inv.add(inv, { id = "Kestrel", count = 1, mag = 12 })
		Inv.add(inv, { id = "Wisp", count = 1, mag = 7 })
		Inv.add(inv, { id = "Armor4", count = 1, fraction = 0.5 })
		Inv.add(inv, { id = "AmmoLight", count = 130 })
		Inv.add(inv, { id = "AmmoShell", count = 25 })
		Inv.add(inv, { id = "Patch", count = 4 })
		Inv.add(inv, { id = "Battery", count = 2 })
		return inv
	end
	t.test("box: colour follows the best item; compact merges stackables only", function()
		local inv = packed()
		local held = Inv.contents(inv)
		t.eq(Box.bestRarity(held), 4) -- gold armor
		t.eq(Box.bestRarity({}), 1)
		local entries = Box.compact(held, 32)
		local lightEntries = 0
		for _, e in entries do
			if e.id == "AmmoLight" then
				lightEntries += 1
				t.eq(e.count, 130)
			end
		end
		t.eq(lightEntries, 1)
		t.eq(#Box.split(entries, 3), math.ceil(#entries / 3))
	end)
	t.test("box: everything in a box can be taken again with nothing lost or duplicated", function()
		local before = Inv.totals(packed())
		local entries = Box.compact(Inv.contents(packed()), 32)
		local taker = Inv.new()
		-- repeatedly take the first entry (backpack comes before the stacks, so room grows first)
		while #entries > 0 do
			local r = Box.take(entries, 1, taker)
			t.ok(r ~= nil and r.taken > 0)
		end
		ok(taker)
		t.eq(#entries, 0)
		local after = Inv.totals(taker)
		for id, n in before do
			t.eq(after[id], n, id)
		end
		-- armor and weapons kept their state
		t.near(taker.armorFraction, 0.5)
		t.eq(taker.weapons[1].mag, 12)
	end)
	t.test("box: a full taker leaves the rest in the box; a second taker gets it", function()
		local entries = Box.compact({ { id = "AmmoShell", count = 40 }, { id = "Patch", count = 3 } }, 32)
		local full = Inv.new()
		for _ = 1, 10 do
			Inv.add(full, { id = "AmmoLight", count = 60 })
		end
		local r = Box.take(entries, 1, full)
		t.eq(r.taken, 0)
		t.eq(r.reason, "InventoryFull")
		t.eq(#entries, 2)
		local other = Inv.new()
		Box.take(entries, 1, other)
		Box.take(entries, 1, other)
		t.eq(#entries, 0)
		t.eq(Inv.countOf(other, "AmmoShell"), 40)
		t.eq(Box.take(entries, 1, other), nil) -- gone: a second take of the same entry finds nothing
	end)
	t.test("box: clear + contents + clear again cannot dupe (leave after death)", function()
		local inv = packed()
		local first = Inv.clear(inv)
		local second = Inv.clear(inv)
		t.ok(#first > 0)
		t.eq(#second, 0)
	end)

	-- ── Wire format ─────────────────────────────────────────────────────────
	t.test("diff + applyDiff reproduces the new inventory", function()
		local rng = Random.new(9)
		local server = Inv.new()
		local mirror = Inv.new()
		local ids = Catalog.ids()
		for _ = 1, 300 do
			local before = Inv.clone(server)
			for _ = 1, rng:NextInteger(1, 3) do
				if rng:NextNumber() < 0.7 then
					local id = ids[rng:NextInteger(1, #ids)]
					Inv.add(server, { id = id, count = rng:NextInteger(1, 70), mag = rng:NextInteger(0, 20) })
				elseif #server.slots > 0 then
					Inv.dropSlot(server, rng:NextInteger(1, #server.slots), rng:NextInteger(1, 60))
				end
			end
			if rng:NextNumber() < 0.2 then
				Inv.equip(server, rng:NextInteger(0, 2))
			end
			Net.applyDiff(mirror, Net.diff(before, server))
			t.eq(#mirror.slots, #server.slots, "slot count")
			for i, slot in server.slots do
				t.eq(mirror.slots[i].id, slot.id)
				t.eq(mirror.slots[i].count, slot.count)
			end
			t.eq(mirror.backpack, server.backpack)
			t.eq(mirror.armorTier, server.armorTier)
			t.eq(mirror.activeWeapon, server.activeWeapon)
			for i = 1, 2 do
				t.eq(mirror.weapons[i] and mirror.weapons[i].id, server.weapons[i] and server.weapons[i].id)
				t.eq(mirror.weapons[i] and mirror.weapons[i].mag, server.weapons[i] and server.weapons[i].mag)
			end
		end
	end)
	t.test("applyDiff ignores malformed ops", function()
		local inv = Inv.new()
		Net.applyDiff(inv, { { "slot", "x", 1 }, { "bag" }, { "weapon" }, { "zzz", 1 }, {} })
		t.eq(#inv.slots, 0)
		t.eq(inv.backpack, 0)
	end)
	t.test("unchanged inventory yields an empty diff", function()
		local inv = Inv.new()
		Inv.add(inv, { id = "Patch", count = 2 })
		t.eq(#Net.diff(inv, Inv.clone(inv)), 0)
	end)

	-- ── Ammo ledger reserve ─────────────────────────────────────────────────
	local function stats(weaponId)
		local def = Gun.Weapons[weaponId]
		return def
	end
	local function ledger(reserve)
		local l = AmmoLedger.new(stats, { "Kestrel", "Wisp" }, 0, 1)
		l.infiniteReserve = false
		l:setReserve("Light", reserve)
		l:equip("Kestrel", 0, 0)
		return l
	end
	t.test("ledger: default is infinite reserve (no regression)", function()
		local l = AmmoLedger.new(stats, { "Kestrel" }, 0, 1)
		l.ammo.Kestrel = 0
		t.ok(l:reload("Kestrel", 100, 0))
		l:fire("Kestrel", 200) -- settles the reload
		t.eq(l.ammo.Kestrel, Gun.Weapons.Kestrel.MagSize - 1)
	end)
	t.test("ledger: reload takes only what the reserve has (partial reload)", function()
		local l = ledger(10)
		l.ammo.Kestrel = 5
		t.ok(l:reload("Kestrel", 100, 0))
		l:fire("Kestrel", 200)
		t.eq(l.ammo.Kestrel, 5 + 10 - 1)
		t.eq(l:reserveOf("Light"), 0)
	end)
	t.test("ledger: empty reserve refuses a reload", function()
		local l = ledger(0)
		l.ammo.Kestrel = 3
		t.eq(l:reload("Kestrel", 100, 0), false)
	end)
	t.test("ledger: reload consumes only the missing rounds", function()
		local l = ledger(100)
		l.ammo.Kestrel = Gun.Weapons.Kestrel.MagSize - 4
		t.ok(l:reload("Kestrel", 0, 0))
		l:fire("Kestrel", 100)
		t.eq(l:reserveOf("Light"), 96)
	end)
	t.test("ledger: swapping before MagIn keeps the ammo in the reserve", function()
		local l = ledger(50)
		l.ammo.Kestrel = 0
		t.ok(l:reload("Kestrel", 0, 0))
		l:equip("Wisp", 0.1, 0)
		t.eq(l:reserveOf("Light"), 50)
		t.eq(l.ammo.Kestrel, 0)
	end)
	t.test("ledger: setLoadout keeps magazines of kept weapons and seeds new ones", function()
		local l = ledger(0)
		l.ammo.Kestrel = 7
		l:setLoadout({ "Kestrel", "Breaker" }, { Breaker = 2 })
		t.eq(l.ammo.Kestrel, 7)
		t.eq(l.ammo.Breaker, 2)
		t.eq(l.ammo.Wisp, nil)
		l:setLoadout({ "Breaker" })
		t.eq(l.equipped, nil)
		t.eq(l:equip("Kestrel", 0, 0), false)
	end)
	t.test("ledger: grantAmmo adds to the reserve", function()
		local l = ledger(5)
		l:grantAmmo("Light", 20)
		t.eq(l:reserveOf("Light"), 25)
	end)

	-- ── Weapon state machine reserve mirror ─────────────────────────────────
	local function machine()
		local m = Machine.new(function(id)
			return Gun.Weapons[id]
		end)
		m:equip("Kestrel", 0)
		m:update(5)
		return m
	end
	t.test("state machine: infinite reserve by default", function()
		local m = machine()
		m:setAmmo("Kestrel", 0)
		t.ok(m:reload(10))
	end)
	t.test("state machine: reload refused with an empty reserve", function()
		local m = machine()
		m:setInfiniteReserve(false)
		m:setReserve("Light", 0)
		m:setAmmo("Kestrel", 2)
		local okReload, why = m:reload(10)
		t.eq(okReload, false)
		t.eq(why, "no reserve")
	end)
	t.test("state machine: unequip puts the weapon away and equip brings it back", function()
		local m = machine()
		m:unequip()
		t.eq(m.weaponId, nil)
		t.eq(m.state, "Unequipped")
		t.ok(m:equip("Wisp", 20))
		t.eq(m.weaponId, "Wisp")
	end)
	t.test("state machine: unequip cancels a running reload", function()
		local m = machine()
		m:setAmmo("Kestrel", 3)
		t.ok(m:reload(10))
		m:unequip()
		t.eq(m.state, "Unequipped")
		m:update(100)
		t.eq(m:ammoOf("Kestrel"), 3)
	end)
	t.test("state machine: reload moves rounds from reserve to magazine", function()
		local m = machine()
		m:setInfiniteReserve(false)
		m:setReserve("Light", 8)
		m:setAmmo("Kestrel", 10)
		t.ok(m:reload(10))
		m:update(10 + 10)
		t.eq(m:ammoOf("Kestrel"), 18)
		t.eq(m:reserveOf("Light"), 0)
	end)

	-- ── LedgerSync (inventory <-> ammo ledger) ──────────────────────────────
	local Sync = shared("Loot.LedgerSync")
	local function session()
		local inv = Inv.new()
		local l = AmmoLedger.new(stats, {}, 0, 1)
		l.equipped = nil
		Inv.add(inv, { id = "Kestrel", count = 1, mag = 10 })
		Inv.add(inv, { id = "AmmoLight", count = 40 })
		Sync.push(inv, l, 0, 0)
		return inv, l
	end
	t.test("sync: push makes the ledger match the inventory", function()
		local inv, l = session()
		t.eq(l.infiniteReserve, false)
		t.eq(l.equipped, "Kestrel")
		t.eq(l.ammo.Kestrel, 10)
		t.eq(l:reserveOf("Light"), 40)
	end)
	t.test("sync: a reload spends reserve and pull writes it back to the inventory", function()
		local inv, l = session()
		t.ok(l:reload("Kestrel", 100, 0))
		Sync.pull(inv, l, 200)
		t.eq(inv.weapons[1].mag, Gun.Weapons.Kestrel.MagSize)
		t.eq(Inv.reserveOf(inv, "Light"), 40 - (Gun.Weapons.Kestrel.MagSize - 10))
	end)
	t.test("sync: firing lowers the stored magazine; a dropped weapon keeps it", function()
		local inv, l = session()
		t.ok(l:fire("Kestrel", 10))
		t.ok(l:fire("Kestrel", 10.2))
		Sync.pull(inv, l, 11)
		local dropped = Inv.dropWeapon(inv, 1)
		t.eq(dropped.mag, 8)
		Sync.push(inv, l, 11, 0)
		t.eq(l.equipped, nil)
		t.eq(l:equip("Kestrel", 12, 0), false) -- cannot equip what is not held
	end)
	t.test("sync: ammo picked up while a reload is running is neither lost nor doubled", function()
		local inv, l = session()
		t.ok(l:reload("Kestrel", 100, 0))
		-- pickup happens after MagIn but before anything settled the reload
		Sync.pull(inv, l, 200)
		Inv.add(inv, { id = "AmmoLight", count = 20 })
		Sync.push(inv, l, 200, 0)
		local spent = Gun.Weapons.Kestrel.MagSize - 10
		t.eq(l:reserveOf("Light"), 40 - spent + 20)
		t.eq(Inv.reserveOf(inv, "Light"), 40 - spent + 20)
	end)
	t.test("sync: dropping ammo shrinks the reserve the ledger can reload from", function()
		local inv, l = session()
		Inv.dropSlot(inv, 1, 40)
		Sync.push(inv, l, 0, 0)
		l.ammo.Kestrel = 3
		t.eq(l:reload("Kestrel", 1, 0), false)
	end)
	t.test("sync: weapon swap changes the equipped weapon and keeps magazines", function()
		local inv, l = session()
		Inv.add(inv, { id = "Wisp", count = 1, mag = 5 })
		Sync.push(inv, l, 1, 0)
		t.eq(l.ammo.Wisp, 5)
		Inv.equip(inv, 2)
		Sync.push(inv, l, 2, 0)
		t.eq(l.equipped, "Wisp")
		t.eq(l.ammo.Kestrel, 10)
	end)
	t.test("sync: the ledger can never hand out more ammo than the inventory holds", function()
		local rng = Random.new(31)
		local inv, l = session()
		local made = 40
		local fired = 0
		for step = 1, 600 do
			local now = step * 5
			local r = rng:NextInteger(1, 5)
			if r == 1 then
				local n = rng:NextInteger(1, 30)
				Sync.pull(inv, l, now)
				made += Inv.add(inv, { id = "AmmoLight", count = n }).taken
				Sync.push(inv, l, now, 0)
			elseif r == 2 then
				l:reload("Kestrel", now, 0)
			elseif r == 3 then
				if l:fire("Kestrel", now + 3) then
					fired += 1
				end
			elseif r == 4 then
				Sync.pull(inv, l, now + 4)
				local item = Inv.dropSlot(inv, 1, rng:NextInteger(1, 20))
				if item then
					made -= item.count
				end
				Sync.push(inv, l, now + 4, 0)
			else
				Sync.pull(inv, l, now + 4)
			end
			ok(inv)
		end
		Sync.pull(inv, l, 100000)
		local inMag = inv.weapons[1].mag
		-- rounds ever made = 10 at start + reserve added; they are either shot, in the mag or in reserve
		t.eq(inMag + Inv.reserveOf(inv, "Light") + fired, 10 + made)
	end)
end
