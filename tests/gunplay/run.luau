--[[
	Headless unit tests for the pure gunplay modules: the weapon state machine,
	the server ammo ledger (anti-exploit rules) and the attachment framework.
	Also covers the server's pure hit checks (HitValidation).
	Run from the repo root with a Luau runner that provides require_file:
	  luaurunner tests/gunplay/run.luau
	Stats below mirror GunplayConfig (that file uses Roblox types, so it can't
	load headless).
]]

local T = require_file("tests/gunplay/TestKit.luau")
require_file("tests/gunplay/Vector3Shim.luau")
local HitValidation = require_file("src/server/Gunplay/HitValidation.luau")
local WeaponStateMachine = require_file("src/shared/Gunplay/WeaponStateMachine.luau")
local AmmoLedger = require_file("src/shared/Gunplay/AmmoLedger.luau")
local Attachments = require_file("src/shared/Gunplay/Attachments.luau")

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
T.test("equip draws, then becomes Idle after DrawTime", function()
	local m = newMachine()
	T.truthy(m:equip("Kestrel", 0))
	T.eq(m.state, "Equipping")
	T.eq((m:fire(0.3)), false, "fire while drawing")
	m:update(0.59)
	T.eq(m.state, "Equipping")
	m:update(0.6)
	T.eq(m.state, "Idle")
end)

T.test("each shot uses exactly one round and empty mag refuses", function()
	local m, events = newMachine()
	m:equip("Breaker", 0)
	m:update(1)
	for _ = 1, 6 do
		T.truthy(m:fire(1), "shot")
	end
	T.eq(m.ammo.Breaker, 0)
	local ok, reason = m:fire(2)
	T.eq(ok, false)
	T.eq(reason, "empty")
	T.eq(count(events, "Fire"), 6)
	T.eq(count(events, "Empty"), 1)
end)

T.test("duplicate reload is refused", function()
	local m = newMachine()
	m:equip("Kestrel", 0)
	m:update(1)
	m:fire(1)
	T.truthy(m:reload(1))
	local ok, reason = m:reload(1.1)
	T.eq(ok, false)
	T.eq(reason, "already reloading")
end)

T.test("reload with a full mag is refused", function()
	local m = newMachine()
	m:equip("Kestrel", 0)
	m:update(1)
	local ok, reason = m:reload(1)
	T.eq(ok, false)
	T.eq(reason, "full")
end)

T.test("tactical reload grants ammo once, at MagIn, with markers in order", function()
	local m, events = newMachine()
	m:equip("Kestrel", 0)
	m:update(1)
	m:fire(1)
	m:fire(1.1)
	m:reload(2)
	T.eq(m.ammo.Kestrel, 23)
	m:update(2 + 2.3 * 0.71)
	T.eq(m.ammo.Kestrel, 23, "before MagIn")
	m:update(2 + 2.3 * 0.73)
	T.eq(m.ammo.Kestrel, 25, "after MagIn")
	m:update(2 + 2.3)
	T.eq(m.state, "Idle")
	local markers = {}
	for _, e in events do
		if e.name == "ReloadMarker" then
			table.insert(markers, e.data.marker)
		end
	end
	T.eq(table.concat(markers, ","), "MagOut,MagIn,Done")
end)

T.test("empty reload is slower and has a Charge marker", function()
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
	T.eq(start.empty, true)
	T.eq(start.duration, 3.2)
	m:update(2 + 3.2)
	T.eq(m.ammo.Breaker, 6)
	local markers = {}
	for _, e in events do
		if e.name == "ReloadMarker" then
			table.insert(markers, e.data.marker)
		end
	end
	T.eq(table.concat(markers, ","), "MagOut,MagIn,Charge,Done")
end)

T.test("swap during reload before MagIn gives no ammo", function()
	local m, events = newMachine()
	m:equip("Kestrel", 0)
	m:update(1)
	m:fire(1)
	m:reload(2)
	m:update(2.5)
	m:equip("Wisp", 2.6)
	T.eq(m.ammo.Kestrel, 24)
	T.eq(count(events, "ReloadInterrupted"), 1)
	m:equip("Kestrel", 3)
	m:update(10)
	T.eq(m.ammo.Kestrel, 24, "no ammo appears later")
end)

T.test("swap after MagIn keeps the ammo", function()
	local m = newMachine()
	m:equip("Kestrel", 0)
	m:update(1)
	m:fire(1)
	m:reload(2)
	m:update(2 + 2.3 * 0.8)
	m:equip("Wisp", 2 + 2.3 * 0.8)
	T.eq(m.ammo.Kestrel, 25)
end)

