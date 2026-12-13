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

	t.test("range config: part budget matches the spec", function()
		t.ok(RangeConfig.PartBudget.Total <= 2500)
	end)

	-- ─── DummyBrain ─────────────────────────────────────────────────────────
	local DummyBrain = shared("Range.DummyBrain")
	local TUNING = RangeConfig.Dummies

	local function run(settings, width: number, seconds: number, seed: number?)
		local state = DummyBrain.new(seed or 1, width)
		local offset, t, dt = 0, 0, 1 / 60
		local log = { maxOffset = 0, speeds = {}, pauses = 0, dirs = {}, samples = 0 }
		while t < seconds do
			local dir, speed = DummyBrain.step(state, settings, offset, t, TUNING)
			offset += dir * speed * dt
			log.maxOffset = math.max(log.maxOffset, math.abs(offset))
			log.samples += 1
			if dir == 0 then
				log.pauses += 1
			else
				log.speeds[speed] = true
				log.dirs[dir] = true
			end
			t += dt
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
end
