--[[
	Marker plan for Basalt Cut (Major, High loot). Counts come from MarkerPlan (full-map 7.1);
	positions are hand-picked walkable zones in the pad frame (origin = pit centre at rim level,
	y above that). Rim buildings sit on a ring at radius 244 in frames rotated to face out of
	the pit, so their zones are small squares around the ring points. Spread: 60% inside
	buildings and the tower, 25% on the pit floor and benches, 15% at the high point and routes.
]]

-- Pad point for a ring frame at `degrees` (frame x tangent, frame z out of the pit).
local function ring(degrees: number, fx: number, fz: number): (number, number)
	local a = math.rad(degrees)
	local yaw = math.pi / 2 - a
	return 244 * math.cos(a) + fx * math.cos(yaw) + fz * math.sin(yaw),
		244 * math.sin(a) - fx * math.sin(yaw) + fz * math.cos(yaw)
end

local function square(group: string, degrees: number, fx: number, fz: number, y: number, half: number)
	local x, z = ring(degrees, fx, fz)
	return { group = group, x0 = x - half, x1 = x + half, z0 = z - half, z1 = z + half, y = y }
end

local zones = {}
-- Crusher tower floors (east half of every floor).
for floor = 0, 9 do
	table.insert(zones, { group = "indoor", x0 = 24, x1 = 33, z0 = 38, z1 = 62, y = -60 + floor * 10 })
end
-- Crusher house, office, workshop, weighbridge hut, magazine.
table.insert(zones, { group = "indoor", x0 = 40, x1 = 46, z0 = 43, z1 = 58, y = 0 })
table.insert(zones, { group = "indoor", x0 = 47, x1 = 58, z0 = 54, z1 = 58, y = 0 })
table.insert(zones, square("indoor", 50, 4, -3, 0, 2.6))
table.insert(zones, square("indoor", 50, -4, 4, 8, 2.6))
table.insert(zones, square("indoor", 125, -8, 1, 0, 2.8))
table.insert(zones, square("indoor", 125, 8, 1, 0, 2.8))
table.insert(zones, square("indoor", 20, 0, 0, 0, 1.4))
table.insert(zones, square("indoor", 160, 0, 5, -8, 1.4))
-- Pit floor and benches (rings are flat, so rectangles on them are flat).
for _, r in { { -30, -18, -22, -10 }, { 60, 72, -66, -54 }, { -30, -18, 60, 72 }, { 90, 100, 20, 30 } } do
	table.insert(zones, { group = "yard", x0 = r[1], x1 = r[2], z0 = r[3], z1 = r[4], y = -60 })
end
for _, b in { { 125, 143, -45 }, { 162, 180, -30 }, { 199, 216, -15 } } do
	table.insert(zones, { group = "yard", x0 = b[1], x1 = b[2], z0 = -4, z1 = 4, y = b[3] })
	table.insert(zones, { group = "yard", x0 = -4, x1 = 4, z0 = b[1], z1 = b[2], y = b[3] })
end
table.insert(zones, { group = "yard", x0 = 236, x1 = 252, z0 = -4, z1 = 4, y = 0 })
-- High point and routes: roof deck, deck catwalk, conveyor foot, office roof.
table.insert(zones, { group = "high", x0 = 22, x1 = 34, z0 = 40, z1 = 62, y = 40 })
table.insert(zones, { group = "high", x0 = 40, x1 = 56, z0 = 46, z1 = 54, y = -30 })
table.insert(zones, { group = "high", x0 = -3, x1 = 3, z0 = 247, z1 = 253, y = 15 })
table.insert(zones, square("high", 50, 4, -3, 16, 2.6))

local rackX, rackZ = ring(50, 6, 4)
local beaconX, beaconZ = ring(50, 15, 0)
local consoleX, consoleZ = ring(50, -5, 4.5)
local surveyX, surveyZ = ring(20, 0, 0)
local vaultX, vaultZ = ring(160, 0, 10.5)
local binA = { ring(125, -11, 6) }
local binB = { ring(50, 9, 5) }

return {
	name = "Basalt Cut",
	floorZones = zones,
	bins = {
		{ 33.4, -50, 56, -math.pi / 2 },
		{ 33.4, -20, 44, -math.pi / 2 },
		{ 33.4, 10, 56, -math.pi / 2 },
		{ 59.2, 0, 56, -math.pi / 2 },
		{ binA[1], 0, binA[2], 0 },
		{ binB[1], 8, binB[2], 0 },
		{ 40, -60, 40, 0 },
		{ 30, 0, 61.5, 0 },
	},
	-- Racks: the crusher house and the site office.
	racks = {
		{ 41, 0, 56 },
		{ rackX, 8, rackZ },
	},
	vault = { vaultX, -7.2, vaultZ },
	beacon = { beaconX, 0.5, beaconZ }, -- rim, east of the site office
	console = { consoleX, 0.5, consoleZ }, -- site office
	survey = { surveyX, 0.5, surveyZ }, -- weighbridge hut
}
