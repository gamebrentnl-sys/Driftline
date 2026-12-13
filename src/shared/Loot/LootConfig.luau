--[[
	LootConfig

	Every number of the loot and inventory system (spec docs/specs/02-loot-inventory.md,
	section 7). No logic. Decisions marked "choice" were open in the spec and are
	written up in docs/LOOT.md.

	Reference shapes (Apex-style genre numbers): ammo stack per slot Light 60, Shell 20,
	Energy 54, Long 28; 10 base slots, backpacks to 12/14/16; heal use times 4 / 8 s,
	shield cell 2.5 s, battery 5 s.
]]

local LootConfig = {}

-- Master switch for loot in live matches. While false, matches keep the old behaviour
-- (full loadout, endless ammo, purple shield) and the loot system only runs in the
-- Studio test room (Workspace attribute DriftlineLootTest). Turned on when the UI exists.
LootConfig.EnabledInMatches = false

LootConfig.Inventory = {
	BaseSlots = 10,
	BackpackSlots = { 12, 14, 16 }, -- by backpack tier 1-3
	WeaponSlots = 2,
}

-- Items per inventory slot (ammo is slot-based on purpose: inventory pressure)
LootConfig.Stacks = {
	Light = 60,
	Heavy = 60,
	Energy = 54,
	Shell = 20,
	Long = 28,
	Patch = 4,
	FieldKit = 2,
	Cell = 4,
	Battery = 2,
}

-- Rounds in one floor ammo pickup
LootConfig.FloorAmmo = { Light = 20, Heavy = 20, Energy = 18, Shell = 10, Long = 14 }

-- A weapon picked fresh off the ground (no remembered magazine) comes with a full
-- magazine and this many extra magazines of its ammo type in the reserve (choice).
LootConfig.WeaponComesWithMags = 2

LootConfig.Use = {
	Patch = { Heal = 25, Time = 4 },
	FieldKit = { HealFull = true, Time = 8 },
	Cell = { Shield = 25, Time = 2.5 },
	Battery = { ShieldFull = true, Time = 5 },
	MoveSpeedMultiplier = 0.7, -- while using an item (via MovementModifiers)
}

LootConfig.Armor = {
	-- choice: swapping armor in a fight never fully heals you
	PickupFillsShield = false,
	DroppedKeepsDamage = true,
	SwapHoldSeconds = 0.4, -- hold the key to swap for equal/lower armor
}

LootConfig.Pickup = {
	MaxDistance = 10, -- server check, studs
	ScanDistance = 12, -- client prompt candidate range
	CooldownSeconds = 0.12,
	NearRadius = 40, -- studs: the server tells each player about items this close
	NearListSize = 30,
	NearListHz = 2,
}

-- Zone tiers. Category = chance weights of what a loot point holds (spec 6.3).
-- Rarity = weights for rarity 1-4. Items = how many items a point holds (min, max).
-- SquareStudsPerItem is the density target used by the procedural spot generator.
LootConfig.Zones = {
	Low = {
		Category = { Weapon = 18, Ammo = 32, Heal = 20, Shield = 16, Armor = 8, Backpack = 4, Other = 2 },
		Rarity = { 80, 17, 3, 0 },
		Items = { 1, 2 },
		SquareStudsPerItem = 900,
	},
	Mid = {
		Category = { Weapon = 20, Ammo = 30, Heal = 18, Shield = 14, Armor = 10, Backpack = 5, Other = 3 },
		Rarity = { 55, 30, 13, 2 },
		Items = { 1, 3 },
		SquareStudsPerItem = 450,
	},
	High = {
		Category = { Weapon = 22, Ammo = 26, Heal = 16, Shield = 14, Armor = 13, Backpack = 6, Other = 3 },
		Rarity = { 30, 35, 27, 8 },
		Items = { 2, 3 },
		SquareStudsPerItem = 250,
	},
	-- One random zone per match gets High tables plus bonus rolls.
	HotZone = { Enabled = true, BonusRolls = 2 },
}

-- Where loot goes when the map has no hand-placed spots (CollectionService tag DriftlineLootSpot).
-- Areas are the DriftlinePoi folders of the arena; tiers by area name (default Mid).
LootConfig.Spawn = {
	PoiRadius = 140, -- studs around the area origin that get procedural spots
	PoiTiers = {
		["Tidewall"] = "High",
		["Glasshouse"] = "High",
		["Old Observatory"] = "High",
		["Saltworks"] = "Mid",
		["Cinder Yard"] = "Mid",
		["Pumpline"] = "Mid",
		["Relay Ridge"] = "Low",
	},
	DefaultTier = "Mid",
	WildernessPoints = 100, -- sparse Low-tier points over the rest of the arena
	SpotSpread = 1.6, -- items at one point sit this far apart (studs)
	RayHeight = 300, -- ground search starts this high above the arena centre
	RayDepth = 500,
}

LootConfig.Beams = { MinRarity = 3, Distance = 120, Height = 28 } -- Epic and up

LootConfig.Budget = { MaxFloorParts = 1500, SpawnBatch = 60 }

LootConfig.DeathBox = { LifetimeSeconds = 300, MaxEntries = 32 }

-- What a player holds when a match starts. Training/lobby/Studio keep GunplayConfig.Loadout.
LootConfig.StartingKit = { Match = {}, Training = "Loadout" }

LootConfig.SnapshotResyncSeconds = 3
LootConfig.DiffCoalesceSeconds = 0.1

return LootConfig
