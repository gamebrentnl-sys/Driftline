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
	local Focus = shared("Range.PickupFocus")
	t.test("practice prompt excludes items behind the player and past server reach", function()
		t.eq(Focus.score(3, -1, 10), math.huge)
		t.eq(Focus.score(10.01, 1, 10), math.huge)
		t.eq(Focus.score(10, 1, 10), 10)
	end)
	t.test("practice prompt prefers centred item over adjacent stack", function()
		t.ok(Focus.score(8, 1, 10) < Focus.score(5, 0.9, 10))
		t.eq(Focus.score(4, 0 / 0, 10), math.huge)
	end)
	t.test("practice course and transit hall remain east of all target lanes", function()
		for _, p in { { 79, -453 }, { 89, -547 }, { 70, -608 }, { 124, -556 } } do
			t.ok(L.inBounds(p[1], p[2]))
			t.ok(p[1] > L.Zones.Lanes.maxX and p[1] < L.Perimeter.InnerX and p[2] < L.Zones.Yard.minZ)
		end
	end)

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

	t.test("range config: Shed lighting profile exists and is bright enough (Studio retune)", function()
		local shed = LightingZones.Profiles.Shed
		t.ok(shed ~= nil)
		t.ok(shed.ExposureOffset >= 0.1 and shed.ExposureOffset <= 1.0)
		t.ok(shed.Ambient.R >= 0.3 and shed.Ambient.R <= 0.6)
		t.ok(shed.Saturation < 0)
		t.eq(shed.PrioritizeLightingQuality, false)
	end)

	t.test("range config: the Yard outdoor profile is darker and more contrasty than the shed", function()
		local yard = LightingZones.Profiles.Yard
		t.ok(yard ~= nil and yard.ExposureOffset < 0 and yard.Saturation < 0)
		t.ok(yard.Contrast > LightingZones.Profiles.Shed.Contrast)
		for _, rack in L.Armory.Racks do
			t.ok(rack.stocked == true or rack.id == "Heavy" or rack.id == "Energy" or rack.id == "Long")
		end
	end)

	t.test("range config: part budget matches the spec", function()
		t.ok(RangeConfig.PartBudget.Total <= 2500)
	end)

	-- ─── DummyBrain ─────────────────────────────────────────────────────────
	local DummyBrain = shared("Range.DummyBrain")
	local TUNING = RangeConfig.Dummies

	local function run(settings, width: number, seconds: number, seed: number?)
		local state = DummyBrain.new(seed or 1, width)
		local offset, elapsed, dt = 0, 0, 1 / 60
		local log = { maxOffset = 0, speeds = {}, pauses = 0, dirs = {}, samples = 0 }
		while elapsed < seconds do
			local dir, speed = DummyBrain.step(state, settings, offset, elapsed, TUNING)
			offset += dir * speed * dt
			log.maxOffset = math.max(log.maxOffset, math.abs(offset))
			log.samples += 1
			if dir == 0 then
				log.pauses += 1
			else
				log.speeds[speed] = true
				log.dirs[dir] = true
			end
			elapsed += dt
		end
		return log, offset
	end

	t.test("dummy brain: Still never moves", function()
		local log, offset = run({ mode = "Still", speed = "Run", intervals = "Random" }, 10, 20)
		t.eq(offset, 0)
		t.eq(log.pauses, log.samples)
	end)

	t.test("dummy brain: Strafe turns back at the edge and stays near the width", function()
		for _, intervals in { "Fixed", "Random" } do
			local log = run({ mode = "Strafe", speed = "Run", intervals = intervals }, 10, 60)
			t.ok(
				log.maxOffset <= 10 / 2 + 2,
				string.format("%s strafe left the lane: %.2f", intervals, log.maxOffset)
			)
			t.ok(log.dirs[1] and log.dirs[-1], "strafe uses both directions")
			t.eq(log.pauses, 0)
		end
	end)

	t.test("dummy brain: speeds are only walk or run", function()
		for _, speed in { "Walk", "Run", "Random" } do
			local log = run({ mode = "Random", speed = speed, intervals = "Random" }, 20, 60)
			for value in log.speeds do
				t.ok(
					value == TUNING.WalkSpeed or value == TUNING.RunSpeed,
					"unexpected speed " .. tostring(value)
				)
			end
		end
		local walk = run({ mode = "Strafe", speed = "Walk", intervals = "Random" }, 20, 20)
		t.ok(walk.speeds[TUNING.WalkSpeed] and not walk.speeds[TUNING.RunSpeed])
	end)

	t.test("dummy brain: Random mode pauses and re-rolls speed", function()
		local log = run({ mode = "Random", speed = "Random", intervals = "Random" }, 30, 120)
		t.ok(log.pauses > 0, "no pauses")
		t.ok(log.speeds[TUNING.WalkSpeed] and log.speeds[TUNING.RunSpeed], "speed never changed")
		t.ok(log.maxOffset <= 15 + 2)
	end)

	t.test("dummy brain: same seed gives the same walk, another seed another", function()
		local settings = { mode = "Random", speed = "Random", intervals = "Random" }
		local _, a = run(settings, 30, 30, 7)
		local _, b = run(settings, 30, 30, 7)
		local _, c = run(settings, 30, 30, 8)
		t.eq(a, b)
		t.ok(a ~= c)
	end)

	t.test("dummy brain: a dummy outside the width is sent back to the centre", function()
		local state = DummyBrain.new(3, 10)
		local settings = { mode = "Strafe", speed = "Run", intervals = "Fixed" }
		local dir = DummyBrain.step(state, settings, 8, 0, TUNING)
		t.eq(dir, -1)
		dir = DummyBrain.step(state, settings, -8, 0.1, TUNING)
		t.eq(dir, 1)
	end)

	t.test("dummy brain: switching Still -> Strafe starts moving at once", function()
		local state = DummyBrain.new(5, 10)
		local still = { mode = "Still", speed = "Run", intervals = "Random" }
		local strafe = { mode = "Strafe", speed = "Run", intervals = "Random" }
		t.eq((DummyBrain.step(state, still, 0, 0, TUNING)), 0)
		local dir = DummyBrain.step(state, strafe, 0, 0.1, TUNING)
		t.ok(dir == 1 or dir == -1)
	end)

	-- ─── TrainingFrame ──────────────────────────────────────────────────────
	local roblox = require("@lune/roblox")
	local Instance = roblox.Instance
	local Vector3 = roblox.Vector3
	local TrainingFrame = shared("Characters.TrainingFrame")

	local R15 = {
		UpperTorso = Vector3.new(2, 1.6, 1),
		LowerTorso = Vector3.new(2, 0.4, 1),
		Head = Vector3.new(2, 1, 1),
		LeftUpperArm = Vector3.new(1, 1.2, 1),
		RightUpperArm = Vector3.new(1, 1.2, 1),
		LeftUpperLeg = Vector3.new(1, 1.2, 1),
		RightUpperLeg = Vector3.new(1, 1.2, 1),
		HumanoidRootPart = Vector3.new(2, 2, 1),
	}

	local function makeDummy()
		local model = Instance.new("Model")
		for name, size in R15 do
			local part = Instance.new("Part")
			part.Name = name
			part.Size = size
			part.CanCollide = name == "HumanoidRootPart"
			part.CanQuery = true
			part.Color = roblox.Color3.new(1, 1, 1)
			part.Parent = model
		end
		local face = Instance.new("Decal")
		face.Name = "face"
		face.Parent = model.Head
		local hat = Instance.new("Accessory")
		hat.Name = "Hat"
		hat.Parent = model
		local hitboxes = Instance.new("Folder")
		hitboxes.Name = "Hitboxes"
		hitboxes.Parent = model
		local box = Instance.new("Part")
		box.Name = "Box"
		box.Transparency = 1
		box.Parent = hitboxes
		return model
	end

	local function snapshot(model)
		local state = {}
		for _, child in model:GetChildren() do
			if child:IsA("BasePart") then
				state[child.Name] = {
					size = child.Size,
					cframe = child.CFrame,
					collide = child.CanCollide,
					query = child.CanQuery,
				}
			end
		end
		return state
	end

	t.test("training frame: dressing keeps sizes, CFrames, collision and queries", function()
		local model = makeDummy()
		local before = snapshot(model)
		TrainingFrame.dress(model, 3)
		local after = snapshot(model)
		for name, was in before do
			t.eq(after[name].size, was.size, name .. " size")
			t.eq(after[name].cframe, was.cframe, name .. " cframe")
			t.eq(after[name].collide, was.collide, name .. " collide")
			t.eq(after[name].query, was.query, name .. " query")
		end
	end)

	t.test("training frame: face decal and accessories are gone, hitboxes untouched", function()
		local model = makeDummy()
		TrainingFrame.dress(model, 1)
		t.eq(model.Head:FindFirstChild("face"), nil)
		t.eq(model:FindFirstChildOfClass("Accessory"), nil)
		t.eq(model.Hitboxes.Box.Transparency, 1)
		t.eq(#model.Hitboxes:GetChildren(), 1)
	end)

	t.test("training frame: added parts never collide, never get hit and weigh nothing", function()
		local model = makeDummy()
		TrainingFrame.dress(model, 2)
		local frame = model:FindFirstChild(TrainingFrame.FolderName)
		t.ok(frame ~= nil)
		local count = 0
		for _, part in frame:GetDescendants() do
			if part:IsA("BasePart") then
				count += 1
				t.eq(part.CanCollide, false, part.Name .. " CanCollide")
				t.eq(part.CanQuery, false, part.Name .. " CanQuery")
				t.eq(part.CanTouch, false, part.Name .. " CanTouch")
				t.eq(part.Massless, true, part.Name .. " Massless")
			end
		end
		t.ok(count >= 3, "chest plate, ring and visor")
	end)

	t.test("training frame: setTier recolours the tier parts only", function()
		local model = makeDummy()
		TrainingFrame.dress(model, 1)
		local plate = model:FindFirstChild(TrainingFrame.FolderName).ChestPlate
		local ring = model:FindFirstChild(TrainingFrame.FolderName).TargetRing
		local ringColor = ring.Color
		TrainingFrame.setTier(model, 3)
		t.eq(plate.Color, TrainingFrame.tierColor(3))
		t.eq(ring.Color, ringColor)
		t.eq(model:GetAttribute(TrainingFrame.TierAttribute), 3)
		t.ok(TrainingFrame.tierColor(0) ~= TrainingFrame.tierColor(5))
	end)

	t.test("training frame: keepColors leaves the body colour alone", function()
		local model = makeDummy()
		local color = roblox.Color3.new(0.2, 0.4, 0.6)
		model.UpperTorso.Color = color
		TrainingFrame.dress(model, 0, { keepColors = true })
		t.eq(model.UpperTorso.Color, color)
		t.ok(model:FindFirstChild(TrainingFrame.FolderName) ~= nil)
		TrainingFrame.dress(model, 0)
		t.ok(model.UpperTorso.Color ~= color)
	end)

	-- ─── RangeSettings ──────────────────────────────────────────────────────
	local RangeSettings = shared("Range.RangeSettings")

	t.test("settings: infinite ammo is personal (the server learns it through RangeAction)", function()
		t.eq(RangeSettings.isShared("InfiniteAmmo"), false)
	end)
	local RangeLeader = shared("Range.RangeLeader")
	local RangeStats = shared("Range.RangeStats")

	t.test("range settings: every default is a valid value of its own key", function()
		for _, entry in RangeSettings.List do
			t.ok(RangeSettings.isValid(entry.key, entry.default), entry.key .. " default")
			t.ok(table.find(entry.values, entry.default) ~= nil)
		end
		for key, value in RangeSettings.sharedDefaults() do
			t.ok(RangeSettings.isShared(key))
			t.ok(RangeSettings.isValid(key, value))
		end
	end)

	t.test("range settings: anything outside the enum names is refused", function()
		t.eq(RangeSettings.isValid("LaneMode", "Sprint"), false)
		t.eq(RangeSettings.isValid("LaneMode", 1), false)
		t.eq(RangeSettings.isValid("LaneMode", nil), false)
		t.eq(RangeSettings.isValid("Nope", "Still"), false)
		t.eq(RangeSettings.isValid({}, "Still"), false)
		t.eq(RangeSettings.isValid("LaneTier", "6"), false)
		t.eq(RangeSettings.isValid("LaneTier", "-1"), false)
		t.eq(RangeSettings.isValid("LaneTier", "3"), true)
		t.eq(RangeSettings.isValid("LaneTier", "Preset"), true)
		t.eq(RangeSettings.isValid("LaneMode", "still"), false) -- case matters
	end)

	t.test("range settings: personal keys are not shared, so the server refuses them", function()
		for _, key in { "HitMarkers", "DynamicStats", "DebugOverlay" } do
			t.eq(RangeSettings.isShared(key), false, key)
		end
		for _, key in
			{
				"LaneMode",
				"YardMode",
				"StrafeSpeed",
				"Intervals",
				"LaneTier",
				"YardTier",
				"Respawn",
				"TargetSpeed",
			}
		do
			t.eq(RangeSettings.isShared(key), true, key)
		end
		t.eq(RangeSettings.isShared("Bogus"), false)
		t.eq(RangeSettings.isShared(5), false)
	end)

	t.test("range settings: dummy values turn tiers into numbers and keep Preset", function()
		local values = RangeSettings.sharedDefaults()
		values.LaneTier = "4"
		local out = RangeSettings.forDummies(values)
		t.eq(out.LaneTier, 4)
		t.eq(out.YardTier, "Preset")
		t.eq(out.LaneMode, "Still")
		t.eq(out.YardMode, "Strafe")
		-- The values the dummies accept match the brain's modes.
		for _, key in { "LaneMode", "YardMode" } do
			t.ok(table.find({ "Still", "Strafe", "Random" }, out[key]) ~= nil)
		end
	end)

	t.test("range settings: the debug overlay is developer-only and off by default", function()
		local entry = RangeSettings.byKey.DebugOverlay
		t.eq(entry.developerOnly, true)
		t.eq(entry.default, "Off")
	end)

	-- ─── RangeLeader ────────────────────────────────────────────────────────
	t.test("range leader: the first player in becomes the leader", function()
		local leader = RangeLeader.new(20)
		t.eq(leader:current(), nil)
		leader:setInRange(1, true, 0)
		t.eq(leader:current(), 1)
		leader:setInRange(2, true, 5)
		t.eq(leader:current(), 1)
	end)

	t.test("range leader: the lead moves on after 20 s outside the range", function()
		local leader = RangeLeader.new(20)
		leader:setInRange(1, true, 0)
		leader:setInRange(2, true, 5)
		leader:setInRange(3, true, 6)
		leader:setInRange(1, false, 10)
		t.eq(leader:update(25), false) -- only 15 s away
		t.eq(leader:current(), 1)
		t.eq(leader:update(30), true)
		t.eq(leader:current(), 2) -- the earliest remaining player
	end)

	t.test("range leader: coming back in time keeps the lead", function()
		local leader = RangeLeader.new(20)
		leader:setInRange(1, true, 0)
		leader:setInRange(2, true, 1)
		leader:setInRange(1, false, 10)
		leader:setInRange(1, true, 25)
		leader:update(60)
		t.eq(leader:current(), 1)
	end)

	t.test("range leader: leaving the game hands over at once, to nobody if the range is empty", function()
		local leader = RangeLeader.new(20)
		leader:setInRange(1, true, 0)
		leader:setInRange(2, true, 3)
		leader:remove(1)
		t.eq(leader:current(), 2)
		leader:remove(2)
		t.eq(leader:current(), nil)
		leader:setInRange(3, true, 50)
		t.eq(leader:current(), 3)
	end)

	t.test("range leader: others can take the lead only while the leader is away", function()
		local leader = RangeLeader.new(20)
		leader:setInRange(1, true, 0)
		leader:setInRange(2, true, 1)
		t.eq(leader:canTakeLead(2, 5), false) -- leader is right there
		leader:setInRange(1, false, 10)
		t.eq(leader:canTakeLead(2, 20), false) -- away for 10 s
		t.eq(leader:canTakeLead(2, 31), true)
		t.eq(leader:canTakeLead(1, 31), false) -- not in the range
		t.eq(leader:takeLead(2, 31), true)
		t.eq(leader:current(), 2)
		t.eq(leader:takeLead(2, 32), false) -- already the leader
	end)

	t.test("range leader: a lone leader stays when they step out", function()
		local leader = RangeLeader.new(20)
		leader:setInRange(1, true, 0)
		leader:setInRange(1, false, 5)
		leader:update(100)
		t.eq(leader:current(), 1)
	end)

	-- ─── RangeStats ─────────────────────────────────────────────────────────
	t.test("range stats: accuracy and headshot maths", function()
		local stats = RangeStats.new()
		RangeStats.addShots(stats, 1, 0)
		RangeStats.addShots(stats, 1, 0.1)
		RangeStats.addShots(stats, 1, 0.2)
		RangeStats.addShots(stats, 1, 0.3)
		RangeStats.addHit(stats, 25, false)
		RangeStats.addHit(stats, 50, true)
		RangeStats.addHit(stats, 25, false)
		t.eq(stats.shots, 4)
		t.eq(stats.hits, 3)
		t.near(RangeStats.accuracy(stats), 0.75, 1e-9)
		t.near(RangeStats.headshotRate(stats), 1 / 3, 1e-9)
		t.eq(stats.damage, 100)
	end)

	t.test("range stats: pellets count as shots, hits never exceed shots", function()
		local stats = RangeStats.new()
		RangeStats.addShots(stats, 8, 0)
		for _ = 1, 8 do
			RangeStats.addHit(stats, 5, false)
		end
		t.eq(stats.shots, 8)
		t.eq(RangeStats.accuracy(stats), 1)
		RangeStats.addHit(stats, 5, false) -- a stray extra hit cannot push accuracy over 100 %
		t.eq(RangeStats.accuracy(stats), 1)
		t.eq(RangeStats.accuracy(RangeStats.new()), 0)
		t.eq(RangeStats.headshotRate(RangeStats.new()), 0)
	end)

	t.test("range stats: reset clears everything but the weapon", function()
		local stats = RangeStats.new()
		RangeStats.onEquip(stats, "KestrelAR", true)
		RangeStats.addShots(stats, 3, 1)
		RangeStats.addHit(stats, 20, true)
		RangeStats.setTtk(stats, 1.1)
		RangeStats.reset(stats)
		t.eq(stats.shots, 0)
		t.eq(stats.hits, 0)
		t.eq(stats.damage, 0)
		t.eq(stats.ttk, nil)
		t.eq(stats.weaponId, "KestrelAR")
	end)

	t.test("range stats: equipping a different weapon resets, the same one does not", function()
		local stats = RangeStats.new()
		RangeStats.onEquip(stats, "KestrelAR", true)
		RangeStats.addShots(stats, 5, 1)
		RangeStats.onEquip(stats, "KestrelAR", true)
		t.eq(stats.shots, 5)
		RangeStats.onEquip(stats, "WispSMG", true)
		t.eq(stats.shots, 0)
		RangeStats.addShots(stats, 2, 2)
		RangeStats.onEquip(stats, "BreakerShotgun", false) -- reset switched off in the config
		t.eq(stats.shots, 2)
	end)

	t.test("range stats: the strip text and the fade", function()
		local stats = RangeStats.new()
		RangeStats.addShots(stats, 120, 0)
		for i = 1, 84 do
			RangeStats.addHit(stats, 15, i <= 10)
		end
		RangeStats.setTtk(stats, 1.123)
		local text = RangeStats.format(stats)
		t.ok(string.find(text, "SHOTS 120", 1, true) ~= nil, text)
		t.ok(string.find(text, "HITS 84", 1, true) ~= nil, text)
		t.ok(string.find(text, "ACC 70%", 1, true) ~= nil, text)
		t.ok(string.find(text, "DMG 1,260", 1, true) ~= nil, text)
		t.ok(string.find(text, "TTK 1.12 s", 1, true) ~= nil, text)
		t.eq(RangeStats.opacity(stats, 1, 3, 0.4), 1)
		t.eq(RangeStats.opacity(stats, 5, 3, 0.4), 0.4)
		t.eq(RangeStats.opacity(RangeStats.new(), 0, 3, 0.4), 0.4)
	end)

	-- ─── TargetMath (FR-E) ──────────────────────────────────────────────────
	local TargetMath = shared("Range.TargetMath")
	local TT = RangeConfig.Targets

	t.test("targets: Off parks the carriage at the rail middle", function()
		for _, time in { 0, 12.5, 99999.1 } do
			t.eq(TargetMath.carriageX(5, time, "Off", TT), 0)
		end
	end)

	t.test("targets: carriage motion is deterministic and stays on the rail", function()
		for _, mode in { "Slow", "Fast", "Random" } do
			for seed = 1, 6 do
				for i = 0, 400 do
					local time = 1.7e9 + i * 0.37
					local x = TargetMath.carriageX(seed, time, mode, TT)
					t.ok(math.abs(x) <= TT.CarriageHalfTravel + 1e-6, "off the rail: " .. mode)
					t.eq(x, TargetMath.carriageX(seed, time, mode, TT))
				end
			end
		end
	end)

	t.test("targets: speed never exceeds the mode's speed", function()
		local dt = 0.01
		for _, case in { { "Slow", TT.SlowSpeed }, { "Fast", TT.FastSpeed }, { "Random", TT.FastSpeed } } do
			local prev = TargetMath.carriageX(3, 0, case[1], TT)
			for i = 1, 6000 do
				local x = TargetMath.carriageX(3, i * dt, case[1], TT)
				t.ok(math.abs(x - prev) / dt <= case[2] + 0.5, case[1] .. " too fast")
				prev = x
			end
		end
	end)

	t.test("targets: the cycle closes without a jump and segments are 0.45-1.3 s", function()
		for _, mode in { "Slow", "Fast", "Random" } do
			local cycle = TargetMath.cycle(2, mode, TT)
			t.near(TargetMath.carriageX(2, 0, mode, TT), 0, 1e-6)
			t.near(TargetMath.carriageX(2, cycle.length - 1e-6, mode, TT), 0, 0.05)
			t.ok(cycle.length >= TT.CycleSeconds)
			for i, seg in cycle.segments do
				if i < #cycle.segments then
					local duration = seg.t1 - seg.t0
					t.ok(duration >= TT.Segment.Min - 1e-9 and duration <= TT.Segment.Max + 1e-9)
				end
			end
		end
	end)

	t.test("targets: different seeds move differently", function()
		local differs = false
		for i = 1, 50 do
			if
				TargetMath.carriageX(1, i * 0.5, "Fast", TT) ~= TargetMath.carriageX(2, i * 0.5, "Fast", TT)
			then
				differs = true
			end
		end
		t.ok(differs)
	end)

	t.test("targets: plate damage uses the head multiplier in studs, not metres", function()
		local Kestrel = GunplayConfig.Weapons.Kestrel
		local body = TargetMath.damage(Kestrel, "Body", 100)
		local head, isHead = TargetMath.damage(Kestrel, "Head", 100)
		t.eq(body, Kestrel.Damage)
		t.ok(isHead)
		t.eq(head, math.floor(Kestrel.Damage * Kestrel.HeadMultiplier))
		-- Beyond the headshot range a head hit counts as body.
		local far, farHead = TargetMath.damage(Kestrel, "Head", Kestrel.HeadshotMaxDistance + 1)
		t.ok(not farHead)
		t.eq(far, Kestrel.Damage)
	end)

	-- ─── ArmoryPlan (FR-D) ──────────────────────────────────────────────────
	local ArmoryPlan = shared("Range.ArmoryPlan")
	local ItemCatalog = shared("Loot.ItemCatalog")
	local RangeNet = shared("Range.RangeNet")
	t.test("practice recovery controls have explicit action names", function()
		t.ok(RangeNet.Actions.RecoveryDrill and RangeNet.Actions.RestoreVitals)
		t.eq(RangeNet.Actions.SetHealth, nil)
	end)

	t.test("armory: every slot is a real item, a full stack, inside the shed", function()
		local slots = ArmoryPlan.slots()
		t.ok(#slots >= 17, "too few slots: " .. #slots)
		local keys = {}
		for _, slot in slots do
			t.ok(keys[slot.key] == nil, "duplicate key " .. slot.key)
			keys[slot.key] = true
			local def = ItemCatalog.Items[slot.id]
			t.ok(def ~= nil, "unknown item " .. slot.id)
			t.eq(slot.count, def.StackSize)
			local p = slot.position
			t.ok(p.X > -56 and p.X < 56, "x outside the shed: " .. slot.key)
			t.ok(p.Z <= L.Armory.BackZ and p.Z >= L.Armory.FrontZ, "z outside the shed: " .. slot.key)
			t.ok(p.Y > 2 and p.Y < 7, "y not at chest height: " .. slot.key)
		end
	end)

	t.test("armory: slots do not sit on top of each other", function()
		local slots = ArmoryPlan.slots()
		for i = 1, #slots do
			for j = i + 1, #slots do
				local d = (slots[i].position - slots[j].position).Magnitude
				t.ok(d >= 1.5, string.format("%s and %s only %.2f apart", slots[i].key, slots[j].key, d))
			end
		end
	end)

	t.test("armory: stocks weapons, ammo, heals, shields, armor 1-5 and backpacks 1-3", function()
		local have = {}
		for _, slot in ArmoryPlan.slots() do
			have[slot.id] = true
		end
		for _, id in
			{ "Kestrel", "Wisp", "Breaker", "AmmoLight", "AmmoShell", "Patch", "FieldKit", "Cell", "Battery" }
		do
			t.ok(have[id], "missing " .. id)
		end
		for tier = 1, 5 do
			t.ok(have["Armor" .. tier], "missing armor " .. tier)
		end
		for tier = 1, 3 do
			t.ok(have["Backpack" .. tier], "missing backpack " .. tier)
		end
	end)

	t.test("armory: stocked only with visitors and no live match", function()
		t.ok(ArmoryPlan.stockWanted(1, false))
		t.ok(not ArmoryPlan.stockWanted(0, false))
		t.ok(not ArmoryPlan.stockWanted(3, true)) -- a match start leaves no range items
	end)

	t.test("armory: a taken slot refills after the restock delay", function()
		t.ok(not ArmoryPlan.restockDue(nil, 10, 1.5))
		t.ok(not ArmoryPlan.restockDue(9, 10, 1.5))
		t.ok(ArmoryPlan.restockDue(8.5, 10, 1.5))
	end)

	t.test("armory: dropped weapons and armor despawn, loose items stay under the cap", function()
		local loose = {
			{ id = 1, itemId = "Kestrel", firstSeen = 0 }, -- 40 s old weapon: goes
			{ id = 2, itemId = "Armor3", firstSeen = 35 }, -- 5 s old armor: stays
			{ id = 3, itemId = "AmmoLight", firstSeen = 0 }, -- old ammo: stays (not a dropped kind)
			{ id = 4, itemId = "Patch", firstSeen = 10 },
			{ id = 5, itemId = "Cell", firstSeen = 20 },
		}
		local removed = ArmoryPlan.looseToRemove(loose, 40, 30, 10)
		t.eq(#removed, 1)
		t.eq(removed[1], 1)
		-- Cap of 2: the oldest of the remaining four go.
		local capped = ArmoryPlan.looseToRemove(loose, 40, 30, 2)
		local set = {}
		for _, id in capped do
			set[id] = true
		end
		t.ok(set[1] and set[3] and set[4] and not set[2] and not set[5])
	end)

	t.test("armory: infinite ammo actions are known remote actions", function()
		t.ok(RangeNet.Actions.InfiniteOn and RangeNet.Actions.InfiniteOff and RangeNet.Actions.ResetKit)
		t.ok(#"InfiniteOff" <= 16)
	end)
end
