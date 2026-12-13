-- Gunplay: shared ballistics maths and a full validation of every weapon config.
local roblox = require("@lune/roblox")
local Vector3, Vector2, CFrame = roblox.Vector3, roblox.Vector2, roblox.CFrame

return function(t, place)
	local Ballistics = place.require(place.find("ReplicatedStorage.Shared.Gunplay.Ballistics"))
	local Config = place.require(place.find("ReplicatedStorage.Shared.Gunplay.GunplayConfig"))
	local Random = require("../lib/FakeRandom")

	-- ── Shield / health pool ────────────────────────────────────────────────
	t.test("shield absorbs damage first", function()
		local s, h, sd, hd = Ballistics.applyToPool(50, 100, 20)
		t.eq(s, 30, "shield")
		t.eq(h, 100, "health")
		t.eq(sd, 20, "shield damage")
		t.eq(hd, 0, "health damage")
	end)
	t.test("overflow from the breaking shot carries into health", function()
		local s, h, sd, hd = Ballistics.applyToPool(10, 100, 25)
		t.eq(s, 0)
		t.eq(h, 85)
		t.eq(sd, 10)
		t.eq(hd, 15)
	end)
	t.test("bypassShield (ring) goes straight to health", function()
		local s, h, sd, hd = Ballistics.applyToPool(75, 100, 30, true)
		t.eq(s, 75)
		t.eq(h, 70)
		t.eq(sd, 0)
		t.eq(hd, 30)
	end)
	t.test("damage never takes health below zero", function()
		local s, h, _, hd = Ballistics.applyToPool(0, 12, 50)
		t.eq(s, 0)
		t.eq(h, 0)
		t.eq(hd, 12)
	end)

	-- ── Damage zones ────────────────────────────────────────────────────────
	t.test("head, body and leg damage", function()
		local w = Config.Weapons.Kestrel
		local head, isHead = Ballistics.damageFor(w, "Head", 10)
		t.eq(head, math.floor(w.Damage * w.HeadMultiplier))
		t.eq(isHead, true)
		t.eq((Ballistics.damageFor(w, "Body", 10)), w.Damage)
		t.eq((Ballistics.damageFor(w, "Legs", 10)), math.floor(w.Damage * w.LegMultiplier))
	end)
	t.test("headshots beyond HeadshotMaxDistance count as body", function()
		local w = Config.Weapons.Wisp
		local dmg, isHead = Ballistics.damageFor(w, "Head", w.HeadshotMaxDistance + 1)
		t.eq(dmg, w.Damage)
		t.eq(isHead, false)
	end)

	-- ── Recoil ──────────────────────────────────────────────────────────────
	t.test("recoil pattern loops from RecoilLoopFrom after the last entry", function()
		local w = Config.Weapons.Kestrel
		local n = #w.Recoil
		local p1 = Ballistics.recoilFor(w, w.RecoilLoopFrom)
		local pLoop = Ballistics.recoilFor(w, n + 1)
		t.near(pLoop, p1, 1e-9, "shot n+1 == shot LoopFrom")
		for shot = 1, n * 4 do
			local pitch, yaw = Ballistics.recoilFor(w, shot)
			t.ok(type(pitch) == "number" and type(yaw) == "number", `shot {shot} returns numbers`)
		end
	end)
	t.test("single-entry recoil (shotgun) repeats", function()
		local w = Config.Weapons.Breaker
		local a = Ballistics.recoilFor(w, 1)
		local b = Ballistics.recoilFor(w, 7)
		t.near(a, b)
	end)

	-- ── Projectiles and optics ──────────────────────────────────────────────
	t.test("projectile position follows v·t - g·t²/2", function()
		local p = Ballistics.positionAt(Vector3.zero, Vector3.new(100, 0, 0), 10, 2)
		t.near(p.X, 200)
		t.near(p.Y, -20)
		local v = Ballistics.velocityAt(Vector3.new(0, 5, 0), 10, 1)
		t.near(v.Y, -5)
	end)
	t.test("fire interval and zoomed FOV", function()
		t.near(Ballistics.fireInterval({ RPM = 600 }), 0.1)
		t.near(Ballistics.zoomedFieldOfView(70, 1), 70, 1e-9)
		t.ok(Ballistics.zoomedFieldOfView(70, 1.25) < 70, "zoom narrows the FOV")
	end)
	t.test("random points stay inside the circle", function()
		local rng = Random.new(7)
		for _ = 1, 500 do
			t.ok(Ballistics.randomInCircle(rng, 3).Magnitude <= 3 + 1e-9)
		end
	end)
	t.test("shot directions: one per pellet, unit length, inside the cone", function()
		local aim = CFrame.lookAt(Vector3.zero, Vector3.new(0, 0, -1))
		for name, w in Config.Weapons do
			local rng = Random.new(42)
			local spread = w.HipSpread.Sprint
			local radius = w.PatternRadius
			local dirs = Ballistics.shotDirections(w, aim, spread, radius, rng)
			t.eq(#dirs, w.Pellets, `{name} pellet count`)
			local maxAngle = spread / 2 + (radius or 0) + (w.PelletJitter or 0) + 0.01
			for _, d in dirs do
				t.near(d.Magnitude, 1, 1e-4, `{name} unit direction`)
				local angle = math.deg(math.acos(math.clamp(d:Dot(aim.LookVector), -1, 1)))
				t.ok(angle <= maxAngle, `{name} pellet {angle}° within {maxAngle}°`)
			end
		end
	end)
	t.test("shot directions are deterministic for a seed (server re-simulation)", function()
		local aim = CFrame.lookAt(Vector3.zero, Vector3.new(1, 0, -1))
		local w = Config.Weapons.Breaker
		local a = Ballistics.shotDirections(w, aim, 2, nil, Random.new(99))
		local b = Ballistics.shotDirections(w, aim, 2, nil, Random.new(99))
		for i = 1, #a do
			t.near((a[i] - b[i]).Magnitude, 0, 1e-12)
		end
	end)

	-- ── Weapon config validation ────────────────────────────────────────────
	local function positive(w, name, field)
		t.ok(type(w[field]) == "number" and w[field] > 0, `{name}.{field} must be a positive number`)
	end

	t.test("every weapon config is complete and sane", function()
		local slots = {}
		for name, w in Config.Weapons do
			for _, field in
				{
					"Damage",
					"HeadMultiplier",
					"LegMultiplier",
					"HeadshotMaxDistance",
					"RPM",
					"MagSize",
					"TacticalReload",
					"EmptyReload",
					"DrawTime",
					"AdsInTime",
					"AdsOutTime",
					"AdsZoom",
					"AdsMoveSpeed",
					"ProjectileSpeed",
					"GravityScale",
					"Pellets",
					"RecoilScale",
				}
			do
				positive(w, name, field)
			end
			t.ok(type(w.DisplayName) == "string" and #w.DisplayName > 0, `{name}.DisplayName`)
			t.ok(w.MagSize == math.floor(w.MagSize), `{name}.MagSize is whole`)
			t.ok(w.Pellets == math.floor(w.Pellets), `{name}.Pellets is whole`)
			t.ok(w.EmptyReload >= w.TacticalReload, `{name}: empty reload is not faster than tactical`)
			t.ok(w.ReloadAmmoAt > 0 and w.ReloadAmmoAt <= 1, `{name}.ReloadAmmoAt in (0, 1]`)
			t.ok(w.AdsMoveSpeed <= 1, `{name}.AdsMoveSpeed <= 1`)
			t.ok(w.HeadMultiplier >= 1, `{name}.HeadMultiplier >= 1`)
			t.ok(w.LegMultiplier <= 1, `{name}.LegMultiplier <= 1`)
			t.ok(#w.FireModes > 0, `{name} has fire modes`)
			for _, mode in w.FireModes do
				t.ok(mode == "Auto" or mode == "Single", `{name} fire mode {mode} is known`)
			end
			for _, stance in { "Stand", "Walk", "Sprint", "Crouch", "Air" } do
				t.ok(
					type(w.HipSpread[stance]) == "number" and w.HipSpread[stance] >= 0,
					`{name}.HipSpread.{stance}`
				)
			end
			for _, stance in { "Stand", "Crouch", "Air" } do
				t.ok(
					type(w.AdsSpread[stance]) == "number" and w.AdsSpread[stance] >= 0,
					`{name}.AdsSpread.{stance}`
				)
			end
			t.ok(#w.Recoil > 0, `{name} has a recoil pattern`)
			for i, entry in w.Recoil do
				t.ok(
					type(entry[1]) == "number" and type(entry[2]) == "number",
					`{name}.Recoil[{i}] is a pair`
				)
			end
			local loop = w.RecoilLoopFrom or 1
			t.ok(loop >= 1 and loop <= #w.Recoil, `{name}.RecoilLoopFrom within the pattern`)
			if w.PelletPattern then
				t.ok(#w.PelletPattern > 0, `{name}.PelletPattern not empty`)
				positive(w, name, "PatternRadius")
				if w.ChokeRadius then
					t.ok(w.ChokeRadius <= w.PatternRadius, `{name}: choke tightens the pattern`)
				end
			else
				t.eq(w.Pellets, 1, `{name}: weapons without a pattern fire one bullet`)
			end
			t.ok(slots[w.Slot] == nil, `{name}: slot {w.Slot} is not shared`)
			slots[w.Slot] = name
		end
	end)

	t.test("loadout only names weapons that exist", function()
		t.ok(#Config.Loadout > 0)
		for _, id in Config.Loadout do
			t.ok(Config.Weapons[id] ~= nil, `loadout weapon {id} exists`)
		end
	end)

	t.test("time to kill a 200 HP target stays in an Apex-like range", function()
		-- Body shots only, every shot lands. Apex rifles: ~1.1 s vs 200 HP.
		for name, w in Config.Weapons do
			local perShot = w.Damage * w.Pellets
			local shots = math.ceil(200 / perShot)
			local ttk = (shots - 1) * Ballistics.fireInterval(w)
			t.ok(ttk > 0.4 and ttk < 3, `{name} TTK {ttk}s within 0.4-3 s`)
		end
	end)

	t.test("shield tiers 0-5 exist and never shrink", function()
		local last = -1
		for tier = 0, 5 do
			local info = Config.ShieldTiers[tier]
			t.ok(info ~= nil, `tier {tier} exists`)
			t.ok(info.Capacity >= last, `tier {tier} capacity does not shrink`)
			last = info.Capacity
		end
		t.ok(Config.ShieldTiers[Config.PlayerStartShieldTier] ~= nil, "player start tier exists")
	end)

	t.test("hit zones only use Head, Body or Legs", function()
		for limb, zone in Config.ZoneByLimb do
			t.ok(zone == "Head" or zone == "Body" or zone == "Legs", `{limb} -> {zone}`)
		end
		t.eq(Config.ZoneByLimb.Head, "Head")
	end)

	t.test("firing range dummy lists match", function()
		t.eq(#Config.Range.DummyDistancesMeters, #Config.Range.DummyShieldTiers)
		for _, tier in Config.Range.DummyShieldTiers do
			t.ok(Config.ShieldTiers[tier] ~= nil, `range tier {tier} exists`)
		end
	end)

	t.test("lag compensation never rewinds past the kept history", function()
		local lc = Config.LagCompensation
		t.ok(lc.MaxRewind < lc.HistorySeconds)
		t.ok(lc.MaxRewind > lc.InterpolationDelay)
	end)

	t.test("viewmodel looks reference valid colours", function()
		for look, info in Config.Viewmodel.Looks do
			local c = info.Color
			t.ok(
				c == "Body" or c == "Accent" or c == "Glow" or typeof(c) == "Color3",
				`{look}.Color is a weapon colour key or Color3`
			)
			t.ok(
				roblox.Enum.Material[info.Material] ~= nil,
				`{look}.Material {info.Material} is a real material`
			)
		end
	end)

	local _ = Vector2
end