T.test("death during reload cancels it and blocks firing", function()
	local m, events = newMachine()
	m:equip("Kestrel", 0)
	m:update(1)
	m:fire(1)
	m:reload(2)
	m:disable("Death")
	T.eq(m.state, "Disabled")
	T.eq(count(events, "ReloadInterrupted"), 1)
	T.eq((m:fire(2.1)), false)
	m:update(10)
	T.eq(m.ammo.Kestrel, 24)
end)

T.test("disable then enable re-draws the same weapon", function()
	local m = newMachine()
	m:equip("Wisp", 0)
	m:update(1)
	m:disable("Mantle")
	m:enable(2)
	T.eq(m.state, "Equipping")
	T.eq(m.weaponId, "Wisp")
	m:update(2.35)
	T.eq(m.state, "Idle")
end)

T.test("equip while disabled is remembered", function()
	local m = newMachine()
	m:equip("Wisp", 0)
	m:update(1)
	m:disable("Mantle")
	T.eq((m:equip("Breaker", 1.5)), false)
	m:enable(2)
	T.eq(m.weaponId, "Breaker")
end)

T.test("inspect only from Idle; firing cancels it", function()
	local m, events = newMachine()
	m:equip("Kestrel", 0)
	T.eq((m:inspect(0.1)), false, "inspect while drawing")
	m:update(1)
	T.truthy(m:inspect(1))
	T.eq(m.state, "Inspecting")
	T.truthy(m:fire(1.2))
	T.eq(m.state, "Firing")
	local ended
	for _, e in events do
		if e.name == "InspectEnd" then
			ended = e.data
		end
	end
	T.eq(ended.interrupted, true)
end)

T.test("inspect ends on its own", function()
	local m = newMachine()
	m:equip("Kestrel", 0)
	m:update(1)
	m:inspect(1)
	m:update(1 + 2.7)
	T.eq(m.state, "Idle")
end)

T.test("reload cancels inspect", function()
	local m = newMachine()
	m:equip("Kestrel", 0)
	m:update(1)
	m:fire(1)
	m:stopFire()
	m:inspect(1.5)
	T.truthy(m:reload(1.6))
	T.eq(m.state, "Reloading")
end)

T.test("setAmmo clamps to the magazine", function()
	local m = newMachine()
	m:equip("Kestrel", 0)
	m:setAmmo("Kestrel", 99)
	T.eq(m.ammo.Kestrel, 25)
	m:setAmmo("Kestrel", -4)
	T.eq(m.ammo.Kestrel, 0)
end)

-- ─── Server ammo ledger ─────────────────────────────────────────────────────
local LOADOUT = { "Kestrel", "Wisp", "Breaker" }

T.test("ledger: fire during draw is refused", function()
	local l = AmmoLedger.new(getStats, LOADOUT, 0.25, 1.2)
	l:equip("Kestrel", 10, 0.1) -- ready at 10 + 0.6 - 0.25 - 0.1 = 10.25
	local ok, reason = l:fire("Kestrel", 10.1)
	T.eq(ok, false)
	T.eq(reason, "still drawing")
	T.truthy(l:fire("Kestrel", 10.26), "allowed after draw minus tolerance")
end)

T.test("ledger: unequipped weapon can't fire", function()
	local l = AmmoLedger.new(getStats, LOADOUT, 0.25, 1.2)
	local ok, reason = l:fire("Wisp", 5)
	T.eq(ok, false)
	T.eq(reason, "not equipped")
end)

T.test("ledger: magazine can't be overdrawn", function()
	local l = AmmoLedger.new(getStats, LOADOUT, 0.25, 1.2)
	l:equip("Breaker", 0, 0)
	local t = 1
	local fired = 0
	for _ = 1, 10 do
		if l:fire("Breaker", t) then
			fired += 1
		end
		t += 1.2
	end
	T.eq(fired, 6)
end)

T.test("ledger: fire rate cap", function()
	local l = AmmoLedger.new(getStats, LOADOUT, 0.25, 1.2)
	l:equip("Kestrel", 0, 0)
	local fired = 0
	for i = 1, 25 do
		if l:fire("Kestrel", 1 + i * 0.001) then -- 25 shots in 25 ms
			fired += 1
		end
	end
	T.eq(fired, math.floor(780 / 60 * 1.2) + 2)
end)

T.test("ledger: honest automatic fire is never refused", function()
	local l = AmmoLedger.new(getStats, LOADOUT, 0.25, 1.2)
	l:equip("Wisp", 0, 0)
	local interval = 60 / 1000
	for i = 0, 21 do
		local jitter = if i % 3 == 0 then 0.02 else -0.01 -- network bunching
		T.truthy(l:fire("Wisp", 1 + i * interval + jitter), "shot " .. i)
	end
end)

