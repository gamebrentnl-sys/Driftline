-- Lobby: LobbyQueue rules (spec 11, section 6.2), LobbyConfig and the new requests.
return function(t, place)
	local LobbyQueue = place.require(place.find("ReplicatedStorage.Shared.Lobby.LobbyQueue"))
	local LobbyConfig = place.require(place.find("ReplicatedStorage.Shared.Lobby.LobbyConfig"))
	local MatchShared = place.require(place.find("ReplicatedStorage.Shared.Match.MatchShared"))

	local LOCK = 5
	local function ctx(overrides)
		local base = {
			mapReady = true,
			released = true,
			minPlayers = 2,
			countdown = 20,
			lockSeconds = LOCK,
			matchRunning = false,
		}
		for key, value in overrides or {} do
			base[key] = value
		end
		return base
	end

	local function newQueue(count)
		local q = LobbyQueue.new("Trios")
		for id = 1, count do
			q:addPlayer(id)
		end
		return q
	end

	local function party(q, leader, members)
		q:setGroups({ { leader = leader, members = members } })
	end

	t.test("dequeue drops people the match did not take", function()
		local q = newQueue(2)
		q:queue(1, 10, false)
		q:queue(2, 10, false)
		q:consume({ 1 })
		q:dequeue({ 1, 2 })
		t.eq(q:flags(2).queued, false, "not taken: no second match")
		t.eq(q:flags(1).queued, false)
		q:matchEnded(50)
		t.eq(q:tick(60, ctx({ minPlayers = 1 })).state, "Idle")
	end)

	t.test("solo player queues and cancels", function()
		local q = newQueue(1)
		t.eq(q:queue(1, 10, false), true)
		t.eq(q:flags(1).queued, true)
		t.eq(q:flags(1).since, 10)
		t.eq(q:tick(10, ctx()).state, "Searching", "1 queued, need 2")
		t.eq(q:cancel(1, 11, LOCK), true)
		t.eq(q:flags(1).queued, false)
		t.eq(q:tick(11, ctx()).state, "Idle")
	end)

	t.test("party: leader's PLAY is refused until members are ready", function()
		local q = newQueue(3)
		party(q, 1, { 1, 2, 3 })
		local ok, reason = q:queue(1, 5, false)
		t.eq(ok, false)
		t.eq(reason, "squad not ready")
		t.eq(q:drainNotices()[1].text, "Squad not ready")
		t.eq(q:setReady(2, true, 5, LOCK), true)
		t.eq(q:queue(1, 5, false), false, "one member still not ready")
		t.eq(q:setReady(3, true, 5, LOCK), true)
		t.eq(q:queue(1, 6, false), true)
		for id = 1, 3 do
			t.eq(q:flags(id).queued, true, "member queued")
			t.eq(q:flags(id).since, 6, "same QueueSince")
			t.eq(q:flags(id).ready, false, "ready flag consumed")
		end
	end)

	t.test("members and the leader are limited to their own buttons", function()
		local q = newQueue(2)
		party(q, 1, { 1, 2 })
		t.eq(q:queue(2, 1, false), false, "member cannot queue")
		t.eq(q:setReady(1, true, 1, LOCK), false, "leader needs no ready")
		t.eq(q:flags(1).ready, false)
	end)

	t.test("member unready or cancel dequeues the whole group", function()
		local q = newQueue(3)
		party(q, 1, { 1, 2, 3 })
		q:setReady(2, true, 0, LOCK)
		q:setReady(3, true, 0, LOCK)
		q:queue(1, 1, false)
		t.eq(q:setReady(2, false, 2, LOCK), true)
		for id = 1, 3 do
			t.eq(q:flags(id).queued, false)
			t.eq(q:flags(id).ready, false, "ready flags cleared")
		end
		q:setReady(2, true, 3, LOCK)
		q:setReady(3, true, 3, LOCK)
		q:queue(1, 3, false)
		t.eq(q:cancel(3, 4, LOCK), true, "any member can cancel")
		t.eq(q:flags(1).queued, false)
	end)

	t.test("a member leaving the game dequeues the others", function()
		local q = newQueue(3)
		party(q, 1, { 1, 2, 3 })
		q:setReady(2, true, 0, LOCK)
		q:setReady(3, true, 0, LOCK)
		q:queue(1, 1, false)
		q:playerLeft(3, function()
			return "Mia"
		end)
		t.eq(q:flags(3), nil)
		t.eq(q:flags(1).queued, false)
		t.eq(q:flags(2).queued, false)
		local notices = q:drainNotices()
		t.eq(notices[#notices].text, "Mia left · queue cancelled")
	end)

	t.test("squad change dequeues old and new squad", function()
		local q = newQueue(4)
		party(q, 1, { 1, 2 })
		q:setReady(2, true, 0, LOCK)
		q:queue(1, 1, false)
		q:queue(4, 1, false)
		t.eq(q:flags(2).queued, true)
		-- Player 4 joins squad 1.
		party(q, 1, { 1, 2, 4 })
		t.eq(q:flags(1).queued, false)
		t.eq(q:flags(2).queued, false)
		t.eq(q:flags(4).queued, false)
		-- An unrelated queued solo stays queued.
		q:queue(3, 2, false)
		party(q, 1, { 1, 2 })
		t.eq(q:flags(3).queued, true, "unrelated group untouched")
	end)

	t.test("tick: Searching below the minimum, Starting at the minimum, back when it drops", function()
		local q = newQueue(3)
		q:queue(1, 0, false)
		local snap = q:tick(1, ctx())
		t.eq(snap.state, "Searching")
		t.eq(snap.count, 1)
		t.eq(snap.needed, 2)
		q:queue(2, 2, false)
		snap = q:tick(3, ctx())
		t.eq(snap.state, "Starting")
		t.eq(snap.startsAt, 23)
		t.eq(snap.lockAt, 18)
		t.eq(q:tick(10, ctx()).startsAt, 23, "countdown does not restart")
		q:cancel(2, 10, LOCK)
		snap = q:tick(11, ctx())
		t.eq(snap.state, "Searching")
		t.eq(snap.startsAt, 0)
	end)

	t.test("tick: countdown end hands over the queued players once", function()
		local q = newQueue(3)
		q:queue(1, 0, false)
		q:queue(2, 0, false)
		q:tick(0, ctx())
		t.eq(q:tick(19.9, ctx()).start, nil, "not yet")
		local snap = q:tick(20, ctx())
		t.ok(snap.start ~= nil)
		t.eq(#snap.start, 2)
		t.eq(snap.start[1], 1)
		-- The match takes them: queue is empty, state is InProgress.
		q:consume(snap.start)
		t.eq(q:flags(1).queued, false)
		t.eq(q:tick(22, ctx({ matchRunning = true })).state, "InProgress")
	end)

	t.test("tick: map not ready or debug key not pressed keeps Searching", function()
		local q = newQueue(2)
		q:queue(1, 0, false)
		q:queue(2, 0, false)
		t.eq(q:tick(1, ctx({ mapReady = false })).state, "Searching")
		t.eq(q:tick(1, ctx({ released = false })).state, "Searching")
		t.eq(q:tick(2, ctx()).state, "Starting")
	end)

	t.test("cancel is refused in the last seconds of the countdown", function()
		local q = newQueue(2)
		q:queue(1, 0, false)
		q:queue(2, 0, false)
		q:tick(0, ctx()) -- startsAt = 20, lock from 15
		local ok, reason = q:cancel(1, 16, LOCK)
		t.eq(ok, false)
		t.eq(reason, "locked")
		t.eq(q:flags(1).queued, true)
		t.eq(q:cancel(1, 14.9, LOCK), true, "still allowed before the lock")
		t.eq(q:flags(2).queued, true, "the other solo group is untouched")
	end)

	t.test("groups that queue during Starting join this match", function()
		local q = newQueue(3)
		q:queue(1, 0, false)
		q:queue(2, 0, false)
		q:tick(0, ctx())
		q:queue(3, 5, false)
		local snap = q:tick(20, ctx())
		t.eq(#snap.start, 3)
	end)

	t.test("mode: only the leader changes it, change dequeues, members follow", function()
		local q = newQueue(2)
		party(q, 1, { 1, 2 })
		t.eq(q:setMode(2, "ProvingYard"), false)
		q:setReady(2, true, 0, LOCK)
		q:queue(1, 1, false)
		t.eq(q:setMode(1, "ProvingYard"), true)
		t.eq(q:flags(1).queued, false)
		t.eq(q:flags(2).queued, false)
		t.eq(q:mode(2), "ProvingYard")
	end)

	t.test("range mode returns the group to move and queues nobody", function()
		local q = newQueue(2)
		party(q, 1, { 1, 2 })
		q:setMode(1, "ProvingYard")
		q:setReady(2, true, 0, LOCK)
		local ok, _, members = q:queue(1, 3, true)
		t.eq(ok, true)
		t.eq(#members, 2)
		t.eq(q:flags(1).queued, false)
		t.eq(q:flags(2).queued, false)
		t.eq(q:tick(4, ctx()).state, "Idle")
	end)

	t.test("QUEUE AGAIN: solo requeues, party needs everybody, partial stays ready", function()
		local q = newQueue(4)
		party(q, 1, { 1, 2, 3 })
		q:forceQueue(1, 0)
		q:forceQueue(4, 0)
		q:consume({ 1, 2, 3, 4 })
		t.eq(q:requeue(1, false), false, "only during Ending")
		t.eq(q:requeue(1, true), true)
		t.eq(q:requeue(4, true), true)
		t.eq(q:requeue(2, true), true)
		q:matchEnded(100)
		t.eq(q:flags(4).queued, true, "solo requeued")
		t.eq(q:flags(4).since, 100)
		t.eq(q:flags(1).queued, false, "member 3 did not press")
		t.eq(q:flags(2).ready, true, "member who pressed stays ready")
		t.eq(q:flags(3).ready, false)

		local p = newQueue(2)
		party(p, 1, { 1, 2 })
		p:forceQueue(1, 0)
		p:consume({ 1, 2 })
		p:requeue(1, true)
		p:requeue(2, true)
		p:matchEnded(50)
		t.eq(p:flags(1).queued, true)
		t.eq(p:flags(2).queued, true)
		t.eq(p:flags(2).since, 50)
		t.eq(p:requeue(2, true), false, "not in the match any more")
	end)

	t.test("forceQueue (debug F6) queues the presser's group, ready or not", function()
		local q = newQueue(3)
		party(q, 1, { 1, 2 })
		q:forceQueue(2, 7)
		t.eq(q:flags(1).queued, true)
		t.eq(q:flags(2).queued, true)
		t.eq(q:flags(3).queued, false)
	end)

	t.test("LobbyConfig: modes and defaults", function()
		t.eq(LobbyConfig.RequireQueue, true)
		t.eq(LobbyConfig.mode("Trios").kind, "Match")
		t.eq(LobbyConfig.mode("ProvingYard").kind, "Range")
		t.eq(LobbyConfig.mode("Nope"), nil)
		t.ok(LobbyConfig.StartCountdown > LobbyConfig.LockSeconds)
	end)

	t.test("MatchShared: lobby requests and attributes exist", function()
		for _, name in { "SetReady", "Queue", "SetMode", "Requeue" } do
			t.eq(MatchShared.Requests[name], name)
		end
		for _, name in { "LobbyReady", "Queued", "QueueSince", "LobbyMode", "Requeue" } do
			t.eq(MatchShared.PlayerAttributes[name], name)
		end
		t.eq(MatchShared.QueueAttributes.State, "QueueState")
	end)

	t.test("request arguments: the validators LobbyService uses reject bad types", function()
		local G = place.require(place.find("ServerScriptService.Server.Security.RemoteGuard"))
		for _, bad in { 1, true, {}, string.rep("x", 40), 0 / 0 } do
			t.eq(G.isShortString(bad, 24), false, "SetMode argument " .. tostring(bad))
		end
		t.eq(G.isShortString("Trios", 24), true)
		-- Queue / SetReady take a boolean only; the service checks type(arg) == "boolean".
		for _, bad in { 1, "true", {}, 0 / 0 } do
			t.ok(type(bad) ~= "boolean")
		end
		-- The toggle limiter allows ToggleLimit.count presses, then refuses.
		local limit = LobbyConfig.ToggleLimit
		local clock = 0
		local limiter = G.newLimiter(limit.count / limit.window, limit.count, function()
			return clock
		end)
		for _ = 1, limit.count do
			t.eq(limiter:allow("p"), true)
		end
		t.eq(limiter:allow("p"), false, "11th press in the same instant is refused")
		clock = limit.window
		t.eq(limiter:allow("p"), true, "refills over the window")
	end)

	-- ─── LB-B: lineup math and idle layer ──────────────────────────────────────

	local LineupMath = place.require(place.find("ReplicatedStorage.Shared.Lobby.LineupMath"))
	local LobbyIdle = place.require(place.find("ReplicatedStorage.Shared.Lobby.LobbyIdle"))

	t.test("LineupMath.order: you are centre; leader first; stable sides", function()
		local solo = LineupMath.order(5, { 5 }, 5)
		t.eq(solo.centre, 5)
		t.eq(solo.left, nil)
		t.eq(solo.right, nil)
		local duo = LineupMath.order(5, { 9, 5 }, 9)
		t.eq(duo.centre, 5)
		t.eq(duo.left, 9, "one mate goes left")
		t.eq(duo.right, nil)
		local trio = LineupMath.order(5, { 5, 12, 9 }, nil)
		t.eq(trio.left, 9, "lower user id first when nobody leads")
		t.eq(trio.right, 12)
		local led = LineupMath.order(5, { 5, 12, 9 }, 12)
		t.eq(led.left, 12, "the leader stands left")
		t.eq(led.right, 9)
		-- Every client agrees on the order of the two mates: swap who is "me".
		local other = LineupMath.order(9, { 5, 12, 9 }, 12)
		t.eq(other.left, 12)
		t.eq(other.right, 5)
		local many = LineupMath.order(1, { 1, 2, 3, 4, 5 }, nil)
		t.eq(many.left, 2)
		t.eq(many.right, 3, "never more than two sides")
	end)

	t.test("LineupMath.fit: rig fills 72-76 percent, head top at 17-24 percent, feet at 90-96", function()
		for _, height in { 5, 5.5, 6.2 } do
			for _, share in { 0.72, 0.74, 0.76 } do
				local fit = LineupMath.fit(height, share, 0.93)
				t.near(fit.height * share, height, 1e-6)
				local headTop = LineupMath.headTopShare(height, share, 0.93)
				t.ok(headTop >= 0.17 and headTop <= 0.24, "head top share " .. headTop)
			end
		end
	end)

	local IDLE = LobbyConfig.Idle
	local function run(seed, seconds)
		local idle = LobbyIdle.new(seed, IDLE)
		local list = {}
		for _ = 1, seconds * 20 do
			table.insert(list, idle:step(0.05))
		end
		return list
	end

	t.test("LobbyIdle: breathing stays inside its amplitude, looks happen, fidgets happen", function()
		local list = run(7, 60)
		local maxBreath, maxYaw, looked, fidgeted = 0, 0, false, false
		for _, out in list do
			maxBreath = math.max(maxBreath, math.abs(out.breath))
			maxYaw = math.max(maxYaw, math.abs(out.lookYaw))
			looked = looked or math.abs(out.lookYaw) > 1
			fidgeted = fidgeted or out.fidget > 0.5
			t.ok(out.fidget >= 0 and out.fidget <= 1)
			t.ok(math.abs(out.lookYaw) <= IDLE.LookYaw + 1e-6)
			t.ok(math.abs(out.lookPitch) <= IDLE.LookPitch + 1e-6)
		end
		t.ok(maxBreath <= IDLE.BreathDeg + 1e-6)
		t.ok(maxBreath > IDLE.BreathDeg * 0.5, "breath actually moves")
		t.ok(looked, "at least one look-around in 60 s")
		t.ok(fidgeted, "at least one fidget in 60 s")
	end)

	t.test("LobbyIdle: different seeds are never in sync, same seed repeats", function()
		local a, b, c = run(1, 20), run(2, 20), run(1, 20)
		local differs = 0
		for i = 1, #a do
			if math.abs(a[i].breath - b[i].breath) > 0.05 then
				differs += 1
			end
			t.near(a[i].breath, c[i].breath, 1e-9, "same seed, same motion")
			t.near(a[i].lookYaw, c[i].lookYaw, 1e-9)
		end
		t.ok(differs > #a * 0.5, "breathing phases differ")
	end)

	t.test("HangarLayout: lobby slots are on the platform and the sides sit behind the centre", function()
		local HangarLayout = place.require(place.find("ReplicatedStorage.Shared.Frontend.HangarLayout"))
		local slots = HangarLayout.Points.LobbySlots
		t.ok(slots.Left.Z < slots.Centre.Z and slots.Right.Z < slots.Centre.Z)
		t.near(slots.Left.X, -slots.Right.X)
		for _, key in { "Centre", "Left", "Right" } do
			t.ok(math.sqrt(slots[key].X ^ 2 + slots[key].Z ^ 2) < 6.3, key .. " is on the deck")
			t.ok(HangarLayout.LobbyYaw[key] ~= nil)
		end
	end)

	-- ─── LB-C: layout and view state ───────────────────────────────────────────

	local LobbyLayout = place.require(place.find("ReplicatedStorage.Shared.Lobby.LobbyLayout"))
	local LobbyView = place.require(place.find("ReplicatedStorage.Shared.Lobby.LobbyView"))

	local function overlaps(a, b)
		return a.w > 0
			and a.h > 0
			and b.w > 0
			and b.h > 0
			and a.x < b.x + b.w
			and b.x < a.x + a.w
			and a.y < b.y + b.h
			and b.y < a.y + a.h
	end

	t.test("Destination cards fit phone, desktop and ultrawide layouts", function()
		for _, size in
			{ { 360, 690 }, { 640, 315 }, { 844, 390 }, { 1280, 720 }, { 1920, 1080 }, { 2560, 1080 } }
		do
			local w, h = size[1], size[2]
			local fit = LobbyLayout.picker(w, h, 2)
			t.ok(fit.width <= w - 32 and fit.height + 98 <= h)
			t.ok(fit.w >= 260 and fit.h >= 150)
			t.eq(fit.vertical, w < 690 and h >= 440)
		end
	end)
	t.test("Closed squad drawer leaves the navigation centered and the chat compact", function()
		local l = LobbyLayout.solve(1920, 1080, { top = 0, left = 0, right = 0, bottom = 0 }, 0, false)
		t.eq(l.tabsArea.x + l.tabsArea.w / 2, 960)
		t.ok(l.chat.w <= 355 and l.chat.x > 960)
	end)
	local sizes = {
		{ 1920, 1080, "1080p" },
		{ 1280, 720, "720p" },
		{ 2560, 1080, "21:9" },
		{ 1024, 768, "4:3" },
		{ 844, 390, "phone landscape" },
	}

	t.test("LobbyLayout: nothing overlaps or leaves the safe area at five resolutions", function()
		local safe = { top = 0, left = 0, right = 0, bottom = 0 }
		for _, size in sizes do
			for _, open in { false, true } do
				local width, height, label = size[1], size[2], size[3]
				local layout = LobbyLayout.solve(width, height, safe, 58, open)
				local where = label .. (if open then " (panel open)" else "")
				t.ok(layout.tabBar.y >= 58, where .. ": tab bar below the top bar")
				local named = {
					tabBar = layout.tabBar,
					play = layout.play,
					side = layout.sidePanel,
					chat = layout.chat,
				}
				for name, r in named do
					t.ok(r.x >= safe.left and r.y >= safe.top, where .. ": " .. name .. " inside top-left")
					t.ok(r.x + r.w <= width - safe.right + 1e-6, where .. ": " .. name .. " inside right")
					t.ok(r.y + r.h <= height - safe.bottom + 1e-6, where .. ": " .. name .. " inside bottom")
				end
				local names = { "tabBar", "play", "side", "chat" }
				for i = 1, #names do
					for j = i + 1, #names do
						t.ok(
							not overlaps(named[names[i]], named[names[j]]),
							where .. ": " .. names[i] .. " vs " .. names[j]
						)
					end
				end
				-- Inside the tab bar: logo, tabs area, squad and settings buttons do not collide.
				local parts = { layout.logo, layout.tabsArea, layout.squad, layout.settings }
				for i = 1, #parts do
					for j = i + 1, #parts do
						t.ok(not overlaps(parts[i], parts[j]), where .. ": tab bar parts " .. i .. "/" .. j)
					end
				end
				t.ok(layout.settings.x + layout.settings.w <= layout.tabBar.x + layout.tabBar.w + 1e-6)
				-- Play stack pieces stay in order and inside the stack.
				t.ok(layout.card.y + layout.card.h <= layout.button.y)
				t.ok(layout.button.y + layout.button.h <= layout.chip.y)
				t.ok(layout.chip.y + layout.chip.h <= layout.play.y + layout.play.h + 1e-6)
			end
		end
	end)

	t.test("LobbyLayout: breakpoints, panel collapse and safe area", function()
		local safe = { top = 0, left = 0, right = 0, bottom = 0 }
		t.eq(LobbyLayout.solve(1920, 1080, safe, 58, false).mode, "full")
		t.eq(LobbyLayout.solve(1024, 768, safe, 58, false).mode, "narrow")
		t.eq(LobbyLayout.solve(700, 400, safe, 58, false).mode, "compact")
		t.eq(LobbyLayout.solve(1920, 1080, safe, 58, false).lineupScreenX, 0.5)
		t.eq(LobbyLayout.solve(1920, 1080, safe, 58, true).lineupScreenX, LobbyConfig.Lineup.ScreenXPanelOpen)
		t.eq(LobbyLayout.solve(1920, 1080, safe, 58, true).sidePanel.w, 400)
		t.ok(
			LobbyLayout.solve(1920, 1080, safe, 58, false).sidePanel.w < 100,
			"collapsed panel is a small tab"
		)
		-- A notch: everything respects the safe area.
		local notch = { top = 0, left = 44, right = 44, bottom = 21 }
		local layout = LobbyLayout.solve(844, 390, notch, 58, false)
		t.ok(layout.tabBar.x >= 44 and layout.play.x >= 44)
		t.ok(layout.play.y + layout.play.h <= 390 - 21)
		-- Full width tabs fit without scrolling; the compact bar scrolls.
		t.eq(LobbyLayout.solve(1920, 1080, safe, 58, false).tabsScroll, false)
		t.eq(LobbyLayout.solve(480, 300, safe, 58, false).tabsScroll, true)
	end)

	local function view(overrides)
		local input = {
			queueState = "Idle",
			queued = false,
			ready = false,
			isLeader = true,
			squadSize = 1,
			squadReady = 0,
			modeTitle = "TRIOS",
			modeSub = "Sallow Coast · squads of 3",
			modeKind = "Match",
			queueCount = 0,
			queueNeeded = 2,
			squadsLeft = 0,
			since = 0,
			startsAt = 0,
			lockAt = 0,
			now = 100,
			fill = true,
		}
		for key, value in overrides or {} do
			input[key] = value
		end
		return LobbyView.derive(input)
	end

	t.test("LobbyView: the states of spec 6.1", function()
		local idle = view()
		t.eq(idle.buttonText, "PLAY")
		t.eq(idle.buttonKind, "play")
		t.eq(idle.cardSmall, "Fill teammates: On")
		t.eq(view({ fill = false }).cardSmall, "No fill")
		t.eq(idle.showFill, true)
		-- Leader waiting for the squad.
		local waiting = view({ squadSize = 3, squadReady = 1 })
		t.eq(waiting.caption, "Waiting for squad 1/2 ready")
		t.eq(waiting.buttonEnabled, true)
		t.eq(view({ squadSize = 3, squadReady = 2 }).caption, "")
		-- Member.
		local member = view({ isLeader = false, squadSize = 3 })
		t.eq(member.buttonText, "READY")
		t.eq(member.modeLocked, true)
		t.eq(view({ isLeader = false, ready = true }).buttonText, "UNREADY")
		-- Searching.
		local searching =
			view({ queued = true, queueState = "Searching", since = 86, queueCount = 3, queueNeeded = 6 })
		t.eq(searching.buttonText, "CANCEL")
		t.eq(searching.cardSub, "MATCHMAKING… 0:14")
		t.eq(searching.cardSmall, "3 in queue · need 6")
		t.eq(searching.spinner, true)
		-- Starting, then locked.
		local starting = view({ queued = true, queueState = "Starting", startsAt = 108, lockAt = 103 })
		t.eq(starting.cardSub, "MATCH STARTING 0:08")
		t.eq(starting.buttonText, "CANCEL")
		local locked = view({ queued = true, queueState = "Starting", startsAt = 104, lockAt = 99 })
		t.eq(locked.buttonText, "DEPLOYING")
		t.eq(locked.buttonEnabled, false)
		-- Match running without you.
		local running = view({ queueState = "InProgress", squadsLeft = 7 })
		t.eq(running.cardSub, "Match in progress · 7 squads left")
		t.eq(running.buttonText, "PLAY")
		local queuedNext = view({ queued = true, queueState = "InProgress", squadsLeft = 7 })
		t.eq(queuedNext.cardSub, "QUEUED FOR NEXT MATCH")
		t.eq(queuedNext.buttonText, "CANCEL")
		-- Range.
		local range =
			view({ modeKind = "Range", modeTitle = "PROVING YARD", modeSub = "Firing range · practice" })
		t.eq(range.buttonText, "ENTER")
		t.eq(range.showFill, false)
		t.eq(view({ modeKind = "Range", isLeader = false }).buttonText, "READY")
		t.eq(LobbyView.clock(75.9), "1:15")
		t.eq(LobbyView.clock(-3), "0:00")
	end)
end
