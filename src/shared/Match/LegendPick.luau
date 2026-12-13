--[[
	LegendPick (pure)

	One squad's legend select. Players pick one at a time in `order`; a legend
	can only be taken once per squad (unless the squad is bigger than the roster
	of legends). A turn that runs out locks in the player's preferred legend if
	it is still free, else the first free one. The last picker is the jumpmaster.

	Times are plain numbers (server time) so tests can drive the clock.
]]

local LegendPick = {}
LegendPick.__index = LegendPick

export type Pick = { userId: number, legend: string }

function LegendPick.new(
	order: { number },
	legends: { string },
	turnTime: number,
	startTime: number,
	preferred: { [number]: string }?
)
	local self = setmetatable({}, LegendPick)
	self._order = table.clone(order)
	self._legends = legends
	self._turnTime = turnTime
	self._preferred = preferred or {}
	self._picks = {} :: { Pick }
	self._turnEndsAt = startTime + turnTime
	return self
end

function LegendPick:_current(): number?
	return self._order[#self._picks + 1]
end

function LegendPick:current(): number?
	return self:_current()
end

function LegendPick:turnEndsAt(): number
	return self._turnEndsAt
end

function LegendPick:isDone(): boolean
	return self:_current() == nil
end

function LegendPick:picks(): { Pick }
	return self._picks
end

function LegendPick:legendOf(userId: number): string?
	for _, pick in self._picks do
		if pick.userId == userId then
			return pick.legend
		end
	end
	return nil
end

function LegendPick:isTaken(legend: string): boolean
	for _, pick in self._picks do
		if pick.legend == legend then
			return true
		end
	end
	return false
end

-- True when every legend is already taken (a squad bigger than the legend list).
function LegendPick:_allTaken(): boolean
	for _, legend in self._legends do
		if not self:isTaken(legend) then
			return false
		end
	end
	return true
end

function LegendPick:_valid(legend: string): boolean
	return table.find(self._legends, legend) ~= nil
end

function LegendPick:_lock(userId: number, legend: string, now: number)
	table.insert(self._picks, { userId = userId, legend = legend })
	self._turnEndsAt = now + self._turnTime
end

-- Returns ok, reason ("not done" / "not your turn" / "unknown legend" / "taken").
function LegendPick:pick(userId: number, legend: string, now: number): (boolean, string?)
	if self:isDone() then
		return false, "done"
	end
	if self:_current() ~= userId then
		return false, "not your turn"
	end
	if not self:_valid(legend) then
		return false, "unknown legend"
	end
	if self:isTaken(legend) and not self:_allTaken() then
		return false, "taken"
	end
	self:_lock(userId, legend, now)
	return true
end

function LegendPick:_autoLegend(userId: number): string
	local preferred = self._preferred[userId]
	if preferred and self:_valid(preferred) and not self:isTaken(preferred) then
		return preferred
	end
	for _, legend in self._legends do
		if not self:isTaken(legend) then
			return legend
		end
	end
	return if preferred and self:_valid(preferred) then preferred else self._legends[1]
end

-- Locks in the current player's legend when their turn ran out. Returns the picks made.
function LegendPick:tick(now: number): { Pick }
	local made = {}
	if not self:isDone() and now >= self._turnEndsAt then
		local userId = self:_current() :: number
		local legend = self:_autoLegend(userId)
		self:_lock(userId, legend, now)
		table.insert(made, { userId = userId, legend = legend })
	end
	return made
end

-- A player left. If it was their turn the next player starts a fresh turn.
function LegendPick:remove(userId: number, now: number)
	local index = table.find(self._order, userId)
	if not index then
		return
	end
	local wasCurrent = self:_current() == userId
	table.remove(self._order, index)
	for i = #self._picks, 1, -1 do
		if self._picks[i].userId == userId then
			table.remove(self._picks, i)
		end
	end
	if wasCurrent then
		self._turnEndsAt = now + self._turnTime
	end
end

-- The last player to pick (Apex default), or nil until someone has picked.
function LegendPick:jumpmaster(): number?
	local last = self._picks[#self._picks]
	return if last then last.userId else nil
end

return LegendPick
