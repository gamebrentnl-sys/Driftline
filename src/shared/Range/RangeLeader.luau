--[[
	RangeLeader

	Who may change the range's shared settings (docs/specs/firing-range.md 7.3).
	Pure bookkeeping, the server feeds it the clock and who is in the range.

	Rules
	  - The first player to enter the range becomes the leader.
	  - A leader who has been outside the range for AwaySeconds (or left the
	    game) hands over to the player who has been in the range longest.
	  - Others can take the lead only while the leader is away that long
	    (automatic hand-over normally does it first). No votes.

	  local leader = RangeLeader.new(20)
	  leader:setInRange(userId, true, t)     a player entered or left the range
	  leader:remove(userId)                  a player left the game
	  leader:update(t) -> changed?           call about twice a second
	  leader:current() -> userId?            nil when nobody is in the range
	  leader:canTakeLead(userId, t) -> boolean
	  leader:takeLead(userId, t) -> boolean
]]

local RangeLeader = {}
RangeLeader.__index = RangeLeader

function RangeLeader.new(awaySeconds: number)
	return setmetatable({
		_away = awaySeconds,
		_leader = nil :: number?,
		_leaderAwaySince = nil :: number?,
		_entered = {} :: { [number]: number }, -- userId -> time they entered, only those in range
		_known = {} :: { [number]: boolean }, -- everyone fed to us (in the game)
		_order = 0,
	}, RangeLeader)
end

function RangeLeader:current(): number?
	return self._leader
end

function RangeLeader:_setLeader(userId: number?)
	self._leader = userId
	self._leaderAwaySince = nil
end

-- The earliest-entered player in range, excluding `skip`.
function RangeLeader:_longestInRange(skip: number?): number?
	local best, bestTime = nil, math.huge
	for userId, entered in self._entered do
		if userId ~= skip and entered < bestTime then
			best, bestTime = userId, entered
		end
	end
	return best
end

function RangeLeader:setInRange(userId: number, inRange: boolean, t: number)
	self._known[userId] = true
	if inRange then
		if not self._entered[userId] then
			self._order += 1
			-- A tiny order term keeps ties (same clock tick) in arrival order.
			self._entered[userId] = t + self._order * 1e-6
		end
		if self._leader == userId then
			self._leaderAwaySince = nil
		end
		if self._leader == nil then
			self:_setLeader(userId)
		end
	else
		self._entered[userId] = nil
		if self._leader == userId and not self._leaderAwaySince then
			self._leaderAwaySince = t
		end
	end
end

function RangeLeader:remove(userId: number)
	self._known[userId] = nil
	self._entered[userId] = nil
	if self._leader == userId then
		self:_setLeader(self:_longestInRange(userId))
	end
end

-- Hands over when the leader has been away long enough. Returns true if the leader changed.
function RangeLeader:update(t: number): boolean
	local leader = self._leader
	if leader == nil then
		local successor = self:_longestInRange(nil)
		if successor then
			self:_setLeader(successor)
			return true
		end
		return false
	end
	local away = self._leaderAwaySince
	if away and t - away >= self._away then
		local successor = self:_longestInRange(leader)
		if successor then
			self:_setLeader(successor)
			return true
		end
		-- Nobody else is in the range: the leader stays (they may come back).
	end
	return false
end

function RangeLeader:canTakeLead(userId: number, t: number): boolean
	if not self._entered[userId] or self._leader == userId then
		return false
	end
	if self._leader == nil then
		return true
	end
	local away = self._leaderAwaySince
	return away ~= nil and t - away >= self._away
end

function RangeLeader:takeLead(userId: number, t: number): boolean
	if not self:canTakeLead(userId, t) then
		return false
	end
	self:_setLeader(userId)
	return true
end

return RangeLeader
