--[[
	SelfTest

	Regression tests for RemoteGuard and MovementCheck. They run on the server
	in Studio when Workspace has the boolean attribute DriftlineSecurityTests set
	to true (see docs/NETWORK_SECURITY.md, "Studio test procedure"). Results go
	to the Output window as one PASS/FAIL line per test and a summary.

	Pure logic only: no players needed.
]]

local RemoteGuard = require(script.Parent.RemoteGuard)
local MovementCheck = require(script.Parent.MovementCheck)
local SecurityConfig = require(script.Parent.SecurityConfig)

local SelfTest = {}

type Case = { name: string, run: () -> () }

local cases: { Case } = {}

local function test(name: string, run: () -> ())
	table.insert(cases, { name = name, run = run })
end

local function expect(value: boolean, message: string)
	if not value then
		error(message, 2)
	end
end

local NAN = 0 / 0
local INF = math.huge

-- ─── Validators ─────────────────────────────────────────────────────────────
test("isFiniteNumber rejects NaN, inf and non-numbers", function()
	expect(RemoteGuard.isFiniteNumber(1.5), "1.5")
	expect(not RemoteGuard.isFiniteNumber(NAN), "NaN")
	expect(not RemoteGuard.isFiniteNumber(INF), "inf")
	expect(not RemoteGuard.isFiniteNumber(-INF), "-inf")
	expect(not RemoteGuard.isFiniteNumber("1"), "string")
	expect(not RemoteGuard.isFiniteNumber(nil), "nil")
end)

test("isNumberIn and isInteger respect ranges", function()
	expect(RemoteGuard.isNumberIn(5, 0, 10), "5 in 0..10")
	expect(not RemoteGuard.isNumberIn(11, 0, 10), "11")
	expect(not RemoteGuard.isNumberIn(NAN, 0, 10), "NaN in range")
	expect(RemoteGuard.isInteger(3, 1, 3), "3")
	expect(not RemoteGuard.isInteger(2.5), "2.5")
	expect(not RemoteGuard.isInteger(0, 1), "0 below min")
	expect(not RemoteGuard.isInteger(NAN), "NaN integer")
end)

test("isFiniteVector and isUnitVector", function()
	expect(RemoteGuard.isFiniteVector(Vector3.new(1, 2, 3)), "plain vector")
	expect(not RemoteGuard.isFiniteVector(Vector3.new(NAN, 0, 0)), "NaN vector")
	expect(not RemoteGuard.isFiniteVector(Vector3.new(INF, 0, 0)), "inf vector")
	expect(not RemoteGuard.isFiniteVector(Vector3.new(2e6, 0, 0)), "huge vector")
	expect(not RemoteGuard.isFiniteVector(CFrame.new()), "CFrame")
	expect(RemoteGuard.isUnitVector(Vector3.new(0, 0, -1)), "unit")
	expect(not RemoteGuard.isUnitVector(Vector3.new(0, 0, -2)), "length 2")
end)

test("isOneOf accepts dictionary keys and list values only", function()
	local requests = { Jump = "Jump", Landed = "Landed" }
	expect(RemoteGuard.isOneOf("Jump", requests), "Jump")
	expect(not RemoteGuard.isOneOf("Fly", requests), "Fly")
	expect(not RemoteGuard.isOneOf(nil, requests), "nil")
	expect(RemoteGuard.isOneOf("b", { "a", "b" }), "list value")
end)

test("isArray rejects hash keys and long tables", function()
	expect(RemoteGuard.isArray({ 1, 2, 3 }, 3), "array of 3")
	expect(not RemoteGuard.isArray({ 1, 2, 3 }, 2), "too long")
	local mixed: { [any]: number } = { 1 }
	mixed.x = 2
	expect(not RemoteGuard.isArray(mixed, 5), "mixed")
	expect(not RemoteGuard.isArray("abc", 5), "string")
end)

test("isShortString", function()
	expect(RemoteGuard.isShortString("Kestrel", 32), "short")
	expect(not RemoteGuard.isShortString(string.rep("a", 33), 32), "too long")
	expect(not RemoteGuard.isShortString(5, 32), "number")
end)

-- ─── Rate limiter ───────────────────────────────────────────────────────────
test("limiter allows a burst, then refills at its rate", function()
	local t = 0
	local limiter = RemoteGuard.newLimiter(2, 3, function()
		return t
	end)
	for i = 1, 3 do
		expect(limiter:allow("p"), "burst " .. i)
	end
	expect(not limiter:allow("p"), "4th in the same instant")
	t = 0.5 -- one token back at 2/s
	expect(limiter:allow("p"), "refilled one")
	expect(not limiter:allow("p"), "only one refilled")
	expect(limiter:allow("other"), "keys are separate")
	limiter:forget("p")
	expect(limiter:allow("p"), "forget resets")
end)

-- ─── Movement check ─────────────────────────────────────────────────────────
local CONFIG = SecurityConfig.Movement

