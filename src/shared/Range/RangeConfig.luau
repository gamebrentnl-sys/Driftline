--[[
	RangeConfig

	Tuning for the Proving Yard firing range (docs/specs/firing-range.md,
	section 8). Positions and distances live in RangeLayout, not here. Later
	build tasks (FR-B..FR-F) add their own tables to this module.
]]

local RangeConfig = {}

RangeConfig.Enabled = true

RangeConfig.Keys = {
	Console = Enum.KeyCode.K,
	ConsolePad = Enum.KeyCode.DPadLeft,
}

-- Range leader (shared settings): seconds outside the range before the lead moves on.
RangeConfig.Leader = { AwaySeconds = 20 }

-- Dynamic stats strip: fades after a quiet spell, resets on weapon change.
RangeConfig.Stats = { FadeAfter = 3, FadeTo = 0.4, ResetOnWeaponChange = true }

-- Remote limits (RemoteGuard token buckets: rate per second, burst).
RangeConfig.Limits = {
	Set = { rate = 8, burst = 12 },
	Action = { rate = 1, burst = 2 },
}

-- How often the server checks who is in the range (seconds).
RangeConfig.PresenceInterval = 0.5

-- Dummy behaviour (docs/specs/firing-range.md 7.1, section 8). Respawn and
-- regen times mirror GunplayConfig.Range.
RangeConfig.Dummies = {
	RespawnTime = 2,
	RegenDelay = 3,
	WalkSpeed = 12,
	RunSpeed = 20,
	LaneStrafeWidth = 10,
	RandomSegment = { Min = 0.45, Max = 1.3 },
	RandomPauseChance = 0.3,
	RandomPause = { Min = 0.3, Max = 0.8 },
	BarsShowSeconds = 4,
	BarsMaxDistance = 300,
	DownedTransparency = 0.75,
}

-- Shared dummy settings until FR-C adds the range console and leader.
-- Steel plates, silhouettes and rail carriages (client-only, spec 7.7).
RangeConfig.Targets = {
	SlowSpeed = 12, -- studs/s
	FastSpeed = 20,
	CarriageHalfTravel = 52, -- carriage centre stays within +-this of the rail middle
	CycleSeconds = 60, -- a carriage's motion repeats (and returns to x = 0) after about this long
	Segment = { Min = 0.45, Max = 1.3 }, -- seconds between reversals
	FlashSeconds = 0.25,
	ActiveDistance = 400, -- carriages only move while the player is this close
	HeadColor = Color3.fromRGB(255, 200, 60),
	BodyColor = Color3.fromRGB(230, 70, 60),
}

-- Armory: weapon racks, shelves and stands as real floor loot (spec 7.6).
RangeConfig.Armory = {
	StartKit = {}, -- you walk in empty-handed; pick up what you want
	RestockCheck = 1, -- seconds between restock passes
	RestockDelay = 1.5, -- a taken slot refills after this long
	DropDespawn = 30, -- weapons, armor and backpacks dropped in the range vanish after this long
	MaxFloorItems = 60, -- loose (non-slot) floor items in the range; the oldest go first
	LeaveGrace = 3, -- seconds outside the range before the inventory mode ends
	LooseCenter = Vector3.new(0, 3, -260), -- loose-item scan: the shed and the firing line
	LooseRadius = 130,
}

RangeConfig.DummyDefaults = {
	LaneMode = "Still", -- Still, Strafe, Random
	YardMode = "Strafe",
	StrafeSpeed = "Run", -- Walk, Run, Random
	Intervals = "Random", -- Fixed, Random
	Respawn = "On",
}

-- Pad behind the lobby spawn that teleports to the range entry.
RangeConfig.SpawnPad = {
	Position = Vector3.new(0, 0.2, -24),
	Entry = Vector3.new(0, 3, -206), -- faces -Z (downrange)
	Debounce = 1, -- seconds per player
	StreamTimeout = 3,
}

-- Studio only: spawn players at the range entry instead of the lobby spawn.
RangeConfig.StudioSpawnAttribute = "DriftlineRangeSpawn"

-- Shadow budget for the whole range (WorldKit.limitShadows cell size, studs).
RangeConfig.ShadowCell = 48

-- Part budget the builder reports against (spec 6.5).
RangeConfig.PartBudget = { Total = 2500, Structure = 1600, Detail = 700, Targets = 200 }

return RangeConfig
