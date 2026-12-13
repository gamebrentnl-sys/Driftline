-- Squads: SquadBuilder, LegendPick, LobbyRoster and the squad config.
return function(t, place)
	local SquadBuilder = place.require(place.find("ReplicatedStorage.Shared.Match.SquadBuilder"))
	local LegendPick = place.require(place.find("ReplicatedStorage.Shared.Match.LegendPick"))
	local LobbyRoster = place.require(place.find("ReplicatedStorage.Shared.Match.LobbyRoster"))
	local MatchConfig = place.require(place.find("ReplicatedStorage.Shared.Match.MatchConfig"))
	local MatchShared = place.require(place.find("ReplicatedStorage.Shared.Match.MatchShared"))
	local ShipRules = place.require(place.find("ReplicatedStorage.Shared.Match.ShipRules"))
	local Random = require("../lib/FakeRandom")

	-- Groups of the given sizes with consecutive user ids.
	local function groupsOf(sizes, noFill)
		local groups, nextId = {}, 1
		for _, size in sizes do
			local members = {}
			for _ = 1, size do
				table.insert(members, nextId)
				nextId += 1
			end
			table.insert(groups, { members = members, noFill = noFill == true })
		end
		return groups, nextId - 1
	end

	local function build(sizes, seed, noFill)
		local groups, total = groupsOf(sizes, noFill)
		return SquadBuilder.build(groups, 3, Random.new(seed or 1)), groups, total
	end

	local function check(squads, total, groups)
		local seen = {}
		for _, squad in squads do
			t.ok(#squad >= 1 and #squad <= 3, "squad size 1..3")
			for _, id in squad do
				t.ok(not seen[id], "user appears once")
				seen[id] = true
			end
		end
		local count = 0
		for _ in seen do
			count += 1
		end
		t.eq(count, total, "everyone placed")
		-- Groups that fit in a squad stay together.
		for _, group in groups do
			if #group.members <= 3 then
				local home
				for index, squad in squads do
					if table.find(squad, group.members[1]) then
						home = index
					end
				end
				for _, id in group.members do
					t.ok(table.find(squads[home], id) ~= nil, "group stays together")
				end
			end
		end
	end

	t.test("SquadBuilder: size cases are minimal and complete", function()
		local cases = {
			{ { 1 }, 1 },
			{ { 1, 1, 1 }, 1 },
			{ { 2, 1 }, 1 },
			{ { 2, 2, 2 }, 3 }, -- pairs never share a squad (2+2 > 3)
			{ { 2, 2, 1, 1 }, 2 },
			{ { 3, 3, 1 }, 3 },
			{ { 5 }, 2 },
			{ { 2, 2, 2, 1, 1, 1 }, 3 },
			{ { 2, 1, 1, 1, 1 }, 2 },
		}
		for _, case in cases do
			for seed = 1, 20 do
				local squads, groups, total = build(case[1], seed)
				check(squads, total, groups)
				t.eq(#squads, case[2], `{table.concat(case[1], "+")} seed {seed}`)
			end
		end
	end)

	t.test("SquadBuilder: 45 solos make 15 trios", function()
		local sizes = table.create(45, 1)
		local squads = build(sizes, 7)
		t.eq(#squads, 15)
		for _, squad in squads do
			t.eq(#squad, 3)
		end
	end)

	t.test("SquadBuilder: a party of two plus four solos gives 2+1 and 1+1+1", function()
		local squads, groups, total = build({ 2, 1, 1, 1, 1 }, 3)
		check(squads, total, groups)
		local sizes = { #squads[1], #squads[2] }
		table.sort(sizes)
		t.eq(sizes[1], 3)
		t.eq(sizes[2], 3)
	end)

	t.test("SquadBuilder: noFill groups stay short and never take strangers", function()
		local groups = groupsOf({ 2, 1, 1, 1 })
		groups[1].noFill = true
		local squads = SquadBuilder.build(groups, 3, Random.new(5))
		local duo
		for _, squad in squads do
			if table.find(squad, 1) then
				duo = squad
			end
		end
		t.eq(#duo, 2)
		t.eq(#squads, 2)
	end)

	t.test("SquadBuilder: a party of five is split 3+2", function()
		local squads = build({ 5 }, 1)
		local sizes = { #squads[1], #squads[2] }
		table.sort(sizes)
		t.eq(sizes[1], 2)
		t.eq(sizes[2], 3)
	end)

	t.test("SquadBuilder: same seed, same squads", function()
		local a = build({ 2, 1, 1, 1, 1, 2, 1 }, 99)
		local b = build({ 2, 1, 1, 1, 1, 2, 1 }, 99)
		t.eq(#a, #b)
		for index, squad in a do
			t.eq(table.concat(squad, ","), table.concat(b[index], ","))
		end
	end)

	t.test("SquadBuilder.groupsFrom: lobby squad beats party; fill needs everyone to opt out", function()
		local groups = SquadBuilder.groupsFrom({
			{ userId = 1, lobbySquadId = 4, partyKey = "p1", fill = false },
			{ userId = 2, lobbySquadId = 4, partyKey = "", fill = false },
			{ userId = 3, lobbySquadId = 0, partyKey = "p1", fill = true },
			{ userId = 4, lobbySquadId = 0, partyKey = "p1", fill = false },
			{ userId = 5 },
		})
		t.eq(#groups, 3)
		t.eq(#groups[1].members, 2) -- lobby squad 4
		t.eq(groups[1].noFill, true)
		t.eq(#groups[2].members, 2) -- party p1 without user 1
		t.eq(groups[2].noFill, false) -- user 3 wants fill
		t.eq(#groups[3].members, 1)
		t.eq(groups[3].noFill, false) -- fill defaults to true
	end)

	-- ── LegendPick ──
	local LEGENDS = { "Kestrel", "Lumen", "Halden" }

	t.test("LegendPick: picks in turn order and the last picker leads", function()
		local pick = LegendPick.new({ 10, 20, 30 }, LEGENDS, 8, 0)
		t.eq(pick:current(), 10)
		t.eq(pick:pick(20, "Lumen", 1), false, "out of turn")
		t.eq(pick:pick(10, "Nope", 1), false, "unknown legend")
		t.eq(pick:pick(10, "Lumen", 1), true)
		t.eq(pick:turnEndsAt(), 9)
		t.eq(pick:pick(20, "Lumen", 2), false, "taken")
		t.eq(pick:pick(20, "Kestrel", 2), true)
		t.eq(pick:isDone(), false)
		t.eq(pick:pick(30, "Halden", 3), true)
		t.eq(pick:isDone(), true)
		t.eq(pick:jumpmaster(), 30)
		t.eq(pick:pick(30, "Halden", 4), false, "after the end")
	end)

	t.test("LegendPick: timeout locks the preferred legend, else the first free", function()
		local pick = LegendPick.new({ 1, 2, 3 }, LEGENDS, 8, 0, { [1] = "Lumen", [2] = "Lumen" })
		t.eq(#pick:tick(7.9), 0)
		local made = pick:tick(8)
		t.eq(made[1].userId, 1)
		t.eq(made[1].legend, "Lumen")
		made = pick:tick(16)
		t.eq(made[1].userId, 2)
		t.eq(made[1].legend, "Kestrel", "preferred taken, first free")
		made = pick:tick(24)
		t.eq(made[1].legend, "Halden")
		t.eq(pick:isDone(), true)
		t.eq(pick:jumpmaster(), 3)
	end)

	t.test("LegendPick: a player who leaves is skipped; the previous picker leads", function()
		local pick = LegendPick.new({ 1, 2, 3 }, LEGENDS, 8, 0)
		pick:pick(1, "Kestrel", 1)
		pick:pick(2, "Lumen", 2)
		pick:remove(3, 5)
		t.eq(pick:isDone(), true)
		t.eq(pick:jumpmaster(), 2)

		local other = LegendPick.new({ 1, 2, 3 }, LEGENDS, 8, 0)
		other:pick(1, "Kestrel", 1)
		other:remove(2, 3) -- it was their turn
		t.eq(other:current(), 3)
		t.eq(other:turnEndsAt(), 11)
		other:remove(1, 4) -- already picked: their legend frees up
		t.eq(other:current(), 3)
		t.eq(other:pick(3, "Kestrel", 5), true)
	end)

	t.test("LegendPick: a two-player squad has two turns", function()
		local pick = LegendPick.new({ 7, 8 }, LEGENDS, 8, 0)
		pick:pick(7, "Halden", 1)
		pick:pick(8, "Lumen", 2)
		t.eq(pick:isDone(), true)
		t.eq(pick:jumpmaster(), 8)
	end)

	t.test("LegendPick: a squad bigger than the legend list may double up", function()
		local pick = LegendPick.new({ 1, 2 }, { "Kestrel" }, 8, 0)
		t.eq(pick:pick(1, "Kestrel", 1), true)
		t.eq(pick:pick(2, "Kestrel", 2), true)
	end)

	-- ── LobbyRoster ──
	t.test("LobbyRoster: invite, accept, leader handover, dissolve", function()
		local roster = LobbyRoster.new(3, 30, 5)
		t.eq(roster:invite(1, 1, 0), false, "self")
		t.eq(roster:invite(1, 2, 0), true)
		t.eq(roster:accept(3, 1, 1), false, "no invite for 3")
		t.eq(roster:accept(2, 1, 1), true)
		t.eq(roster:squadIdOf(1), roster:squadIdOf(2))
		t.ok(roster:squadIdOf(1) > 0)
		t.eq(roster:isLeader(1), true)
		roster:invite(2, 3, 2)
		t.eq(roster:accept(3, 2, 3), true)
		t.eq(roster:invite(1, 4, 4), false, "full")
		roster:leave(1)
		t.eq(roster:isLeader(2), true, "leader handover")
		t.eq(roster:squadIdOf(1), 0)
		roster:leave(3)
		t.eq(roster:squadIdOf(2), 0, "a squad of one dissolves")
	end)

	t.test("LobbyRoster: invites expire and are capped", function()
		local roster = LobbyRoster.new(3, 30, 2)
		roster:invite(1, 2, 0)
		t.eq(roster:accept(2, 1, 31), false, "expired")
		t.eq(roster:invite(1, 2, 40), true)
		t.eq(roster:invite(1, 3, 40), true)
		t.eq(roster:invite(1, 4, 40), false, "too many")
		t.eq(roster:invite(1, 2, 41), true, "re-invite just refreshes")
		roster:removePlayer(2)
		t.eq(#roster:pendingFor(2, 41), 0)
		t.eq(roster:invite(1, 4, 41), true)
	end)

	t.test("LobbyRoster: accepting moves you out of your old squad; only the leader kicks", function()
		local roster = LobbyRoster.new(3, 30, 5)
		roster:invite(1, 2, 0)
		roster:accept(2, 1, 0)
		roster:invite(5, 6, 0)
		roster:accept(6, 5, 0)
		roster:invite(5, 2, 1)
		t.eq(roster:accept(2, 5, 1), true)
		t.eq(roster:squadIdOf(1), 0, "old squad dissolved")
		t.eq(roster:squadIdOf(2), roster:squadIdOf(5))
		t.eq(roster:kick(6, 2), false, "not leader")
		t.eq(roster:kick(5, 2), true)
		t.eq(roster:squadIdOf(2), 0)
	end)

	-- ── ShipRules ──
	t.test("ShipRules.nextJumpmaster: next linked slot, wrapping, nil when alone", function()
		local linked = { { userId = 11, slot = 1 }, { userId = 13, slot = 3 } }
		t.eq(ShipRules.nextJumpmaster(linked, 2), 13, "2 hands to 3")
		t.eq(ShipRules.nextJumpmaster(linked, 3), 11, "3 wraps to 1")
		t.eq(ShipRules.nextJumpmaster({ { userId = 12, slot = 2 } }, 1), 12)
		t.eq(ShipRules.nextJumpmaster({}, 1), nil, "nobody linked")
	end)

	t.test("ShipRules.shouldUnlink: only after the grace time out of range", function()
		local unlink, since = ShipRules.shouldUnlink(30, nil, 10, 60, 2)
		t.eq(unlink, false)
		t.eq(since, nil)
		unlink, since = ShipRules.shouldUnlink(80, since, 10, 60, 2)
		t.eq(unlink, false)
		t.eq(since, 10)
		unlink, since = ShipRules.shouldUnlink(80, since, 11.9, 60, 2)
		t.eq(unlink, false)
		unlink, since = ShipRules.shouldUnlink(80, since, 12, 60, 2)
		t.eq(unlink, true)
		unlink, since = ShipRules.shouldUnlink(40, 10, 11, 60, 2)
		t.eq(unlink, false)
		t.eq(since, nil, "back in range resets")
	end)

	t.test("squad config and requests exist", function()
		t.eq(MatchConfig.LegendSelect.TurnTime, 8)
		t.ok(MatchConfig.resolve().legendTurnTime > 0)
		t.ok(MatchConfig.Debug.LegendTurnTime < MatchConfig.LegendSelect.TurnTime)
		t.eq(MatchShared.States.LegendSelect, "LegendSelect")
		t.ok(MatchConfig.Spectate.LeaveHoldTime > 0)
		t.eq(MatchShared.PlayerAttributes.Spectating, "Spectating")
		for _, name in
			{ "Invite", "AcceptInvite", "DeclineInvite", "LeaveSquad", "Kick", "SetFill", "PickLegend" }
		do
			t.eq(MatchShared.Requests[name], name)
		end
	end)
end
