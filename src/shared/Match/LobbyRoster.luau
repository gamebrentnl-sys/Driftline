--[[
	LobbyRoster (pure)

	The lobby squads players make with invites before a match. Knows only user ids
	and a clock, so every rule can be tested without Roblox.

	Rules: invites expire, a squad holds at most maxSize players, one inviter has at
	most maxPending open invites, accepting leaves your old squad, a leader who
	leaves hands over to the next member, and a squad of one dissolves.
]]

local LobbyRoster = {}
LobbyRoster.__index = LobbyRoster

type Squad = { id: number, leader: number, members: { number } }
type Invite = { from: number, to: number, expiresAt: number }

function LobbyRoster.new(maxSize: number, expiry: number, maxPending: number)
	local self = setmetatable({}, LobbyRoster)
	self._maxSize = maxSize
	self._expiry = expiry
	self._maxPending = maxPending
	self._squads = {} :: { [number]: Squad }
	self._of = {} :: { [number]: Squad } -- userId -> squad
	self._invites = {} :: { Invite }
	self._nextId = 1
	return self
end

function LobbyRoster:squadIdOf(userId: number): number
	local squad = self._of[userId]
	return if squad then squad.id else 0
end

function LobbyRoster:isLeader(userId: number): boolean
	local squad = self._of[userId]
	return squad ~= nil and squad.leader == userId
end

function LobbyRoster:membersOf(userId: number): { number }
	local squad = self._of[userId]
	return if squad then table.clone(squad.members) else { userId }
end

function LobbyRoster:prune(now: number)
	for i = #self._invites, 1, -1 do
		if self._invites[i].expiresAt <= now then
			table.remove(self._invites, i)
		end
	end
end

function LobbyRoster:_findInvite(from: number, to: number): (Invite?, number?)
	for index, invite in self._invites do
		if invite.from == from and invite.to == to then
			return invite, index
		end
	end
	return nil, nil
end

function LobbyRoster:pendingFor(to: number, now: number): { number }
	self:prune(now)
	local list = {}
	for _, invite in self._invites do
		if invite.to == to then
			table.insert(list, invite.from)
		end
	end
	return list
end

-- Returns ok, reason.
function LobbyRoster:invite(from: number, to: number, now: number): (boolean, string?)
	self:prune(now)
	if from == to then
		return false, "self"
	end
	local squad = self._of[from]
	if squad and #squad.members >= self._maxSize then
		return false, "squad full"
	end
	if squad and self._of[to] == squad then
		return false, "already in squad"
	end
	local pending = 0
	for _, invite in self._invites do
		if invite.from == from then
			pending += 1
		end
	end
	local existing = self:_findInvite(from, to)
	if existing then
		existing.expiresAt = now + self._expiry
		return true
	end
	if pending >= self._maxPending then
		return false, "too many invites"
	end
	table.insert(self._invites, { from = from, to = to, expiresAt = now + self._expiry })
	return true
end

function LobbyRoster:_remove(userId: number)
	local squad = self._of[userId]
	if not squad then
		return
	end
	self._of[userId] = nil
	table.remove(squad.members, table.find(squad.members, userId))
	if #squad.members <= 1 then
		for _, member in squad.members do
			self._of[member] = nil
		end
		self._squads[squad.id] = nil
	elseif squad.leader == userId then
		squad.leader = squad.members[1]
	end
end

-- The invited player joins the inviter's squad (created now if the inviter had none).
function LobbyRoster:accept(to: number, from: number, now: number): (boolean, string?)
	self:prune(now)
	local invite, index = self:_findInvite(from, to)
	if not invite then
		return false, "no invite"
	end
	table.remove(self._invites, index :: number)
	local squad = self._of[from]
	if squad and #squad.members >= self._maxSize then
		return false, "squad full"
	end
	if squad and self._of[to] == squad then
		return true
	end
	self:_remove(to)
	-- Leaving may have dissolved the squad the inviter is in.
	squad = self._of[from]
	if not squad then
		squad = { id = self._nextId, leader = from, members = { from } }
		self._nextId += 1
		self._squads[squad.id] = squad
		self._of[from] = squad
	end
	table.insert(squad.members, to)
	self._of[to] = squad
	return true
end

function LobbyRoster:decline(to: number, from: number): boolean
	local invite, index = self:_findInvite(from, to)
	if invite then
		table.remove(self._invites, index :: number)
	end
	return invite ~= nil
end

function LobbyRoster:leave(userId: number)
	self:_remove(userId)
end

-- Leader removes a member. Returns ok, reason.
function LobbyRoster:kick(leader: number, target: number): (boolean, string?)
	local squad = self._of[leader]
	if not squad or squad.leader ~= leader then
		return false, "not leader"
	end
	if target == leader or self._of[target] ~= squad then
		return false, "not a member"
	end
	self:_remove(target)
	return true
end

-- A player left the server: drop them and every invite they sent or received.
function LobbyRoster:removePlayer(userId: number)
	self:_remove(userId)
	for i = #self._invites, 1, -1 do
		local invite = self._invites[i]
		if invite.from == userId or invite.to == userId then
			table.remove(self._invites, i)
		end
	end
end

-- Every user id that is in some lobby squad (to refresh attributes).
function LobbyRoster:allMembers(): { number }
	local list = {}
	for userId in self._of do
		table.insert(list, userId)
	end
	return list
end

return LobbyRoster
