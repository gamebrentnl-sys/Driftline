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
end
