--[[
	RangeLayout

	Every coordinate of the Proving Yard firing range, in one pure module so
	the builder, the dummies, the targets and the tests all read the same
	numbers (docs/specs/firing-range.md, section 6.1). No engine calls.

	The range sits behind the lobby spawn; downrange is -Z. The firing line F
	is at z = -240 and every distance is measured from it along -Z. One
	metre is the gunplay metre (3.028 studs), so bullet drop and damage
	falloff match the distance signs.
]]

local RangeLayout = {}

-- Same value as GunplayConfig.Units.Meter (39.37 * 20 / 260). A Lune test
-- keeps them equal; this module stays free of other requires.
RangeLayout.Meter = 39.37 * 20 / 260
local METER = RangeLayout.Meter

RangeLayout.FiringZ = -240
RangeLayout.GroundY = 0

export type Box = { minX: number, maxX: number, minZ: number, maxZ: number }

local function box(minX: number, maxX: number, minZ: number, maxZ: number): Box
	return { minX = minX, maxX = maxX, minZ = minZ, maxZ = maxZ }
end

-- World z of a target `meters` downrange of the firing line.
function RangeLayout.zAt(meters: number): number
	return RangeLayout.FiringZ - meters * METER
end

-- Whole range, including perimeter and backstop (used for range mode, later).
RangeLayout.Bounds = box(-170, 170, -1200, -200)

-- Entry point (world) and the road from the lobby pad.
RangeLayout.Entry = Vector3.new(0, 3, -206)
RangeLayout.GateZ = -196

RangeLayout.Zones = {
	Approach = box(-14, 14, -200, -32),
	Armory = box(-56, 56, -240, -200),
	FiringLine = box(-60, 60, -244, -236),
	Lanes = box(-60, 60, -846, -240),
	LongField = box(-90, 90, -1160, -846),
	Yard = box(66, 126, -440, -244),
	Towers = box(-126, -66, -560, -200),
	PerimeterWest = box(-170, -130, -1200, -200),
	PerimeterEast = box(130, 170, -1200, -200),
	Backstop = box(-170, 170, -1200, -1160),
} :: { [string]: Box }

-- Areas of the shared place the range must never overlap (ARCHITECTURE.md,
-- "World layout"). The greybox course south of z = -30 is deliberately not
-- listed: it only lies south of the range.
RangeLayout.ForbiddenAreas = {
	Lookdev = box(135, 245, -140, -80),
	AbilityTestRange = box(-330, -70, -200, 0),
	PadToMapSlice = box(12, 24, -30, -18),
	PadToCoilStation = box(-24, -12, -30, -18),
	CoilStation = box(-1560, -1440, 140, 260),
	Hangar = box(-6700, -5300, -6700, -5300),
	MapSlice = box(1800, 3400, -500, 1100),
	LootTestRoom = box(-3260, -3140, -460, -340),
	Arena = box(-2200, 2200, 6800, 11200),
} :: { [string]: Box }

function RangeLayout.boxesOverlap(a: Box, b: Box): boolean
	return a.minX < b.maxX and a.maxX > b.minX and a.minZ < b.maxZ and a.maxZ > b.minZ
end

function RangeLayout.contains(b: Box, x: number, z: number): boolean
	return x >= b.minX and x <= b.maxX and z >= b.minZ and z <= b.maxZ
end

function RangeLayout.inBounds(x: number, z: number): boolean
	return RangeLayout.contains(RangeLayout.Bounds, x, z)
end

-- Six firing bays, 20 wide, centres along X.
RangeLayout.Bays = { -50, -30, -10, 10, 30, 50 }
RangeLayout.BayWidth = 20

-- Dummy pads stand 0.2 above the slab (slab top 0.05).
RangeLayout.SlabTop = 0.05
RangeLayout.PadTop = 0.25

-- Lane dummies: metres from F, x, and the default shield tier.
RangeLayout.LaneDummies = {
	{ meters = 10, x = -30, tier = 0 },
	{ meters = 25, x = -10, tier = 1 },
	{ meters = 50, x = 10, tier = 2 },
	{ meters = 75, x = 30, tier = 3 },
	{ meters = 100, x = 0, tier = 5 },
}
-- Sandbag rows in front of these lane dummies (knee height, peek practice).
RangeLayout.SandbagMeters = { [75] = true, [100] = true }

-- World position a lane dummy stands on.
function RangeLayout.laneDummyPosition(entry: { meters: number, x: number }): Vector3
	return Vector3.new(entry.x, RangeLayout.PadTop, RangeLayout.zAt(entry.meters))
end

-- World position a tower dummy stands on (the deck top) and the pit dummy on the pit floor.
function RangeLayout.towerDummyPosition(tower: { meters: number, x: number, top: number }): Vector3
	return Vector3.new(tower.x, tower.top, RangeLayout.zAt(tower.meters))
