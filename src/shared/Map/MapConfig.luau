--[[
	MapConfig

	Every tunable number for the full battle royale map (the "Sallow Coast")
	that the terrain, the roads and the checks read. The layout itself (where
	things are) lives in MapLayout; this file only holds the knobs.

	Change a value, save, press Play again. Units are studs unless noted.
	Spec: docs/specs/full-map.md (section 13) and docs/specs/map/p0a-foundation.md.
]]

local MapConfig = {}

-- ─── Terrain writing ────────────────────────────────────────────────────────
MapConfig.Voxel = 4 -- studs per terrain voxel (Roblox smooth terrain grid)
MapConfig.ChunkColumns = 64 -- columns per WriteVoxels call, per axis
MapConfig.SkirtStuds = 300 -- terrain written beyond the playable square on every side
MapConfig.TerrainBudgetSeconds = 30 -- print a warning above this
MapConfig.BakeThresholdSeconds = 45 -- above this, use the baked-terrain fallback (docs/MAP.md)
MapConfig.DeepFill = 12 -- studs of solid ground written under the lowest point of a chunk
MapConfig.SurfaceDepth = 8 -- studs below the surface that carry the surface material

-- ─── Water ──────────────────────────────────────────────────────────────────
-- Playable water must stay shallow: deeper water makes a Humanoid switch to
-- Swimming, which the custom movement controller does not handle.
MapConfig.WaterLevel = { River = -4, Canal = -6, Inlet = -3, Basin = -3 }
MapConfig.BedLevel = { River = -6.5, Canal = -8.5, Inlet = -5.5, Basin = -5.5 }
MapConfig.MaxWaterDepth = 2.5
MapConfig.WadingSpeedScale = 0.95 -- hook for the movement thread (open item O-3)
MapConfig.River = { Width = 50, GorgeWidth = 40, LowerWidth = 60, BankAngle = 35 }
MapConfig.Canal = { Width = 36, WallTop = 1.5, RampWidth = 12, RampAngle = 30 }
MapConfig.Inlet = { SoftEdge = 40 }
MapConfig.WaterAppearance = {
	Color = Color3.fromRGB(52, 84, 92),
	Transparency = 0.55,
	Reflectance = 0.25,
	WaveSize = 0.06,
	WaveSpeed = 6,
}

-- ─── Pads under locations and camps ─────────────────────────────────────────
MapConfig.PadFlatShare = 0.8 -- flat inside this share of the radius
MapConfig.PadBlendShare = 1.3 -- blended out to this share of the radius

-- ─── Boundary landforms ─────────────────────────────────────────────────────
MapConfig.BoundaryCliffAngle = 52 -- degrees; steeper than the 45.6 degree walk limit
MapConfig.BoundaryFootAngle = 35
MapConfig.BoundaryFootHeight = 120
MapConfig.BoundaryCap = 400

-- ─── Noise ──────────────────────────────────────────────────────────────────
MapConfig.Seed = 1207
MapConfig.SeedOffset = 1207.37 -- added to noise inputs so the pattern is not mirrored at 0
MapConfig.BaseRoll = { LargeScale = 380, LargeAmp = 4, SmallScale = 120, SmallAmp = 2 }

-- ─── Rock outcrops (free cover, no parts) ───────────────────────────────────
MapConfig.Outcrops = {
	Cell = 78, -- jittered grid cell size (spec says 90; tightened to reach the 900-1,400 target)
	Jitter = 26,
	KeepShare = 0.55,
	MinRadius = 8,
	MaxRadius = 14,
	MinHeight = 5,
	MaxHeight = 9,
	MaxSlope = 25, -- degrees; none on steeper ground
	RoadClearance = 15,
}

-- ─── Roads ──────────────────────────────────────────────────────────────────
MapConfig.Road = {
	Width = 20,
	SampleStep = 10, -- studs between pre-road height samples
	SmoothWindow = 120, -- moving average length
	Shoulder = 6, -- blend width beyond the road edge
	WaterClearance = 10, -- roads stop this far before water (the bridge deck is a Part)
	MaxGradeDegrees = 15, -- checked by the Lune tests
}

-- ─── Playable limits ────────────────────────────────────────────────────────
MapConfig.WalkableSlope = 45.6 -- matches MovementConfig
MapConfig.Bridge = { DeckThickness = 2, RailHeight = 3.5, PierSpacing = 30 }

-- ─── Ring and out of bounds ─────────────────────────────────────────────────
MapConfig.EndZoneMinPlayableShare = 0.6 -- every ring keeps at least this share of playable ground
MapConfig.OOB = { Countdown = 15, CeilingY = 260, CheckInterval = 0.5 }

-- Streaming radius is set in default.project.json; kept here for documentation.
MapConfig.Streaming = { TargetRadius = 1024, MinRadius = 64 }

return MapConfig