-- Builds samples every 0.1 s moving at `velocity` (studs/s).
local function path(velocity: Vector3, seconds: number): { MovementCheck.Sample }
	local samples = {}
	local steps = math.floor(seconds / 0.1 + 0.5)
	for i = 0, steps do
		local t = i * 0.1
		table.insert(samples, { t = t, position = velocity * t })
	end
	return samples
end

test("sprint, slide cap, dash and gate boost pass", function()
	for _, speed in { 20, 42, 46, 50, 80 } do
		local verdict = MovementCheck.evaluate(path(Vector3.new(speed, 0, 0), 1.2), CONFIG)
		expect(verdict.ok, "speed " .. speed .. " flagged")
	end
end)

test("falling fast is never flagged", function()
	local verdict = MovementCheck.evaluate(path(Vector3.new(0, -300, 0), 1.2), CONFIG)
	expect(verdict.ok, "falling flagged")
end)

test("wall climb and ability lift pass", function()
	local verdict = MovementCheck.evaluate(path(Vector3.new(10, 40, 0), 1.2), CONFIG)
	expect(verdict.ok, "climb flagged")
end)

test("horizontal speed hack is flagged", function()
	local verdict = MovementCheck.evaluate(path(Vector3.new(150, 0, 0), 1.2), CONFIG)
	expect(not verdict.ok and verdict.reason == "horizontal speed", "150 studs/s not flagged")
end)

test("flying up is flagged", function()
	local verdict = MovementCheck.evaluate(path(Vector3.new(0, 120, 0), 1.2), CONFIG)
	expect(not verdict.ok and verdict.reason == "upward speed", "120 up not flagged")
end)

test("one-sample teleport is flagged with extra weight", function()
	local samples = path(Vector3.new(10, 0, 0), 0.5)
	table.insert(samples, { t = 0.6, position = Vector3.new(500, 0, 0) })
	local verdict = MovementCheck.evaluate(samples, CONFIG)
	expect(not verdict.ok and verdict.reason == "teleport" and verdict.weight == 3, "teleport")
end)

test("a short burst of delayed packets is tolerated", function()
	-- Nothing for 0.4 s, then the position catches up (network hitch) at 40 studs/s.
	local samples = {}
	for i = 0, 12 do
		local t = i * 0.1
		local x = if t < 0.4 then 0 elseif t < 0.5 then 40 * 0.5 else 40 * t
		table.insert(samples, { t = t, position = Vector3.new(x, 0, 0) })
	end
	expect(MovementCheck.evaluate(samples, CONFIG).ok, "hitch flagged")
end)

test("trim and decay", function()
	local samples = path(Vector3.new(1, 0, 0), 2)
	MovementCheck.trim(samples, 2, 1)
	expect(samples[1].t >= 1 - 1e-6, "old samples kept")
	expect(MovementCheck.decay(1, 10, 0.5) == 0, "decay floors at 0")
end)

test("observed speed matches the real speed", function()
	local speed = MovementCheck.horizontalSpeed(path(Vector3.new(30, -50, 0), 1), 0.3)
	expect(speed ~= nil and math.abs(speed - 30) < 0.01, "speed " .. tostring(speed))
end)

-- ─── Ping ───────────────────────────────────────────────────────────────────
test("ping validation refuses hostile payloads", function()
	local PingValidation = require(script.Parent.Parent.Ping.PingValidation)
	local ctx = {
		alive = true,
		downed = false,
		skydiving = false,
		matchEnding = false,
		squadId = 1,
		allowSolo = false,
		headPos = Vector3.zero,
		resolveTarget = function()
			return nil
		end,
	}
	local function place(extra: { [string]: any })
		local payload = { op = "Place", kind = "Going", pos = Vector3.new(0, 0, -50), clientId = 1 }
		for key, value in extra do
			payload[key] = value
		end
		return PingValidation.validatePlace(payload, ctx)
	end
	expect(place({}) ~= nil, "clean ping accepted")
	expect(place({ pos = Vector3.new(NAN, 0, 0) }) == nil, "NaN position")
	expect(place({ pos = Vector3.new(1e6, 0, 0) }) == nil, "far position")
	expect(place({ kind = "Nope" }) == nil, "unknown kind")
	expect(place({ kind = "Help" }) == nil, "Help while not downed")
	expect(place({ kind = "Item" }) == nil, "Item without target")
	expect(place({ clientId = NAN }) == nil, "NaN client id")
	expect(select(1, PingValidation.opOf("x")) == nil, "string payload")
end)

function SelfTest.run(): (number, number)
	local passed, failed = 0, 0
	for _, case in cases do
		local ok, err = pcall(case.run)
		if ok then
			passed += 1
			print("[SecurityTest] PASS " .. case.name)
		else
			failed += 1
			warn("[SecurityTest] FAIL " .. case.name .. ": " .. tostring(err))
		end
	end
	local summary = string.format("[SecurityTest] %d passed, %d failed", passed, failed)
	if failed > 0 then
		warn(summary)
	else
		print(summary)
	end
	return passed, failed
end

return SelfTest