end

function RangeLayout.pitDummyPosition(): Vector3
	local pit = RangeLayout.Pit
	return Vector3.new(pit.dummyX, -pit.depth, RangeLayout.zAt(pit.meters))
end

-- World position of a yard pen's centre (dummy strafes along X around it).
function RangeLayout.yardPenPosition(pen: { meters: number, x: number }): Vector3
	return Vector3.new(pen.x, RangeLayout.PadTop, RangeLayout.zAt(pen.meters))
end

-- Distance gantries across the lanes.
RangeLayout.GantryMeters = { 25, 50, 100, 150, 200 }
RangeLayout.GantryColumnX = 62
RangeLayout.GantryHeight = 18

-- Steel plate stands in bays 1 and 6.
RangeLayout.PlateMeters = { 25, 50, 100, 150, 200 }
RangeLayout.PlateX = { -50, 50 }

-- Carriage rails across the lanes (targets are filled in by FR-E).
RangeLayout.RailMeters = { 20, 40, 80 }
RangeLayout.RailHalfWidth = 58

-- Tracking yard pens: centre x, metres, fence width, default tier.
RangeLayout.YardPens = {
	{ meters = 15, x = 96, width = 18, tier = 1 },
	{ meters = 30, x = 96, width = 30, tier = 3 },
	{ meters = 60, x = 96, width = 36, tier = 2 },
}

-- Height towers (scaffold with a dummy on top) and the low pit.
RangeLayout.Towers = {
	{ meters = 25, x = -96, top = 12, tier = 1, strafeWidth = 3 },
	{ meters = 50, x = -96, top = 24, tier = 2, strafeWidth = 3 },
	{ meters = 100, x = -96, top = 36, tier = 3, strafeWidth = 3 },
}
RangeLayout.PlayerTower = { x = -96, z = -246, top = 24 }
RangeLayout.Pit = { meters = 30, x = -96, size = 14, depth = 8, dummyX = -92, tier = 2, strafeWidth = 6 }

-- Long field berm platforms: z, half width of the platform, top y.
RangeLayout.Berms = {
	{ meters = 250, z = -997, halfWidth = 40, top = 10 },
	{ meters = 300, z = -1148.5, halfWidth = 50, top = 20 },
}

-- Armory shed (spec 6.2). Local frame origin (0, 0, -220); roof underside y 16.
RangeLayout.Armory = {
	CenterZ = -220,
	BackZ = -200,
	FrontZ = -240,
	Height = 16,
	EntranceHalfWidth = 9,
	Racks = {
		{ id = "Light", x = -43, z = -202, width = 14, label = "LIGHT", stocked = true },
		{ id = "Shell", x = -30, z = -202, width = 8, label = "SHELL", stocked = true },
		{ id = "Heavy", x = -22, z = -202, width = 4, label = "HEAVY" },
		{ id = "Energy", x = -18, z = -202, width = 4, label = "ENERGY" },
		{ id = "Long", x = -14, z = -202, width = 4, label = "LONG" },
	},
	-- Shelf and rack tops: items sit 0.3 above this (chest height, y 3.6).
	ShelfTopY = 3.3,
	ShelfZ = -202.4, -- z of the items on racks and shelves
	GearShelfX = { 12, 21 }, -- start x of the two 9-wide gear shelves
	GearShelfWidth = 9,
	GearShelfZ = -202,
	ArmorStandX = { 32, 52 },
	ArmorStandZ = -203,
	RangeConsole = Vector3.new(-55, 0, -214),
	LegendConsole = Vector3.new(-55, 0, -228),
	BenchConsole = Vector3.new(55, 0, -214),
	StatsBoard = Vector3.new(55, 0, -228),
	Walkway = box(-56, 56, -238, -206),
}

-- Zone of the shed for the `Shed` lighting profile (center, size).
RangeLayout.ShedZone = {
	center = Vector3.new(0, 8, -218),
	size = Vector3.new(112, 16, 36),
}

-- Floodmasts along the lanes: every 120 studs from z = -260, at x = +-64.
RangeLayout.MastX = 64
RangeLayout.MastStart = -260
RangeLayout.MastStep = 120

RangeLayout.Perimeter = {
	InnerX = 130,
	OuterX = 170,
	BermHeight = 24,
	BermAngle = 52, -- degrees, steeper than the movement controller's slope limit
	BackstopHeight = 60,
}

-- Sign texts (original wording only).
RangeLayout.Signs = {
	Gate = "PROVING YARD",
	Directorate = "DIRECTORATE PROVING YARD 4",
	Live = "LIVE FIRE - LANES 1-6",
	Safety = "EYES AND EARS",
}

return RangeLayout
