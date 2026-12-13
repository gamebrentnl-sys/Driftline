-- Ping system: gesture classifier, wheel/edge maths, validation, slots, data checks.
local roblox = require("@lune/roblox")
local Vector2 = roblox.Vector2
local Vector3 = roblox.Vector3
local FakeRandom = require("../lib/FakeRandom")

return function(t, place)
	local function shared(name)
		return place.require(place.find("ReplicatedStorage.Shared.Ping." .. name))
	end
	local PingConfig = shared("PingConfig")
	local PingKinds = shared("PingKinds")
	local PingMath = shared("PingMath")
	local PingGesture = shared("PingGesture")
	local PingSlots = shared("PingSlots")
	local PingLines = shared("PingLines")
	local PingValidation = place.require(place.find("ServerScriptService.Server.Ping.PingValidation"))
	local RemoteGuard = place.require(place.find("ServerScriptService.Server.Security.RemoteGuard"))
	local Legends = place.require(place.find("ReplicatedStorage.Shared.Abilities.Legends"))

	-- ─── PingGesture ────────────────────────────────────────────────────────
	t.test("gesture: quick press and release is a Tap", function()
		local g = PingGesture.new(PingConfig.Gesture)
		g:press(0)
		t.eq(g:update(0.1), nil)
		t.eq(g:release(0.1), "Tap")
	end)

	t.test("gesture: hold opens the wheel exactly once, release selects", function()
		local g = PingGesture.new(PingConfig.Gesture)
		g:press(0)
		t.eq(g:update(0.1), nil)
		t.eq(g:update(0.23), "OpenWheel")
		t.eq(g:update(0.3), nil)
		t.eq(g:release(0.5), "WheelSelect")
	end)

	t.test("gesture: second tap inside the window is a DoubleTap", function()
		local g = PingGesture.new(PingConfig.Gesture)
		g:press(0)
		t.eq(g:release(0.05), "Tap")
		t.ok(g:isSecondTap(0.2), "within window")
		g:press(0.2)
		t.eq(g:release(0.25), "DoubleTap")
		-- a third tap is a fresh first tap
		g:press(0.3)
		t.eq(g:release(0.35), "Tap")
	end)

	t.test("gesture: a slow second tap is a plain Tap", function()
		local g = PingGesture.new(PingConfig.Gesture)
		g:press(0)
		t.eq(g:release(0.05), "Tap")
		t.ok(not g:isSecondTap(0.5), "outside window")
		g:press(0.4)
		t.eq(g:release(0.45), "Tap")
	end)

	t.test("gesture: reset clears everything", function()
		local g = PingGesture.new(PingConfig.Gesture)
		g:press(0)
		g:release(0.05)
		g:reset()
		t.ok(not g:isSecondTap(0.1), "forgotten")
		t.eq(g:release(0.2), nil)
	end)

	-- ─── PingMath ───────────────────────────────────────────────────────────
	t.test("wheelSector picks 8 sectors clockwise from the top", function()
		for sector = 0, 7 do
			local angle = math.rad(sector * 45)
			for _, wobble in { -20, 0, 20 } do
				local a = angle + math.rad(wobble)
				local offset = Vector2.new(math.sin(a), -math.cos(a)) * 100
				t.eq(PingMath.wheelSector(offset, 8, 28), sector)
			end
		end
	end)

	t.test("wheelSector: deadzone and the 4-sector wheel", function()
		t.eq(PingMath.wheelSector(Vector2.new(5, 5), 8, 28), nil)
		t.eq(PingMath.wheelSector(Vector2.new(0, -100), 4, 28), 0)
		t.eq(PingMath.wheelSector(Vector2.new(100, 0), 4, 28), 1)
		t.eq(PingMath.wheelSector(Vector2.new(0, 100), 4, 28), 2)
		t.eq(PingMath.wheelSector(Vector2.new(-100, 0), 4, 28), 3)
		-- stick input scaled by 100 with a 0.35 deadzone
		t.eq(PingMath.wheelSector(Vector2.new(0, -0.2) * 100, 8, 35), nil)
		t.eq(PingMath.wheelSector(Vector2.new(0, -0.9) * 100, 8, 35), 0)
	end)

	t.test("clampToEdge: on-screen unchanged, off-screen on the edge, behind mirrored", function()
		local viewport = Vector2.new(1920, 1080)
		local inside, onScreen = PingMath.clampToEdge(Vector2.new(900, 500), 10, viewport, 0.06)
		t.ok(onScreen, "on screen")
		t.near(inside.X, 900, 0.001)
		-- far to the right: pinned at the right edge region, arrow points right (90)
		local right, onRight, angle = PingMath.clampToEdge(Vector2.new(5000, 540), 10, viewport, 0.06)
		t.ok(not onRight, "off screen")
		t.ok(right.X > 1700 and right.X < 1920, "right edge " .. tostring(right.X))
		t.near(right.Y, 540, 1)
		t.near(angle, 90, 1)
		-- above: arrow up (0)
		local _, _, up = PingMath.clampToEdge(Vector2.new(960, -4000), 10, viewport, 0.06)
		t.near(up, 0, 1)
		-- below: 180, left: 270
		local _, _, down = PingMath.clampToEdge(Vector2.new(960, 6000), 10, viewport, 0.06)
		t.near(down, 180, 1)
		local _, _, left = PingMath.clampToEdge(Vector2.new(-6000, 540), 10, viewport, 0.06)
		t.near(left, 270, 1)
		-- behind the camera: projected point mirrored, always clamped, never "on screen"
		local behind, onBehind = PingMath.clampToEdge(Vector2.new(960, 540), -5, viewport, 0.06)
		t.ok(not onBehind, "behind is never on screen")
		t.ok(behind.Y > 900, "exactly behind sits at the bottom")
		local behindLeft, _, behindAngle = PingMath.clampToEdge(Vector2.new(1500, 540), -5, viewport, 0.06)
		t.ok(behindLeft.X < 960, "mirrored to the other side")
		t.near(behindAngle, 270, 1)
	end)

	t.test("formatDistance uses 0.28 m per stud, 1 m then 5 m steps", function()
		t.eq(PingMath.formatDistance(100), "28 m") -- 28.0
		t.eq(PingMath.formatDistance(0), "0 m")
		t.eq(PingMath.formatDistance(10), "3 m") -- 2.8
		t.eq(PingMath.formatDistance(500), "140 m")
		t.eq(PingMath.formatDistance(1000), "280 m")
		t.eq(PingMath.formatDistance(412), "115 m") -- 115.36 -> 115
	end)

	-- ─── PingSlots ──────────────────────────────────────────────────────────
	t.test("slots: location replaces, items keep three, buckets are independent", function()
		local slots = PingSlots.new(PingConfig.Slots)
		t.eq(#slots:add("a", "Location", 1), 0)
		t.eq(slots:add("a", "Location", 2)[1], 1)
		t.eq(#slots:add("a", "Enemy", 3), 0)
		for id = 10, 12 do
			t.eq(#slots:add("a", "Item", id), 0)
		end
		t.eq(slots:add("a", "Item", 13)[1], 10)
		t.eq(#slots:add("b", "Location", 20), 0) -- other owner unaffected
		slots:remove(2)
		t.eq(slots:ownerOf(2), nil)
		t.eq(#slots:idsOf("a"), 4) -- enemy + 3 items
		slots:forgetOwner("a")
		t.eq(#slots:idsOf("a"), 0)
	end)

	-- ─── Data ───────────────────────────────────────────────────────────────
	t.test("every kind has lifetime, icon, slot and a context (or is System)", function()
		for id, kind in PingKinds.List do
			t.ok(kind.lifetime > 0, id .. " lifetime")
			t.ok(kind.icon == "Ping" .. id, id .. " icon")
			t.ok(PingConfig.Slots[kind.slot] ~= nil, id .. " slot")
			t.ok(PingKinds.ReplyFor[id] ~= nil, id .. " reply")
			if id ~= "System" then
				t.ok(next(kind.contexts) ~= nil, id .. " context")
			end
		end
	end)

	t.test("every wheel kind exists and is allowed in that wheel's context", function()
		for context, wheel in PingKinds.Wheels do
			for _, id in wheel do
				local kind = PingKinds.List[id]
				t.ok(kind ~= nil, id)
				t.ok(kind.contexts[context] == true, id .. " in " .. context)
			end
		end
		t.eq(#PingKinds.Wheels.Ground, 8)
		t.eq(#PingKinds.Wheels.Skydive, 4)
		t.eq(#PingKinds.Wheels.Downed, 4)
		t.ok(table.find(PingKinds.wheel("Ground", true), "EnemyWasHere") ~= nil, "alternate sector")
	end)

	t.test("every icon id of a ping kind has a drawn definition", function()
		local Icons = place.require(place.find("StarterPlayer.StarterPlayerScripts.Client.Hud.Icons"))
		for _, kind in PingKinds.List do
			t.ok(Icons.has(kind.icon), kind.icon)
		end
	end)

	t.test("every legend has a line for every key, or falls back to Default; no Apex", function()
		for legendId in Legends do
			if type(Legends[legendId]) == "table" and Legends[legendId].id == legendId then
				for key in PingLines.Table.Default do
					t.ok(#PingLines.list(legendId, key) > 0, legendId .. " " .. key)
				end
			end
		end
		for legend, keys in PingLines.Table do
			for key, lines in keys do
				for _, line in lines do
					t.ok(not string.find(string.lower(line), "apex", 1, true), legend .. " " .. key)
				end
			end
		end
	end)

	t.test("lines: pick never repeats back to back; item text is sanitised", function()
		local random = FakeRandom.new(7)
		local last = nil
		for _ = 1, 30 do
			local _, index = PingLines.pick("Kestrel", "Going", random, last)
			t.ok(index ~= last, "repeat")
			last = index
		end
		t.eq(PingLines.format("{item} here.", "<b>Rifle</b>"), "bRifle/b here.")
		t.eq(#PingLines.sanitize(string.rep("x", 500), 32), 32)
		t.eq(PingLines.keyFor("Item", "Weapon"), "Item_Weapon")
		t.eq(PingLines.keyFor("Item", "Nonsense"), "Item")
	end)

	-- ─── PingValidation ─────────────────────────────────────────────────────
	local function ctx(overrides)
		local base = {
			alive = true,
			downed = false,
			skydiving = false,
			matchEnding = false,
			squadId = 1,
			allowSolo = false,
			headPos = Vector3.new(0, 5, 0),
			resolveTarget = function()
				return nil
			end,
		}
		for key, value in overrides or {} do
			base[key] = value
		end
		return base
	end
	local function place_(extra, c)
		local payload = { op = "Place", kind = "Going", pos = Vector3.new(0, 0, -100), clientId = 1 }
		for key, value in extra or {} do
			payload[key] = value
		end
		return PingValidation.validatePlace(payload, c or ctx())
	end

	t.test("validation: a clean Going is accepted", function()
		local clean = place_()
		t.ok(clean ~= nil, "accepted")
		t.eq(clean.kind, "Going")
	end)

	t.test("validation: rejects NaN, far, unknown kind, bad client id, big strings", function()
		local nan = 0 / 0
		t.eq(select(1, place_({ pos = Vector3.new(nan, 0, 0) })), nil)
		t.eq(select(1, place_({ pos = Vector3.new(5000, 0, 0) })), nil)
		t.eq(select(1, place_({ kind = "Nope" })), nil)
		t.eq(select(1, place_({ kind = string.rep("x", 5000) })), nil)
		t.eq(select(1, place_({ kind = "System" })), nil) -- server-only
		t.eq(select(1, place_({ clientId = nan })), nil)
		t.eq(select(1, place_({ clientId = 1.5 })), nil)
		t.eq(select(1, place_({ wheel = "yes" })), nil)
	end)

	t.test("validation: state rules (squad, alive, downed, ending, skydive)", function()
		t.eq(select(1, place_({}, ctx({ squadId = 0 }))), nil)
		t.ok(place_({}, ctx({ squadId = 0, allowSolo = true })) ~= nil, "solo allowed in debug")
		t.eq(select(1, place_({}, ctx({ alive = false }))), nil)
		t.eq(select(1, place_({}, ctx({ matchEnding = true }))), nil)
		-- Help only when downed; Going not while downed
		t.eq(select(1, place_({ kind = "Help" })), nil)
		t.ok(place_({ kind = "Help" }, ctx({ alive = false, downed = true })) ~= nil, "downed Help")
		t.eq(select(1, place_({ kind = "Going" }, ctx({ downed = true }))), nil)
		-- ground-only wheel kinds are refused while skydiving
		t.eq(select(1, place_({ kind = "Defending" }, ctx({ skydiving = true }))), nil)
		-- skydive range is longer
		t.eq(select(1, place_({ pos = Vector3.new(0, 0, -2500) })), nil)
		t.ok(place_({ pos = Vector3.new(0, 0, -2500) }, ctx({ skydiving = true })) ~= nil, "skydive range")
	end)

	t.test("validation: targets come from the server's instance", function()
		local good = {
			resolveTarget = function()
				return { pos = Vector3.new(0, 0, -100), pingKind = "Item" }
			end,
		}
		local fakeTarget = roblox.Instance.new("Part")
		t.eq(select(1, place_({ kind = "Item" })), nil) -- no target
		t.ok(place_({ kind = "Item", target = fakeTarget }, ctx(good)) ~= nil, "valid target")
		t.eq(select(1, place_({ kind = "Item", target = "x" }, ctx(good))), nil)
		t.eq(
			select(
				1,
				place_({ kind = "Item", target = fakeTarget, pos = Vector3.new(0, 0, -150) }, ctx(good))
			),
			nil
		)
		t.eq(select(1, place_({ kind = "Door", target = fakeTarget }, ctx(good))), nil) -- kind mismatch
		t.eq(
			select(
				1,
				place_(
					{ kind = "Item", target = fakeTarget },
					ctx({
						resolveTarget = function()
							return nil
						end,
					})
				)
			),
			nil
		)
	end)

	t.test("validation: replies and cancels", function()
		local ping = { id = 7, squadId = 1, ownerUserId = 10, expiresAt = 100 }
		local c = {
			getPing = function(id)
				return if id == 7 then ping else nil
			end,
			byClientId = function(clientId)
				return if clientId == 3 then 7 else nil
			end,
			now = 50,
			squadId = 1,
			userId = 20,
			alive = true,
			downed = false,
		}
		t.eq(PingValidation.validateReply({ op = "Reply", id = 7 }, c), 7)
		t.eq(select(1, PingValidation.validateReply({ op = "Reply", id = 8 }, c)), nil)
		t.eq(select(1, PingValidation.validateReply({ op = "Reply", id = 0 / 0 }, c)), nil)
		c.squadId = 2
		t.eq(select(1, PingValidation.validateReply({ op = "Reply", id = 7 }, c)), nil) -- other squad
		c.squadId, c.now = 1, 200
		t.eq(select(1, PingValidation.validateReply({ op = "Reply", id = 7 }, c)), nil) -- expired
		c.now, c.userId = 50, 10
		t.eq(select(1, PingValidation.validateReply({ op = "Reply", id = 7 }, c)), nil) -- own ping
		-- cancel: only the owner, prediction ids are negative client ids
		t.eq(PingValidation.validateCancel({ op = "Cancel", id = 7 }, c), 7)
		t.eq(PingValidation.validateCancel({ op = "Cancel", id = -3 }, c), 7)
		t.eq(select(1, PingValidation.validateCancel({ op = "Cancel", id = -4 }, c)), nil)
		c.userId = 20
		t.eq(select(1, PingValidation.validateCancel({ op = "Cancel", id = 7 }, c)), nil)
	end)

	t.test("validation: payload shape and ops", function()
		t.eq(select(1, PingValidation.opOf("hello")), nil)
		t.eq(select(1, PingValidation.opOf({ op = "Explode" })), nil)
		t.eq(PingValidation.opOf({ op = "Place" }), "Place")
		local big = { op = "Place" }
		for i = 1, 1000 do
			big["k" .. i] = i
		end
		t.eq(select(1, PingValidation.opOf(big)), nil)
		t.eq(select(1, PingValidation.opOf({ 1, 2, 3 })), nil)
	end)

	t.test("rate limiter: burst then trickle with a fake clock", function()
		local now = 0
		local limiter = RemoteGuard.newLimiter(PingConfig.Rate.PerSecond, PingConfig.Rate.Burst, function()
			return now
		end)
		local allowed = 0
		for _ = 1, 100 do
			if limiter:allow("p") then
				allowed += 1
			end
		end
		t.eq(allowed, PingConfig.Rate.Burst)
		now = 1
		t.ok(limiter:allow("p"), "refilled after a second")
	end)
end
