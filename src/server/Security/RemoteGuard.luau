--[[
	RemoteGuard

	Small shared helpers for checking what clients send over remotes. Every
	OnServerEvent handler should treat its arguments as hostile: any type, NaN,
	infinity, huge tables, wrong player state.

	Validators (return true only for clean values):
	  RemoteGuard.isFiniteNumber(v)              number, not NaN, not ±inf
	  RemoteGuard.isNumberIn(v, min, max)        finite and within [min, max]
	  RemoteGuard.isInteger(v, min?, max?)       finite whole number (in range)
	  RemoteGuard.isFiniteVector(v, maxMag?)     Vector3 with finite parts
	  RemoteGuard.isUnitVector(v, tol?)          finite Vector3 of length ~1
	  RemoteGuard.isShortString(v, maxLen)       string no longer than maxLen
	  RemoteGuard.isOneOf(v, set)                v is a key of `set` (or a value of a list)
	  RemoteGuard.isArray(v, maxLen)             table with keys 1..n only, n <= maxLen

	Rate limiting (token bucket per player per key):
	  local limiter = RemoteGuard.newLimiter(rate, burst, clock?)
	  if not limiter:allow(player) then ... end
	  limiter:forget(player)                     on PlayerRemoving

	Rejection log (throttled, counts per player and reason):
	  RemoteGuard.reject(player, "MatchRemote", "landed while still high up")
	  RemoteGuard.stats()                        { [reason] = count } for tests and debug

	Nothing here punishes a player. It only refuses and records.
]]

local SecurityConfig = require(script.Parent.SecurityConfig)

local RemoteGuard = {}

-- ─── Validators ─────────────────────────────────────────────────────────────

function RemoteGuard.isFiniteNumber(v: any): boolean
	return type(v) == "number" and v == v and v ~= math.huge and v ~= -math.huge
end

function RemoteGuard.isNumberIn(v: any, min: number, max: number): boolean
	return RemoteGuard.isFiniteNumber(v) and v >= min and v <= max
end

function RemoteGuard.isInteger(v: any, min: number?, max: number?): boolean
	if not RemoteGuard.isFiniteNumber(v) or v % 1 ~= 0 then
		return false
	end
	if min and v < min then
		return false
	end
	if max and v > max then
		return false
	end
	return true
end

function RemoteGuard.isFiniteVector(v: any, maxMagnitude: number?): boolean
	if typeof(v) ~= "Vector3" then
		return false
	end
	if
		not (
			RemoteGuard.isFiniteNumber(v.X)
			and RemoteGuard.isFiniteNumber(v.Y)
			and RemoteGuard.isFiniteNumber(v.Z)
		)
	then
		return false
	end
	return v.Magnitude <= (maxMagnitude or 1e6)
end

function RemoteGuard.isUnitVector(v: any, tolerance: number?): boolean
	return RemoteGuard.isFiniteVector(v) and math.abs(v.Magnitude - 1) <= (tolerance or 0.01)
end

function RemoteGuard.isShortString(v: any, maxLength: number): boolean
	return type(v) == "string" and #v <= maxLength
end

-- `set` may be a dictionary ({ Jump = "Jump" } or { Jump = true }) or a list.
function RemoteGuard.isOneOf(v: any, set: { [any]: any }): boolean
	if v == nil then
		return false
	end
	if set[v] ~= nil then
		return true
	end
	for _, value in set do
		if value == v then
			return true
		end
	end
	return false
end

function RemoteGuard.isArray(v: any, maxLength: number): boolean
	if type(v) ~= "table" then
		return false
	end
	local count = 0
	for key in v do
		count += 1
		if count > maxLength or type(key) ~= "number" then
			return false
		end
	end
	return count == #v
end

-- ─── Rate limiter ───────────────────────────────────────────────────────────

export type Limiter = {
	rate: number,
	burst: number,
	clock: () -> number,
	buckets: { [any]: { tokens: number, last: number } },
	allow: (self: Limiter, key: any, cost: number?) -> boolean,
	forget: (self: Limiter, key: any) -> (),
}

local Limiter = {}
Limiter.__index = Limiter

function Limiter.allow(self: Limiter, key: any, cost: number?): boolean
	local t = self.clock()
	local bucket = self.buckets[key]
	if not bucket then
		bucket = { tokens = self.burst, last = t }
		self.buckets[key] = bucket
	end
	bucket.tokens = math.min(self.burst, bucket.tokens + (t - bucket.last) * self.rate)
	bucket.last = t
	local price = cost or 1
	if bucket.tokens < price then
		return false
	end
	bucket.tokens -= price
	return true
end

function Limiter.forget(self: Limiter, key: any)
	self.buckets[key] = nil
end

function RemoteGuard.newLimiter(rate: number, burst: number, clock: (() -> number)?): Limiter
	return setmetatable({
		rate = rate,
		burst = burst,
		clock = clock or os.clock,
		buckets = {},
	}, Limiter) :: any
end

-- ─── Rejection log ──────────────────────────────────────────────────────────

local totals: { [string]: number } = {}
local pending: { [string]: { count: number, lastLog: number } } = {}

local function playerLabel(player: any): string
	if typeof(player) == "Instance" then
		return string.format("%s (%d)", player.Name, player.UserId)
	end
	return tostring(player)
end

-- Records a refused request. Never errors, never punishes.
function RemoteGuard.reject(player: any, remote: string, reason: string)
	local key = remote .. ": " .. reason
	totals[key] = (totals[key] or 0) + 1
	if not SecurityConfig.Log.Enabled then
		return
	end
	local label = playerLabel(player)
	local logKey = label .. "|" .. key
	local entry = pending[logKey]
	local t = os.clock()
	if not entry then
		entry = { count = 0, lastLog = -math.huge }
		pending[logKey] = entry
	end
	entry.count += 1
	if t - entry.lastLog >= SecurityConfig.Log.LogInterval then
		warn(string.format("[Security] refused %s from %s (x%d)", key, label, entry.count))
		entry.count = 0
		entry.lastLog = t
	end
end

-- Drops the per-player log entries (call on PlayerRemoving).
function RemoteGuard.forgetPlayer(player: any)
	local prefix = playerLabel(player) .. "|"
	for key in pending do
		if string.sub(key, 1, #prefix) == prefix then
			pending[key] = nil
		end
	end
end

function RemoteGuard.stats(): { [string]: number }
	return table.clone(totals)
end

function RemoteGuard.resetStats()
	table.clear(totals)
	table.clear(pending)
end

return RemoteGuard
