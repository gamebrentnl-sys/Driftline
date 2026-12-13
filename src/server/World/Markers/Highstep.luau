--[[
	Marker plan for Highstep (Medium, Mid loot). Counts come from MarkerPlan (full-map 7.1); zones
	are generated from the house rows in World/Highstep.luau (pad frame, y above the pad). Spread:
	60% inside the closed units of the rows, the shop and the clinic; 25% in the streets and the
	plaza; 15% on the roofs and the tower gallery.
]]

local Highstep = require(script.Parent.Parent.Highstep)

local zones = {}
local bins = {}
for _, row in Highstep.Rows do
	local ter = Highstep.Terraces[row.t]
	local x0 = ter.west + 3
	local z = row.z0 + 21
	-- Closed unit: ground and first floor. Street verge in front. Roof over the closed unit.
	table.insert(zones, { group = "indoor", x0 = x0 + 6, x1 = x0 + 21, z0 = z - 3, z1 = z + 3, y = ter.y })
	table.insert(
		zones,
		{ group = "indoor", x0 = x0 + 6, x1 = x0 + 21, z0 = z - 3, z1 = z + 3, y = ter.y + 12 }
	)
	table.insert(zones, { group = "yard", x0 = x0 + 30, x1 = x0 + 40, z0 = z - 5, z1 = z + 5, y = ter.y })
	table.insert(zones, { group = "high", x0 = x0 + 6, x1 = x0 + 21, z0 = z - 4, z1 = z + 4, y = ter.y + 24 })
	if #bins < 4 then
		table.insert(bins, { x0 + 1.6, ter.y, z, -math.pi / 2 })
	end
end
-- Shop and clinic (T3), the plaza and the gallery.
for _, z in { -20, 20 } do
	table.insert(zones, { group = "indoor", x0 = -12, x1 = 4, z0 = z - 6, z1 = z + 6, y = 36 })
	table.insert(zones, { group = "indoor", x0 = -12, x1 = 4, z0 = z - 6, z1 = z + 6, y = 48 })
end
table.insert(zones, { group = "yard", x0 = -135, x1 = -115, z0 = 20, z1 = 34, y = 72 })
table.insert(zones, { group = "yard", x0 = -118, x1 = -108, z0 = -48, z1 = -38, y = 72 })
table.insert(zones, { group = "high", x0 = -124, x1 = -96, z0 = 50, z1 = 54, y = 100 })
table.insert(bins, { 8.4, 36, -20, math.pi / 2 })

return {
	name = "Highstep",
	floorZones = zones,
	bins = bins,
	racks = { { 4, 36, 20 } }, -- clinic ground floor
	beacon = { 20, 36.5, 40 }, -- T3 street
	survey = { 0, 60.5, -20 }, -- corner shop roof (36 + 24 + 0.5)
}
