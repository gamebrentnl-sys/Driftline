-- Proving Yard firing range: layout geometry, forbidden-area overlaps, config.
return function(t, place)
	local function shared(name)
		return place.require(place.find("ReplicatedStorage.Shared." .. name))
	end
	local RangeLayout = shared("Range.RangeLayout")
	local RangeConfig = shared("Range.RangeConfig")
	local GunplayConfig = shared("Gunplay.GunplayConfig")
	local LightingZones = shared("Graphics.LightingZones")
	local L = RangeLayout

	local function near(a: number, b: number, eps: number?): boolean
		return math.abs(a - b) <= (eps or 1e-6)
	end

	t.test("range layout: metre equals the gunplay metre", function()
		t.ok(near(L.Meter, GunplayConfig.Units.Meter, 1e-9))
	end)

	t.test("range layout: distances measure from the firing line along -Z", function()
		t.ok(near(L.zAt(0), L.FiringZ))
		t.ok(near(L.zAt(100), L.FiringZ - 100 * L.Meter))
		t.ok(near(L.zAt(25), -240 - 75.7, 0.1)) -- spec table: 25 m = 75.7 studs
		t.ok(near(L.zAt(300), -240 - 908.4, 0.2))
	end)

	t.test("range layout: no zone overlaps a forbidden area", function()
		for zoneName, zone in L.Zones do
			for forbiddenName, forbidden in L.ForbiddenAreas do
				t.ok(
					not L.boxesOverlap(zone, forbidden),
					string.format("zone %s overlaps %s", zoneName, forbiddenName)
				)
			end
		end
		t.ok(not L.boxesOverlap(L.Bounds, L.ForbiddenAreas.Lookdev))
	end)

	t.test("range layout: every zone sits inside the range bounds or the approach road", function()
		for zoneName, zone in L.Zones do
			local inside = zone.minX >= L.Bounds.minX
				and zone.maxX <= L.Bounds.maxX
				and zone.minZ >= L.Bounds.minZ
				and zone.maxZ <= L.Bounds.maxZ
			t.ok(inside or zoneName == "Approach", zoneName .. " leaves the bounds")
		end
	end)

	t.test("range layout: lane dummies stand on the lanes, one per distance", function()
		local seen = {}
		for _, d in L.LaneDummies do
			t.ok(L.contains(L.Zones.Lanes, d.x, L.zAt(d.meters)), "lane dummy outside lanes")
			t.ok(not seen[d.meters], "duplicate distance")
			seen[d.meters] = true
		end
		t.eq(#L.LaneDummies, #GunplayConfig.Range.DummyDistancesMeters)
		for i, d in L.LaneDummies do
			t.eq(d.meters, GunplayConfig.Range.DummyDistancesMeters[i])
			t.eq(d.tier, GunplayConfig.Range.DummyShieldTiers[i])
		end
	end)

	t.test("range layout: yard pens match the old moving dummies and fit the yard", function()
		local old = { [GunplayConfig.Range.StrafeDummyDistanceMeters] = true }
		for _, spec in GunplayConfig.Range.MovingDummies do
			old[spec.Meters] = true
		end
		for _, pen in L.YardPens do
			t.ok(old[pen.meters], "pen without a matching moving dummy")
			local c = L.yardPenPosition(pen)
			t.ok(
				c.X - pen.width / 2 - 1 >= L.Zones.Yard.minX and c.X + pen.width / 2 + 1 <= L.Zones.Yard.maxX
			)
			t.ok(L.contains(L.Zones.Yard, c.X, c.Z))
		end
	end)

	t.test("range layout: towers, pit and player tower sit in the tower zone", function()
		for _, tower in L.Towers do
			t.ok(L.contains(L.Zones.Towers, tower.x, L.zAt(tower.meters)))
		end
		local pt = L.PlayerTower
		t.ok(L.contains(L.Zones.Towers, pt.x, pt.z))
		t.ok(L.contains(L.Zones.Towers, L.Pit.x, L.zAt(L.Pit.meters)))
		-- The tower ramp (36 long, from the +Z side) stays in the zone and under 35 degrees.
		local rise = pt.top - L.SlabTop
		t.ok(math.deg(math.atan2(rise, 36)) <= 35)
		t.ok(pt.z + 6 + 36 <= L.Zones.Towers.maxZ)
	end)

	t.test("range layout: plates, rails and gantries are inside the lanes", function()
		for _, meters in L.PlateMeters do
			for _, x in L.PlateX do
				t.ok(L.contains(L.Zones.Lanes, x, L.zAt(meters)))
			end
		end
		for _, meters in L.RailMeters do
			t.ok(L.contains(L.Zones.Lanes, 0, L.zAt(meters)))
			t.ok(L.RailHalfWidth <= L.Zones.Lanes.maxX)
		end
		for _, meters in L.GantryMeters do
			t.ok(L.contains(L.Zones.Lanes, 0, L.zAt(meters)))
		end
		for _, meters in L.RailMeters do
			for _, g in L.GantryMeters do
				t.ok(meters ~= g, "rail and gantry on the same line")
			end
		end
	end)

	t.test("range layout: long field berms are inside the long field", function()
		for _, berm in L.Berms do
			t.ok(L.contains(L.Zones.LongField, 0, berm.z))
			t.ok(near(berm.z, L.zAt(berm.meters), 0.5))
		end
	end)

	t.test("range layout: shed walkway is clear of racks, shelves and stands", function()
		local a = L.Armory
		t.ok(a.Walkway.minZ > a.FrontZ and a.Walkway.maxZ < a.BackZ)
		t.ok(a.ShelfZ > a.Walkway.maxZ - 0.01 or a.ShelfZ < a.BackZ)
		t.ok(a.ShelfZ <= a.BackZ and a.ShelfZ >= a.BackZ - 3)
		t.ok(a.ArmorStandZ <= a.BackZ and a.ArmorStandZ >= a.BackZ - 4)
		for _, rack in a.Racks do
			t.ok(rack.x - rack.width / 2 >= -56 and rack.x + rack.width / 2 <= 56)
		end
		t.ok(a.GearShelfX[2] + a.GearShelfWidth <= a.ArmorStandX[1])
	end)

	t.test("range layout: entry point is in the shed, facing downrange", function()
		local entry = L.Entry
		t.ok(L.contains(L.Zones.Armory, entry.X, entry.Z) or entry.Z <= L.Zones.Armory.maxZ)
		t.ok(near(entry.X, RangeConfig.SpawnPad.Entry.X) and near(entry.Z, RangeConfig.SpawnPad.Entry.Z))
		t.ok(L.inBounds(entry.X, entry.Z))
	end)

	t.test("range layout: the pad sits between the two lobby pads", function()
		local pad = RangeConfig.SpawnPad.Position
		t.ok(pad.X > -18 and pad.X < 18)
		t.ok(near(pad.Z, -24))
	end)

	t.test("range config: Shed lighting profile exists and follows the spec", function()
		local shed = LightingZones.Profiles.Shed
		t.ok(shed ~= nil)
		t.ok(near(shed.ExposureOffset, 0.15))
		t.ok(near(shed.EnvironmentDiffuseScale, 0.55))
		t.ok(near(shed.Contrast, 0.12))
		t.eq(shed.PrioritizeLightingQuality, false)
	end)

	t.test("range config: Proving Yard is on by default", function()
		t.eq(GunplayConfig.Range.UseProvingYard, true)
		t.ok(RangeConfig.PartBudget.Total <= 2500)
	end)
end
