--[[
	LobbyQueue (pure)

	The queue and ready rules of the main lobby (spec 11, section 6.2). No engine calls:
	it takes events and a clock and keeps per-player flags, so every rule is a Lune test.
	LobbyService applies the flags to attributes and runs the match when start() says so.

	A group is a lobby squad (leader + members) or a solo player. Only the leader (or a
	solo player) queues the group; members only toggle ready. Any member cancelling, a
	member leaving or joining, or the mode changing dequeues the whole group.
]]

local LobbyQueue = {}
LobbyQueue.__index = LobbyQueue

export type Group = { leader: number, members: { number } }
export type Notice = { to: { number }, text: string }
export type Context = {
	mapReady: boolean,
	released: boolean, -- false = a debug manual start is still waiting for its key
	minPlayers: number,
	countdown: number,
	lockSeconds: number,
	matchRunning: boolean,
}
export type Snapshot = {
	state: string, -- Idle | Searching | Starting | InProgress
	count: number,
	needed: number,
	startsAt: number,
	lockAt: number,
	start: { number }?, -- queued user ids when the countdown ended
}

type Record = {
	ready: boolean,
	queued: boolean,
	since: number,
	mode: string,
	requeue: boolean,
	inMatch: boolean,
	sig: string,
	prevMembers: { number },
}

local function signature(group: Group): string
	local members = table.clone(group.members)
	table.sort(members)
	return `{group.leader}:{table.concat(members, ",")}`
end

function LobbyQueue.new(defaultMode: string)
	local self = setmetatable({}, LobbyQueue)
	self._defaultMode = defaultMode
	self._players = {} :: { [number]: Record }
	self._groups = {} :: { [number]: Group }
	self._notices = {} :: { Notice }
	self._startsAt = 0
	self._lockAt = 0
	return self
end

function LobbyQueue:addPlayer(userId: number)
	if self._players[userId] then
		return
	end
	local group = { leader = userId, members = { userId } }
	self._groups[userId] = group
	self._players[userId] = {
		ready = false,
		queued = false,
		since = 0,
		mode = self._defaultMode,
		requeue = false,
		inMatch = false,
		sig = signature(group),
		prevMembers = { userId },
	}
end

function LobbyQueue:has(userId: number): boolean
	return self._players[userId] ~= nil
end

function LobbyQueue:flags(userId: number): Record?
	return self._players[userId]
end

function LobbyQueue:groupOf(userId: number): Group
	return self._groups[userId] or { leader = userId, members = { userId } }
end

function LobbyQueue:isLeader(userId: number): boolean
	return self:groupOf(userId).leader == userId
end

function LobbyQueue:_notice(to: { number }, text: string)
	table.insert(self._notices, { to = table.clone(to), text = text })
end

function LobbyQueue:drainNotices(): { Notice }
	local list = self._notices
	self._notices = {}
	return list
end

-- Dequeues the given players and clears their ready flags. Returns true if anyone was queued.
function LobbyQueue:_clear(members: { number }): boolean
	local wasQueued = false
	for _, userId in members do
		local record = self._players[userId]
		if record then
			wasQueued = wasQueued or record.queued
			record.queued = false
			record.since = 0
			record.ready = false
		end
	end
	return wasQueued
end

function LobbyQueue:_groupQueued(userId: number): boolean
	for _, member in self:groupOf(userId).members do
		local record = self._players[member]
		if record and record.queued then
			return true
		end
	end
	return false
end

-- A player left the server.
function LobbyQueue:playerLeft(userId: number, nameOf: ((number) -> string)?)
	local group = self._groups[userId]
	if group then
		local others = {}
		for _, member in group.members do
			if member ~= userId then
				table.insert(others, member)
			end
		end
		if self:_clear(others) then
			local name = if nameOf then nameOf(userId) else "A squadmate"
			self:_notice(others, `{name} left · queue cancelled`)
		end
	end
	self._players[userId] = nil
	self._groups[userId] = nil
end