T.test("ledger: no fire mid-reload, ammo after MagIn", function()
	local l = AmmoLedger.new(getStats, LOADOUT, 0.25, 1.2)
	l:equip("Kestrel", 0, 0)
	l:fire("Kestrel", 1)
	T.truthy(l:reload("Kestrel", 2, 0.1))
	T.eq((l:fire("Kestrel", 2.5)), false)
	-- ready at 2 + 2.3*0.72 - 0.35 = 3.306
	T.truthy(l:fire("Kestrel", 3.31))
	T.eq(l.ammo.Kestrel, 24)
end)

T.test("ledger: reload spam and full-mag reload do nothing", function()
	local l = AmmoLedger.new(getStats, LOADOUT, 0.25, 1.2)
	l:equip("Kestrel", 0, 0)
	T.eq(l:reload("Kestrel", 1, 0), false, "full mag")
	l:fire("Kestrel", 1)
	T.truthy(l:reload("Kestrel", 2, 0))
	T.eq(l:reload("Kestrel", 2.1, 0), false, "second reload")
end)

T.test("ledger: swap cancels a reload before MagIn", function()
	local l = AmmoLedger.new(getStats, LOADOUT, 0.25, 1.2)
	l:equip("Kestrel", 0, 0)
	l:fire("Kestrel", 1)
	l:reload("Kestrel", 2, 0)
	l:equip("Wisp", 2.2, 0)
	l:equip("Kestrel", 2.4, 0)
	T.eq(l.ammo.Kestrel, 24)
	T.eq(l.reloadWeapon, nil)
end)

