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
