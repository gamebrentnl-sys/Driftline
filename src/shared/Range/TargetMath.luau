--[[
	TargetMath

	Pure maths for the range's moving targets (docs/specs/firing-range.md 7.7).
	No engine calls. Carriage positions are a function of (seed, time), so
	every client sees the same motion without any replication.

	  local x = TargetMath.carriageX(seed, Workspace:GetServerTimeNow(), "Fast")

	Modes: "Off" parks at x = 0; "Slow" / "Fast" use a fixed speed; "Random"
	re-rolls the speed (Slow or Fast) every segment. A segment is a straight
	run lasting tuning.Segment.Min..Max seconds (from a seeded hash of the
	segment index), then the carriage reverses (a run that would leave the
	rail turns back instead). The pattern is built once per (seed, mode) as a
	cycle of about tuning.CycleSeconds that ends back at x = 0, so a position
	for any time is `t mod cycleLength` and never needs a long simulation.
]]

local Ballistics = require(script.Parent.Parent.Gunplay.Ballistics)

local TargetMath = {}

export type Tuning = {
	SlowSpeed: number,
	FastSpeed: number,
	CarriageHalfTravel: number,
	CycleSeconds: number,
	Segment: { Min: number, Max: number },
}

export type Segment = { t0: number, t1: number, x0: number, x1: number }

export type Cycle = { segments: { Segment }, length: number }

TargetMath.Modes = { "Off", "Slow", "Fast", "Random" }

-- Deterministic value in [0, 1) from a number.
function TargetMath.hash(seed: number): number
	local x = math.sin(seed * 127.1 + 311.7) * 43758.5453
	return x - math.floor(x)
end

local cache: { [string]: Cycle } = {}

local function clamp(x: number, limit: number): number
	return math.max(-limit, math.min(limit, x))
end

-- The repeating motion for one (seed, mode).
function TargetMath.cycle(seed: number, mode: string, tuning: Tuning): Cycle
	local key = string.format("%s|%d|%d", mode, seed, tuning.CarriageHalfTravel)
	local cached = cache[key]
	if cached then
		return cached
	end
	local limit = tuning.CarriageHalfTravel
	local segments: { Segment } = {}
	local t = 0
	local x = 0
	local index = 0
	local dir = if TargetMath.hash(seed) < 0.5 then -1 else 1
	while t < tuning.CycleSeconds do
		index += 1
		local roll = TargetMath.hash(seed * 7.31 + index * 3.17)
		local duration = tuning.Segment.Min + roll * (tuning.Segment.Max - tuning.Segment.Min)
		local speed = if mode == "Fast" then tuning.FastSpeed else tuning.SlowSpeed
		if mode == "Random" then
			speed = if TargetMath.hash(seed * 1.9 + index * 5.3) < 0.5
				then tuning.SlowSpeed
				else tuning.FastSpeed
		end
		-- Near the end of the rail always head back inwards.
		if x >= limit - 1 then
			dir = -1
		elseif x <= -limit + 1 then
			dir = 1
		end
		local x1 = clamp(x + dir * speed * duration, limit)
		table.insert(segments, { t0 = t, t1 = t + duration, x0 = x, x1 = x1 })
		t += duration
		x = x1
		dir = -dir
	end
	-- Close the loop: drive back to the middle so the cycle repeats without a jump.
	if math.abs(x) > 1e-4 then
		local speed = if mode == "Fast" then tuning.FastSpeed else tuning.SlowSpeed
		local duration = math.abs(x) / speed
		table.insert(segments, { t0 = t, t1 = t + duration, x0 = x, x1 = 0 })
		t += duration
	end
	local result = { segments = segments, length = t }
	cache[key] = result
	return result
end

-- Carriage x (studs from the rail middle) at time t.
function TargetMath.carriageX(seed: number, t: number, mode: string, tuning: Tuning): number
	if mode == "Off" or mode == nil then
		return 0
	end
	local cycle = TargetMath.cycle(seed, mode, tuning)
	local local_t = t % cycle.length
	local segments = cycle.segments
	-- Binary search for the segment that contains local_t.
	local lo, hi = 1, #segments
	while lo < hi do
		local mid = (lo + hi) // 2
		if segments[mid].t1 <= local_t then
			lo = mid + 1
		else
			hi = mid
		end
	end
	local seg = segments[lo]
	local alpha = (local_t - seg.t0) / math.max(seg.t1 - seg.t0, 1e-6)
	return seg.x0 + (seg.x1 - seg.x0) * math.max(0, math.min(1, alpha))
end

-- Plate damage shown in the floating number. `distance` in studs, the same unit
-- GunplayServer passes to Ballistics.damageFor (not metres).
function TargetMath.damage(weapon: any, zone: string, distance: number): (number, boolean)
	return Ballistics.damageFor(weapon, if zone == "Head" then "Head" else "Body", distance)
end

return TargetMath