T.test("ledger: reloading a weapon you don't hold is refused", function()
	local l = AmmoLedger.new(getStats, LOADOUT, 0.25, 1.2)
	l:equip("Kestrel", 0, 0)
	T.eq(l:reload("Wisp", 1, 0), false)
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

T.test("attachments: resolve applies set, multiply and mag size", function()
	local w = Attachments.resolve("Kestrel", BASE, {
		Optic = "Optic_Lens2x",
		Barrel = "Barrel_Damper2",
		Mag = "Mag_Ext3",
		Stock = "Stock_Brace1",
	})
	T.eq(w.AdsZoom, 2)
	T.near(w.AdsInTime, 0.26 * 1.08 * 0.9, 1e-9, "ads in")
	T.near(w.RecoilScale, 0.86, 1e-9)
	T.eq(w.MagSize, 32)
	T.near(w.TacticalReload, 2.3 * 0.92, 1e-9)
	T.near(w.DrawTime, 0.54, 1e-9)
	T.eq(w.Reticle, "Chevron")
end)

T.test("attachments: never change damage or fire rate", function()
	for id in Attachments.Catalogue do
		local attachment = Attachments.Catalogue[id]
		for key in attachment.Multiply or {} do
			T.truthy(key ~= "Damage" and key ~= "RPM" and key ~= "HeadMultiplier", id .. " touches " .. key)
		end
		for key in attachment.Set or {} do
			T.truthy(key ~= "Damage" and key ~= "RPM", id .. " sets " .. key)
		end
	end
end)

T.test("attachments: base table is not modified", function()
	Attachments.resolve("Kestrel", BASE, { Mag = "Mag_Ext1" })
	T.eq(BASE.MagSize, 25)
end)

T.test("attachments: incompatible and bogus entries are dropped", function()
	local clean = Attachments.sanitize("Breaker", {
		Barrel = "Barrel_Damper1", -- Breaker has no barrel slot
		Optic = "Optic_Ranger3x", -- rifle only
		Module = "Module_SnapChoke",
		Stock = "Mag_Ext1", -- wrong slot
		Mag = 42,
	})
	T.eq(clean.Barrel, nil)
	T.eq(clean.Optic, nil)
	T.eq(clean.Module, "Module_SnapChoke")
	T.eq(clean.Stock, nil)
	T.eq(clean.Mag, nil)
	T.eq((Attachments.fits("Kestrel", "Module_SteadyCoil")), false)
end)

T.test("attachments: options sorted by tier", function()
	local options = Attachments.optionsFor("Kestrel", "Barrel")
	T.eq(table.concat(options, ","), "Barrel_Damper1,Barrel_Damper2,Barrel_Damper3")
	T.eq(#Attachments.optionsFor("Wisp", "Optic"), 2)
end)

T.test("attachments: shotgun mag sizes", function()
	local w = Attachments.resolve(
		"Breaker",
		{ MagSize = 6, TacticalReload = 2.4, EmptyReload = 3.2 },
		{ Mag = "Mag_Ext2" }
	)
	T.eq(w.MagSize, 7)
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

T.test("hit validation: NaN and infinity are not numbers", function()
	T.eq(HitValidation.isFinite(NAN), false)
	T.eq(HitValidation.isFinite(math.huge), false)
	T.eq(HitValidation.isFinite("1"), false)
	T.eq(HitValidation.isFinite(1.5), true)
	T.eq(HitValidation.isNumberIn(NAN, 0, 3), false)
	T.eq(HitValidation.isVector(Vector3.new(NAN, 0, 0)), false)
	T.eq(HitValidation.isVector(Vector3.new(1, 2, 3)), true)
end)

T.test("hit validation: fire args reject NaN shot id and fire time (G2, G3)", function()
	local dirs = { Vector3.new(0, 0, -1) }
	local origin = Vector3.new(0, 5, 0)
	T.eq((HitValidation.fireArgs(NAN, 10, origin, dirs, 1)), false)
	T.eq((HitValidation.fireArgs(1, NAN, origin, dirs, 1)), false)
	T.eq((HitValidation.fireArgs(1.5, 10, origin, dirs, 1)), false)
	T.eq((HitValidation.fireArgs(1, 10, origin, dirs, 2)), false, "pellet count")
	T.eq((HitValidation.fireArgs(1, 10, origin, { Vector3.new(0, 0, -2) }, 1)), false, "not unit")
	T.eq((HitValidation.fireArgs(1, 10, origin, dirs, 1)), true)
end)

T.test("hit validation: old fire times are clamped, so rewind stays within MaxRewind (B5)", function()
	local now, ping = 100, 0.1
	-- A claim 0.9 s in the past is accepted (lagging client) but recorded later.
	local ok, recorded = HitValidation.fireTime(now - 0.9, now, ping, LAG)
	T.eq(ok, true)
	T.near(recorded, now - ping - LAG.FireTimeTolerance, 1e-9)
	-- The earliest moment the server would look at for a 0 s flight:
	local window = HitValidation.rewindWindow(ping, ping, LAG)
	T.truthy(recorded - window >= now - ping - LAG.FireTimeTolerance - LAG.MaxRewind - 1e-9, "rewind bounded")
	-- A normal timestamp is kept as is.
	local _, normal = HitValidation.fireTime(now - 0.08, now, ping, LAG)
	T.near(normal, now - 0.08, 1e-9)
	-- Future and very old timestamps are refused.
	T.eq((HitValidation.fireTime(now + 1, now, ping, LAG)), false)
	T.eq((HitValidation.fireTime(now - 5, now, ping, LAG)), false)
end)

T.test("hit validation: hit args refuse NaN flight time and reused pellets (G1)", function()
	local pos = Vector3.new(0, 5, -50)
	local used = {}
	T.eq((HitValidation.hitArgs({ 1, 1, nil, pos, NAN }, 1, used, 3)), false, "NaN flight")
	T.eq((HitValidation.hitArgs({ 1, 1, nil, pos, -0.1 }, 1, used, 3)), false, "negative")
	T.eq((HitValidation.hitArgs({ 1, 1, nil, pos, 4 }, 1, used, 3)), false, "too long")
	T.eq((HitValidation.hitArgs({ 1, 2, nil, pos, 0.1 }, 1, used, 3)), false, "pellet out of range")
	T.eq((HitValidation.hitArgs({ 1, NAN, nil, pos, 0.1 }, 1, used, 3)), false, "NaN pellet")
	T.eq((HitValidation.hitArgs({ 1, 1, nil, pos, 0.1 }, 1, used, 3)), true)
	used[1] = true
	T.eq((HitValidation.hitArgs({ 1, 1, nil, pos, 0.1 }, 1, used, 3)), false, "reused")
end)

T.test("hit validation: path error follows the bullet drop", function()
	local origin = Vector3.new(0, 10, 0)
	local velocity = Vector3.new(0, 0, -100)
	-- After 1 s with gravity 20: 100 forward, 10 down.
	local onPath = HitValidation.pathError(origin, velocity, 20, 1, Vector3.new(0, 0, -100))
	T.near(onPath, 0, 1e-9)
	local off = HitValidation.pathError(origin, velocity, 20, 1, Vector3.new(0, 10, -100))
	T.near(off, 10, 1e-9)
end)

T.test("hit validation: rewind window is capped and muzzle speed clamped", function()
	T.near(HitValidation.rewindWindow(0.05, nil, LAG), 0.05 + 0.12 + 0.06, 1e-9)
	T.near(HitValidation.rewindWindow(0.8, 0.8, LAG), 0.45, 1e-9)
	T.near(HitValidation.muzzleAllowance(7, 1e6, 0.1), 7 + 100 * 0.2, 1e-9)
end)

if not T.report() then
	error("tests failed")
end