-- The lobby squads as they are now. Players not listed are solo. Any group whose
-- composition changed dequeues every player it touches (old and new squad).
function LobbyQueue:setGroups(groups: { Group })
	local fresh: { [number]: Group } = {}
	for _, group in groups do
		for _, member in group.members do
			if self._players[member] then
				fresh[member] = group
			end
		end
	end
	for userId in self._players do
		if not fresh[userId] then
			fresh[userId] = { leader = userId, members = { userId } }
		end
	end
	local dirty: { number } = {}
	local seen: { [number]: boolean } = {}
	local function mark(userId: number)
		if self._players[userId] and not seen[userId] then
			seen[userId] = true
			table.insert(dirty, userId)
		end
	end
	for userId, record in self._players do
		local group = fresh[userId]
		if signature(group) ~= record.sig then
			mark(userId)
			for _, member in group.members do
				mark(member)
			end
			for _, member in record.prevMembers do
				mark(member)
			end
		end
	end
	local wasQueued: { number } = {}
	for _, userId in dirty do
		local record = self._players[userId]
		if record.queued then
			table.insert(wasQueued, userId)
		end
	end
	self:_clear(dirty)
	if #wasQueued > 0 then
		self:_notice(wasQueued, "Squad changed · queue cancelled")
	end
	self._groups = fresh
	for userId, record in self._players do
		local group = fresh[userId]
		record.sig = signature(group)
		record.prevMembers = table.clone(group.members)
		-- The mode belongs to the group: members follow their leader.
		if group.leader ~= userId then
			local leader = self._players[group.leader]
			if leader then
				record.mode = leader.mode
			end
		end
	end
end

-- Member readies up. Returns ok, reason.
function LobbyQueue:setReady(
	userId: number,
	ready: boolean,
	now: number,
	lockSeconds: number
): (boolean, string?)
	local record = self._players[userId]
	if not record or record.inMatch then
		return false, "not in lobby"
	end
	if self:isLeader(userId) then
		return false, "leader needs no ready"
	end
	if not ready and self:_groupQueued(userId) then
		return self:cancel(userId, now, lockSeconds)
	end
	if ready and self:_groupQueued(userId) then
		return true
	end
	record.ready = ready
	return true
end

-- Returns ok, reason. rangeMode: true = the group's mode is a practice range (no queue).
function LobbyQueue:queue(userId: number, now: number, rangeMode: boolean): (boolean, string?, { number }?)
	local record = self._players[userId]
	if not record or record.inMatch then
		return false, "not in lobby"
	end
	local group = self:groupOf(userId)
	if group.leader ~= userId then
		return false, "only the leader queues"
	end
	if self:_groupQueued(userId) and not rangeMode then
		return true
	end
	for _, member in group.members do
		local other = self._players[member]
		if member ~= userId and other and not other.ready then
			self:_notice({ userId }, "Squad not ready")
			return false, "squad not ready"
		end
	end
	if rangeMode then
		-- The whole (ready) group goes to the range; nothing is queued.
		local members = table.clone(group.members)
		self:_clear(members)
		return true, nil, members
	end
	for _, member in group.members do
		local other = self._players[member]
		if other then
			other.queued = true
			other.since = now
			other.ready = false
			other.requeue = false
		end
	end
	return true
end

-- Studio debug (F6): queues the presser's whole group, ready or not.
function LobbyQueue:forceQueue(userId: number, now: number)
	local record = self._players[userId]
	if not record or record.inMatch then
		return
	end
	for _, member in self:groupOf(userId).members do
		local other = self._players[member]
		if other and not other.inMatch and not other.queued then
			other.queued = true
			other.since = now
			other.ready = false
		end
	end
end

-- Any member can cancel the whole group; refused in the last lockSeconds of the countdown.
function LobbyQueue:cancel(userId: number, now: number, lockSeconds: number): (boolean, string?)
	local record = self._players[userId]
	if not record then
		return false, "not in lobby"
	end
	if not self:_groupQueued(userId) then
		record.ready = false
		return true
	end
	if self._startsAt > 0 and now >= self._startsAt - lockSeconds then
		return false, "locked"
	end
	local members = self:groupOf(userId).members
	self:_clear(members)
	return true
