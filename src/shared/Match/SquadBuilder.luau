--[[
	SquadBuilder (pure)

	Turns "who plays together" into squads. It only knows user ids, so it is easy
	to test and can be reused by a future matchmaker.

	  groupsFrom(entries) -> groups   (lobby squad > party > solo; fill rules)
	  build(groups, squadSize, rng) -> squads (lists of user ids)

	Rules for build():
	  1. A group bigger than squadSize is split into chunks of squadSize.
	  2. Full chunks are squads. Groups where nobody wants fill stay as they are.
	  3. The rest fill in largest first; each goes into the open squad it fits
	     best (fewest free slots left), else it opens a new squad. So pairs and
	     solos fill up before solos stack together.
	  4. Squad order is shuffled so squad ids do not reveal who partied.
]]

local SquadBuilder = {}

export type Group = { members: { number }, noFill: boolean }

export type Entry = {
	userId: number,
	lobbySquadId: number?, -- 0 / nil = none
	partyKey: string?, -- Roblox party id, or "attr:<n>" for the test hook; "" / nil = none
	fill: boolean?, -- nil = true
}

local function shuffle(list: { any }, rng: Random)
	for i = #list, 2, -1 do
		local j = rng:NextInteger(1, i)
		list[i], list[j] = list[j], list[i]
	end
end

-- Groups players: a lobby squad overrides a party, everyone else is a solo.
-- A group is noFill only if every member turned fill off.
function SquadBuilder.groupsFrom(entries: { Entry }): { Group }
	local byKey: { [string]: { Entry } } = {}
	local keys: { string } = {}
	for _, entry in entries do
		local key
		if entry.lobbySquadId and entry.lobbySquadId > 0 then
			key = "lobby:" .. entry.lobbySquadId
		elseif entry.partyKey and entry.partyKey ~= "" then
			key = "party:" .. entry.partyKey
		else
			key = "solo:" .. entry.userId
		end
		if not byKey[key] then
			byKey[key] = {}
			table.insert(keys, key)
		end
		table.insert(byKey[key], entry)
	end
	local groups = {}
	for _, key in keys do
		local members, noFill = {}, true
		for _, entry in byKey[key] do
			table.insert(members, entry.userId)
			if entry.fill ~= false then
				noFill = false
			end
		end
		table.insert(groups, { members = members, noFill = noFill })
	end
	return groups
end

function SquadBuilder.build(groups: { Group }, squadSize: number, rng: Random): { { number } }
	local squads: { { number } } = {}
	local fillable: { { members: { number }, order: number } } = {}

	local order = 0
	for _, group in groups do
		local index = 1
		while index <= #group.members do
			local chunk =
				table.move(group.members, index, math.min(index + squadSize - 1, #group.members), 1, {})
			index += squadSize
			if #chunk == squadSize or group.noFill then
				table.insert(squads, chunk)
			else
				order += 1
				table.insert(fillable, { members = chunk, order = order })
			end
		end
	end

	-- Largest first; equal sizes keep a random (but seeded) order.
	shuffle(fillable, rng)
	for index, item in fillable do
		item.order = index
	end
	table.sort(fillable, function(a, b)
		if #a.members ~= #b.members then
			return #a.members > #b.members
		end
		return a.order < b.order
	end)

	local open: { { number } } = {} -- squads still taking strangers
	for _, item in fillable do
		local best: { number }? = nil
		for _, squad in open do
			local free = squadSize - #squad
			if free >= #item.members and (best == nil or free < squadSize - #best) then
				best = squad
			end
		end
		if best then
			for _, userId in item.members do
				table.insert(best, userId)
			end
		else
			local squad = table.clone(item.members)
			table.insert(open, squad)
			table.insert(squads, squad)
		end
	end

	shuffle(squads, rng)
	return squads
end

return SquadBuilder
