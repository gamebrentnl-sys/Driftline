-- RemoteGuard: the shared argument validators and rate limiter every remote
-- handler uses (networking audit, PR 19). Hostile inputs: NaN, infinity,
-- wrong types, sparse tables, huge vectors, floods.
local roblox = require("@lune/roblox")
local Vector3 = roblox.Vector3

return function(t, place)
	local G = place.require(place.find("ServerScriptService.Server.Security.RemoteGuard"))
	local NAN, INF = 0 / 0, math.huge

	t.test("isFiniteNumber refuses NaN, ±inf and non-numbers", function()
		t.eq(G.isFiniteNumber(1.5), true)
		t.eq(G.isFiniteNumber(0), true)
		for _, bad in { NAN, INF, -INF, "1", true, {}, nil :: any } do
			t.eq(G.isFiniteNumber(bad), false, `rejects {tostring(bad)}`)
		end
	end)

	t.test("isNumberIn and isInteger respect bounds", function()
		t.eq(G.isNumberIn(0.5, 0, 1), true)
		t.eq(G.isNumberIn(1.0001, 0, 1), false)
		t.eq(G.isNumberIn(NAN, 0, 1), false, "NaN never passes a range (G1/G2 class)")
		t.eq(G.isInteger(3, 1, 5), true)
		t.eq(G.isInteger(3.5), false)
		t.eq(G.isInteger(0, 1), false)
		t.eq(G.isInteger(6, nil, 5), false)
		t.eq(G.isInteger(INF), false)
	end)

	t.test("vectors: finite, bounded, unit", function()
		t.eq(G.isFiniteVector(Vector3.new(1, 2, 3)), true)
		t.eq(G.isFiniteVector(Vector3.new(NAN, 0, 0)), false)
		t.eq(G.isFiniteVector(Vector3.new(INF, 0, 0)), false)
		t.eq(G.isFiniteVector(Vector3.new(2e6, 0, 0)), false, "default 1e6 cap")
		t.eq(G.isFiniteVector(Vector3.new(50, 0, 0), 10), false)
		t.eq(G.isFiniteVector({ X = 1, Y = 2, Z = 3 }), false, "tables are not vectors")
		t.eq(G.isUnitVector(Vector3.new(0, 0, -1)), true)
		t.eq(G.isUnitVector(Vector3.new(0, 0, -2)), false)
	end)

	t.test("strings and sets", function()
		t.eq(G.isShortString("Kestrel", 32), true)
		t.eq(G.isShortString(string.rep("x", 33), 32), false)
		t.eq(G.isShortString(5, 32), false)
		t.eq(G.isOneOf("Jump", { Jump = true }), true)
		t.eq(G.isOneOf("Slide", { "Jump", "Slide" }), true)
		t.eq(G.isOneOf("Fly", { "Jump", "Slide" }), false)
		t.eq(G.isOneOf(nil, { "Jump" }), false)
	end)

	t.test("isArray refuses sparse, keyed and oversized tables", function()
		t.eq(G.isArray({ 1, 2, 3 }, 8), true)
		t.eq(G.isArray({}, 8), true)
		t.eq(G.isArray({ 1, 2, 3 }, 2), false, "too long")
		t.eq(G.isArray({ 1, nil, 3 } :: any, 8), false, "holes")
		t.eq(G.isArray({ a = 1 }, 8), false, "string keys")
		t.eq(G.isArray({ [1] = 1, [1.5] = 2 }, 8), false, "fractional keys")
		t.eq(G.isArray("abc", 8), false)
	end)

	t.test("rate limiter: burst, refill, per-key buckets, forget", function()
		local now = 0
		local limiter = G.newLimiter(2, 3, function()
			return now
		end)
		for i = 1, 3 do
			t.eq(limiter:allow("a"), true, `burst {i}`)
		end
		t.eq(limiter:allow("a"), false, "burst spent")
		t.eq(limiter:allow("b"), true, "other key has its own bucket")
		now = 0.5 -- 2/s refills one token
		t.eq(limiter:allow("a"), true)
		t.eq(limiter:allow("a"), false)
		now = 100
		for _ = 1, 3 do
			limiter:allow("a")
		end
		t.eq(limiter:allow("a"), false, "refill never exceeds burst")
		limiter:forget("a")
		t.eq(limiter:allow("a"), true, "forgotten key starts full")
		t.eq(limiter:allow("b", 5), false, "cost above burst never passes")
	end)

	t.test("reject counts and never throws, even for odd players", function()
		G.resetStats()
		G.reject(nil, "Fire", "bad direction")
		G.reject("not a player", "Fire", "bad direction")
		G.reject(nil, "Hit", "unknown shot")
		local stats = G.stats()
		t.eq(stats["Fire: bad direction"], 2)
		t.eq(stats["Hit: unknown shot"], 1)
		G.forgetPlayer("not a player")
		G.resetStats()
		t.eq(next(G.stats()), nil)
	end)
end
