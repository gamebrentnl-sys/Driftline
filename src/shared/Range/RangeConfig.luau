--[[
	RangeConfig

	Tuning for the Proving Yard firing range (docs/specs/firing-range.md,
	section 8). Positions and distances live in RangeLayout, not here. Later
	build tasks (FR-B..FR-F) add their own tables to this module.
]]

local RangeConfig = {}

RangeConfig.Enabled = true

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