end

-- Leader or solo changes the mode (the caller checked that the mode exists and is enabled).
function LobbyQueue:setMode(userId: number, mode: string): (boolean, string?)
	local record = self._players[userId]
	if not record or record.inMatch then
		return false, "not in lobby"
	end
	if not self:isLeader(userId) then
		return false, "only the leader picks"
	end
	if record.mode == mode then
		return true
	end
	local members = self:groupOf(userId).members
	self:_clear(members)
	for _, member in members do
		local other = self._players[member]
		if other then
			other.mode = mode
		end
	end
	return true
end

function LobbyQueue:mode(userId: number): string
	local record = self._players[userId]
	return if record then record.mode else self._defaultMode
end

-- QUEUE AGAIN during the end screen (only players who were in the match).
function LobbyQueue:requeue(userId: number, ending: boolean): (boolean, string?)
	local record = self._players[userId]
	if not record or not ending or not record.inMatch then
		return false, "not allowed"
	end
	record.requeue = true
	return true
end

function LobbyQueue:queuedIds(): { number }
	local list = {}
	for userId, record in self._players do
		if record.queued then
			table.insert(list, userId)
		end
	end
	table.sort(list)
	return list
end

-- The match took these players: they are no longer queued, and may only press QUEUE AGAIN.
function LobbyQueue:consume(userIds: { number })
	for _, userId in userIds do
		local record = self._players[userId]
		if record then
			record.queued = false
			record.since = 0
			record.ready = false
			record.requeue = false
			record.inMatch = true
		end
	end
	self._startsAt = 0
	self._lockAt = 0
end

-- Drops the queue flag of people the match did not take (no character in time), so they do not
-- start a second match by themselves when the lobby opens again.
function LobbyQueue:dequeue(userIds: { number })
	for _, userId in userIds do
		local record = self._players[userId]
		if record and not record.inMatch then
			record.queued = false
			record.since = 0
			record.ready = false
		end
	end
	self._startsAt = 0
	self._lockAt = 0
end

-- The match is over. Groups where everybody pressed QUEUE AGAIN queue again; members who
-- pressed it alone stay ready; everything else is cleared.
function LobbyQueue:matchEnded(now: number)
	local handled: { [Group]: boolean } = {}
	for userId, record in self._players do
		if record.inMatch then
			local group = self:groupOf(userId)
			if not handled[group] then
				handled[group] = true
				local all = true
				for _, member in group.members do
					local other = self._players[member]
					if other and other.inMatch and not other.requeue then
						all = false
					end
				end
				for _, member in group.members do
					local other = self._players[member]
					if other then
						if all and other.requeue then
							other.queued = true
							other.since = now
						elseif other.requeue and member ~= group.leader then
							other.ready = true
						end
					end
				end
			end
		end
	end
	for _, record in self._players do
		record.inMatch = false
		record.requeue = false
	end
end

-- Advances the folder state. Returns the snapshot; start is set once when the countdown ended.
function LobbyQueue:tick(now: number, context: Context): Snapshot
	local count = 0
	for _, record in self._players do
		if record.queued then
			count += 1
		end
	end
	local state = "Idle"
	local start: { number }? = nil
	if context.matchRunning then
		state = "InProgress"
		self._startsAt = 0
		self._lockAt = 0
	elseif count == 0 then
		self._startsAt = 0
		self._lockAt = 0
	elseif count < context.minPlayers or not context.mapReady or not context.released then
		state = "Searching"
		self._startsAt = 0
		self._lockAt = 0
	else
		state = "Starting"
		if self._startsAt == 0 then
			self._startsAt = now + context.countdown
			self._lockAt = self._startsAt - context.lockSeconds
		elseif now >= self._startsAt then
			start = self:queuedIds()
		end
	end
	return {
		state = state,
		count = count,
		needed = context.minPlayers,
		startsAt = self._startsAt,
		lockAt = self._lockAt,
		start = start,
	}
end

return LobbyQueue
