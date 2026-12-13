-- Gunplay core: weapon state machine, the server's ammo ledger (anti-exploit
-- rules), the attachment framework and the server's pure hit checks.
-- Stats below mirror GunplayConfig so the tests don't move when balance does.
local roblox = require("@lune/roblox")
local Vector3 = roblox.Vector3

return function(t, place)
	local WeaponStateMachine =
		place.require(place.find("ReplicatedStorage.Shared.Gunplay.WeaponStateMachine"))
	local AmmoLedger = place.require(place.find("ReplicatedStorage.Shared.Gunplay.AmmoLedger"))
	local Attachments = place.require(place.find("ReplicatedStorage.Shared.Gunplay.Attachments"))
	local HitValidation = place.require(place.find("ServerScriptService.Server.Gunplay.HitValidation"))

	local STATS = {
		Kestrel = {
			MagSize = 25,
			TacticalReload = 2.3,
			EmptyReload = 3.0,
			ReloadAmmoAt = 0.72,
			DrawTime = 0.6,
			RPM = 780,
		},
		Wisp = {
			MagSize = 22,
			TacticalReload = 1.8,
			EmptyReload = 2.4,
			ReloadAmmoAt = 0.7,
			DrawTime = 0.35,
			RPM = 1000,
		},
		Breaker = {
			MagSize = 6,
			TacticalReload = 2.4,
			EmptyReload = 3.2,
			ReloadAmmoAt = 0.75,
			DrawTime = 0.8,
			RPM = 52,
		},
	}
	local function getStats(id)
		return STATS[id]
	end

	local function newMachine()
		local events = {}
		local machine = WeaponStateMachine.new(getStats, function(name, data)
			table.insert(events, { name = name, data = data })
		end)
		return machine, events
	end

	local function count(events, name)
		local n = 0
		for _, e in events do
			if e.name == name then
				n += 1
			end
		end
		return n
	end

	-- ─── State machine ──────────────────────────────────────────────────────────
	t.test("equip draws, then becomes Idle after DrawTime", function()
		local m = newMachine()
		t.ok(m:equip("Kestrel", 0))
		t.eq(m.state, "Equipping")
		t.eq((m:fire(0.3)), false, "fire while drawing")
		m:update(0.59)
		t.eq(m.state, "Equipping")
		m:update(0.6)
		t.eq(m.state, "Idle")
	end)

	t.test("each shot uses exactly one round and empty mag refuses", function()
		local m, events = newMachine()
		m:equip("Breaker", 0)
		m:update(1)
		for _ = 1, 6 do
			t.ok(m:fire(1), "shot")
		end
		t.eq(m.ammo.Breaker, 0)
		local ok, reason = m:fire(2)
		t.eq(ok, false)
		t.eq(reason, "empty")
		t.eq(count(events, "Fire"), 6)
		t.eq(count(events, "Empty"), 1)
	end)

	t.test("duplicate reload is refused", function()
		local m = newMachine()
		m:equip("Kestrel", 0)
		m:update(1)
		m:fire(1)
		t.ok(m:reload(1))
		local ok, reason = m:reload(1.1)
		t.eq(ok, false)
		t.eq(reason, "already reloading")
	end)

	t.test("reload with a full mag is refused", function()
		local m = newMachine()
		m:equip("Kestrel", 0)
		m:update(1)
		local ok, reason = m:reload(1)
		t.eq(ok, false)
		t.eq(reason, "full")
	end)

	t.test("tactical reload grants ammo once, at MagIn, with markers in order", function()
		local m, events = newMachine()
		m:equip("Kestrel", 0)
		m:update(1)
		m:fire(1)
		m:fire(1.1)
		m:reload(2)
		t.eq(m.ammo.Kestrel, 23)
		m:update(2 + 2.3 * 0.71)
		t.eq(m.ammo.Kestrel, 23, "before MagIn")
		m:update(2 + 2.3 * 0.73)
		t.eq(m.ammo.Kestrel, 25, "after MagIn")
		m:update(2 + 2.3)
		t.eq(m.state, "Idle")
		local markers = {}
		for _, e in events do
			if e.name == "ReloadMarker" then
				table.insert(markers, e.data.marker)
			end
		end
		t.eq(table.concat(markers, ","), "MagOut,MagIn,Done")
	end)

	t.test("empty reload is slower and has a Charge marker", function()
		local m, events = newMachine()
		m:equip("Breaker", 0)
		m:update(1)
		for _ = 1, 6 do
			m:fire(1)
		end
		m:reload(2)
		local start
		for _, e in events do
			if e.name == "ReloadStart" then
				start = e.data
			end
		end
		t.eq(start.empty, true)
		t.eq(start.duration, 3.2)
		m:update(2 + 3.2)
		t.eq(m.ammo.Breaker, 6)
		local markers = {}
		for _, e in events do
			if e.name == "ReloadMarker" then
				table.insert(markers, e.data.marker)
			end
		end
		t.eq(table.concat(markers, ","), "MagOut,MagIn,Charge,Done")
	end)

	t.test("swap during reload before MagIn gives no ammo", function()
		local m, events = newMachine()
		m:equip("Kestrel", 0)
		m:update(1)
		m:fire(1)
		m:reload(2)
		m:update(2.5)
		m:equip("Wisp", 2.6)
		t.eq(m.ammo.Kestrel, 24)
		t.eq(count(events, "ReloadInterrupted"), 1)
		m:equip("Kestrel", 3)
		m:update(10)
		t.eq(m.ammo.Kestrel, 24, "no ammo appears later")
	end)

	t.test("swap after MagIn keeps the ammo", function()
		local m = newMachine()
		m:equip("Kestrel", 0)
		m:update(1)
		m:fire(1)
		m:reload(2)
		m:update(2 + 2.3 * 0.8)
		m:equip("Wisp", 2 + 2.3 * 0.8)
		t.eq(m.ammo.Kestrel, 25)
	end)

	t.test("death during reload cancels it and blocks firing", function()
		local m, events = newMachine()
		m:equip("Kestrel", 0)
		m:update(1)
		m:fire(1)
		m:reload(2)
		m:disable("Death")
		t.eq(m.state, "Disabled")
		t.eq(count(events, "ReloadInterrupted"), 1)
		t.eq((m:fire(2.1)), false)
		m:update(10)
		t.eq(m.ammo.Kestrel, 24)
	end)

	t.test("disable then enable re-draws the same weapon", function()
		local m = newMachine()
		m:equip("Wisp", 0)
		m:update(1)
		m:disable("Mantle")
		m:enable(2)
		t.eq(m.state, "Equipping")
		t.eq(m.weaponId, "Wisp")
		m:update(2.35)
		t.eq(m.state, "Idle")
	end)

	t.test("equip while disabled is remembered", function()
		local m = newMachine()
		m:equip("Wisp", 0)
		m:update(1)
		m:disable("Mantle")
		t.eq((m:equip("Breaker", 1.5)), false)
		m:enable(2)
		t.eq(m.weaponId, "Breaker")
	end)

	t.test("inspect only from Idle; firing cancels it", function()
		local m, events = newMachine()
		m:equip("Kestrel", 0)
		t.eq((m:inspect(0.1)), false, "inspect while drawing")
		m:update(1)
		t.ok(m:inspect(1))
		t.eq(m.state, "Inspecting")
		t.ok(m:fire(1.2))
		t.eq(m.state, "Firing")
		local ended
		for _, e in events do
			if e.name == "InspectEnd" then
				ended = e.data
			end
		end
		t.eq(ended.interrupted, true)
	end)

	t.test("inspect ends on its own", function()
		local m = newMachine()
		m:equip("Kestrel", 0)
		m:update(1)
		m:inspect(1)
		m:update(1 + 2.7)
		t.eq(m.state, "Idle")
	end)

	t.test("reload cancels inspect", function()
		local m = newMachine()
		m:equip("Kestrel", 0)
		m:update(1)
		m:fire(1)
		m:stopFire()
		m:inspect(1.5)
		t.ok(m:reload(1.6))
		t.eq(m.state, "Reloading")
	end)

	t.test("setAmmo clamps to the magazine", function()
		local m = newMachine()
		m:equip("Kestrel", 0)
		m:setAmmo("Kestrel", 99)
		t.eq(m.ammo.Kestrel, 25)
		m:setAmmo("Kestrel", -4)
		t.eq(m.ammo.Kestrel, 0)
	end)

	-- ─── Server ammo ledger ─────────────────────────────────────────────────────
	local LOADOUT = { "Kestrel", "Wisp", "Breaker" }

	t.test("ledger: fire during draw is refused", function()
		local l = AmmoLedger.new(getStats, LOADOUT, 0.25, 1.2)
		l:equip("Kestrel", 10, 0.1) -- ready at 10 + 0.6 - 0.25 - 0.1 = 10.25
		local ok, reason = l:fire("Kestrel", 10.1)
		t.eq(ok, false)
		t.eq(reason, "still drawing")
		t.ok(l:fire("Kestrel", 10.26), "allowed after draw minus tolerance")
	end)

	t.test("ledger: unequipped weapon can't fire", function()
		local l = AmmoLedger.new(getStats, LOADOUT, 0.25, 1.2)
		local ok, reason = l:fire("Wisp", 5)
		t.eq(ok, false)
		t.eq(reason, "not equipped")
	end)

	t.test("ledger: magazine can't be overdrawn", function()
		local l = AmmoLedger.new(getStats, LOADOUT, 0.25, 1.2)
		l:equip("Breaker", 0, 0)
		local now = 1
		local fired = 0
		for _ = 1, 10 do
			if l:fire("Breaker", now) then
				fired += 1
			end
			now += 1.2
		end
		t.eq(fired, 6)
	end)

	t.test("ledger: fire rate cap", function()
		local l = AmmoLedger.new(getStats, LOADOUT, 0.25, 1.2)
		l:equip("Kestrel", 0, 0)
		local fired = 0
		for i = 1, 25 do
			if l:fire("Kestrel", 1 + i * 0.001) then -- 25 shots in 25 ms
				fired += 1
			end
		end
		t.eq(fired, math.floor(780 / 60 * 1.2) + 2)
	end)

	t.test("ledger: honest automatic fire is never refused", function()
		local l = AmmoLedger.new(getStats, LOADOUT, 0.25, 1.2)
		l:equip("Wisp", 0, 0)
		local interval = 60 / 1000
		for i = 0, 21 do
			local jitter = if i % 3 == 0 then 0.02 else -0.01 -- network bunching
			t.ok(l:fire("Wisp", 1 + i * interval + jitter), "shot " .. i)
		end
	end)

	t.test("ledger: no fire mid-reload, ammo after MagIn", function()
		local l = AmmoLedger.new(getStats, LOADOUT, 0.25, 1.2)
		l:equip("Kestrel", 0, 0)
		l:fire("Kestrel", 1)
		t.ok(l:reload("Kestrel", 2, 0.1))
		t.eq((l:fire("Kestrel", 2.5)), false)
		-- ready at 2 + 2.3*0.72 - 0.35 = 3.306
		t.ok(l:fire("Kestrel", 3.31))
		t.eq(l.ammo.Kestrel, 24)
	end)

	t.test("ledger: reload spam and full-mag reload do nothing", function()
		local l = AmmoLedger.new(getStats, LOADOUT, 0.25, 1.2)
		l:equip("Kestrel", 0, 0)
		t.eq(l:reload("Kestrel", 1, 0), false, "full mag")
		l:fire("Kestrel", 1)
		t.ok(l:reload("Kestrel", 2, 0))
		t.eq(l:reload("Kestrel", 2.1, 0), false, "second reload")
	end)

	t.test("ledger: swap cancels a reload before MagIn", function()
		local l = AmmoLedger.new(getStats, LOADOUT, 0.25, 1.2)
		l:equip("Kestrel", 0, 0)
		l:fire("Kestrel", 1)
		l:reload("Kestrel", 2, 0)
		l:equip("Wisp", 2.2, 0)
		l:equip("Kestrel", 2.4, 0)
		t.eq(l.ammo.Kestrel, 24)
		t.eq(l.reloadWeapon, nil)
	end)

	t.test("ledger: reloading a weapon you don't hold is refused", function()
		local l = AmmoLedger.new(getStats, LOADOUT, 0.25, 1.2)
		l:equip("Kestrel", 0, 0)
		t.eq(l:reload("Wisp", 1, 0), false)
	end)

	-- ─── Attachments ────────────────────────────────────────────────────────────
	local BASE = {
		MagSize = 25,
		AdsZoom = 1.25,
		AdsInTime = 0.26,
		AdsOutTime = 0.22,
		DrawTime = 0.6,
		TacticalReload = 2.3,
		EmptyReload = 3.0,
		RecoilScale = 1,
		Damage = 14,
		RPM = 780,
	}

	t.test("attachments: resolve applies set, multiply and mag size", function()
		local w = Attachments.resolve("Kestrel", BASE, {
			Optic = "Optic_Lens2x",
			Barrel = "Barrel_Damper2",
			Mag = "Mag_Ext3",
			Stock = "Stock_Brace1",
		})
		t.eq(w.AdsZoom, 2)
		t.near(w.AdsInTime, 0.26 * 1.08 * 0.9, 1e-9, "ads in")
		t.near(w.RecoilScale, 0.86, 1e-9)
		t.eq(w.MagSize, 32)
		t.near(w.TacticalReload, 2.3 * 0.92, 1e-9)
		t.near(w.DrawTime, 0.54, 1e-9)
		t.eq(w.Reticle, "Chevron")
	end)

	t.test("attachments: never change damage or fire rate", function()
		for id in Attachments.Catalogue do
			local attachment = Attachments.Catalogue[id]
			for key in attachment.Multiply or {} do
				t.ok(key ~= "Damage" and key ~= "RPM" and key ~= "HeadMultiplier", id .. " touches " .. key)
			end
			for key in attachment.Set or {} do
				t.ok(key ~= "Damage" and key ~= "RPM", id .. " sets " .. key)
			end
		end
	end)

	t.test("attachments: base table is not modified", function()
		Attachments.resolve("Kestrel", BASE, { Mag = "Mag_Ext1" })
		t.eq(BASE.MagSize, 25)
	end)

	t.test("attachments: incompatible and bogus entries are dropped", function()
		local clean = Attachments.sanitize("Breaker", {
			Barrel = "Barrel_Damper1", -- Breaker has no barrel slot
			Optic = "Optic_Ranger3x", -- rifle only
			Module = "Module_SnapChoke",
			Stock = "Mag_Ext1", -- wrong slot
			Mag = 42,
		})
		t.eq(clean.Barrel, nil)
		t.eq(clean.Optic, nil)
		t.eq(clean.Module, "Module_SnapChoke")
		t.eq(clean.Stock, nil)
		t.eq(clean.Mag, nil)
		t.eq((Attachments.fits("Kestrel", "Module_SteadyCoil")), false)
	end)

	t.test("attachments: options sorted by tier", function()
		local options = Attachments.optionsFor("Kestrel", "Barrel")
		t.eq(table.concat(options, ","), "Barrel_Damper1,Barrel_Damper2,Barrel_Damper3")
		t.eq(#Attachments.optionsFor("Wisp", "Optic"), 2)
	end)

	t.test("attachments: shotgun mag sizes", function()
		local w = Attachments.resolve(
			"Breaker",
			{ MagSize = 6, TacticalReload = 2.4, EmptyReload = 3.2 },
			{ Mag = "Mag_Ext2" }
		)
		t.eq(w.MagSize, 7)
	end)

	-- ─── HitValidation (server pure checks) ─────────────────────────────────────
	local LAG = {
		MaxRewind = 0.45,
		InterpolationDelay = 0.12,
		ExtraRewindMargin = 0.06,
		PathTolerance = 4,
		FireTimeTolerance = 0.25,
	}
	local NAN = 0 / 0

	t.test("hit validation: NaN and infinity are not numbers", function()
		t.eq(HitValidation.isFinite(NAN), false)
		t.eq(HitValidation.isFinite(math.huge), false)
		t.eq(HitValidation.isFinite("1"), false)
		t.eq(HitValidation.isFinite(1.5), true)
		t.eq(HitValidation.isNumberIn(NAN, 0, 3), false)
		t.eq(HitValidation.isVector(Vector3.new(NAN, 0, 0)), false)
		t.eq(HitValidation.isVector(Vector3.new(1, 2, 3)), true)
	end)

	t.test("hit validation: fire args reject NaN shot id and fire time (G2, G3)", function()
		local dirs = { Vector3.new(0, 0, -1) }
		local origin = Vector3.new(0, 5, 0)
		t.eq((HitValidation.fireArgs(NAN, 10, origin, dirs, 1)), false)
		t.eq((HitValidation.fireArgs(1, NAN, origin, dirs, 1)), false)
		t.eq((HitValidation.fireArgs(1.5, 10, origin, dirs, 1)), false)
		t.eq((HitValidation.fireArgs(1, 10, origin, dirs, 2)), false, "pellet count")
		t.eq((HitValidation.fireArgs(1, 10, origin, { Vector3.new(0, 0, -2) }, 1)), false, "not unit")
		t.eq((HitValidation.fireArgs(1, 10, origin, dirs, 1)), true)
	end)

	t.test("hit validation: old fire times are clamped, so rewind stays within MaxRewind (B5)", function()
		local now, ping = 100, 0.1
		-- A claim 0.9 s in the past is accepted (lagging client) but recorded later.
		local ok, recorded = HitValidation.fireTime(now - 0.9, now, ping, LAG)
		t.eq(ok, true)
		t.near(recorded, now - ping - LAG.FireTimeTolerance, 1e-9)
		-- The earliest moment the server would look at for a 0 s flight:
		local window = HitValidation.rewindWindow(ping, ping, LAG)
		t.ok(recorded - window >= now - ping - LAG.FireTimeTolerance - LAG.MaxRewind - 1e-9, "rewind bounded")
		-- A normal timestamp is kept as is.
		local _, normal = HitValidation.fireTime(now - 0.08, now, ping, LAG)
		t.near(normal, now - 0.08, 1e-9)
		-- Future and very old timestamps are refused.
		t.eq((HitValidation.fireTime(now + 1, now, ping, LAG)), false)
		t.eq((HitValidation.fireTime(now - 5, now, ping, LAG)), false)
	end)

	t.test("hit validation: hit args refuse NaN flight time and reused pellets (G1)", function()
		local pos = Vector3.new(0, 5, -50)
		local used = {}
		t.eq((HitValidation.hitArgs({ 1, 1, nil, pos, NAN }, 1, used, 3)), false, "NaN flight")
		t.eq((HitValidation.hitArgs({ 1, 1, nil, pos, -0.1 }, 1, used, 3)), false, "negative")
		t.eq((HitValidation.hitArgs({ 1, 1, nil, pos, 4 }, 1, used, 3)), false, "too long")
		t.eq((HitValidation.hitArgs({ 1, 2, nil, pos, 0.1 }, 1, used, 3)), false, "pellet out of range")
		t.eq((HitValidation.hitArgs({ 1, NAN, nil, pos, 0.1 }, 1, used, 3)), false, "NaN pellet")
		t.eq((HitValidation.hitArgs({ 1, 1, nil, pos, 0.1 }, 1, used, 3)), true)
		used[1] = true
		t.eq((HitValidation.hitArgs({ 1, 1, nil, pos, 0.1 }, 1, used, 3)), false, "reused")
	end)

	t.test("hit validation: path error follows the bullet drop", function()
		local origin = Vector3.new(0, 10, 0)
		local velocity = Vector3.new(0, 0, -100)
		-- After 1 s with gravity 20: 100 forward, 10 down.
		local onPath = HitValidation.pathError(origin, velocity, 20, 1, Vector3.new(0, 0, -100))
		t.near(onPath, 0, 1e-9)
		local off = HitValidation.pathError(origin, velocity, 20, 1, Vector3.new(0, 10, -100))
		t.near(off, 10, 1e-9)
	end)

	t.test("hit validation: rewind window is capped and muzzle speed clamped", function()
		t.near(HitValidation.rewindWindow(0.05, nil, LAG), 0.05 + 0.12 + 0.06, 1e-9)
		t.near(HitValidation.rewindWindow(0.8, 0.8, LAG), 0.45, 1e-9)
		t.near(HitValidation.muzzleAllowance(7, 1e6, 0.1), 7 + 100 * 0.2, 1e-9)
	end)
end
