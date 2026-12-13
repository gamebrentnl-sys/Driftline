--[[
	DummyBrain

	Pure movement brain for range dummies (docs/specs/firing-range.md 7.1). No
	engine calls, no Random objects: a tiny seeded generator keeps tests and
	replays deterministic.

	  local state = DummyBrain.new(seed, width)
	  local dir, speed = DummyBrain.step(state, settings, offset, t)

	`offset` is the dummy's current distance from its centre along the strafe
	axis (studs), measured by the caller. `dir` is -1, 0 or 1; `speed` studs/s.

	settings = { mode = "Still" | "Strafe" | "Random",
	             speed = "Walk" | "Run" | "Random",
	             intervals = "Fixed" | "Random" }  plus the numbers in `tuning`
	(RangeConfig.Dummies).

	Still: never moves.
	Strafe: walks one way for a segment, then the other way. A Fixed segment
	  lasts as long as crossing the whole width; a Random one 0.45-1.3 s.
	Random: like Strafe, but a segment can also be a short pause, and the
	  speed is re-rolled every segment (the reference's "random movement").
	At the edge (|offset| > width / 2) the dummy always turns back to centre.
]]

local DummyBrain = {}

export type State = {
	rng: number,
	width: number,
	dir: number,
	speed: number,
	segmentEndsAt: number,
	mode: string,
	pausedFrom: number?,
}

export type Tuning = {
	WalkSpeed: number,
	RunSpeed: number,
	RandomSegment: { Min: number, Max: number },
	RandomPauseChance: number,
	RandomPause: { Min: number, Max: number },
}

export type Settings = { mode: string, speed: string, intervals: string }

local MODULUS = 4294967296

function DummyBrain.new(seed: number, width: number): State
	return {
		rng = (math.floor(seed) * 2654435761 + 12345) % MODULUS,
		width = width,
		dir = 1,
		speed = 0,
		segmentEndsAt = -1,
		mode = "Still",
	}
end

-- Next number in [0, 1).
local function nextNumber(state: State): number
	state.rng = (state.rng * 1664525 + 1013904223) % MODULUS
	return state.rng / MODULUS
end
DummyBrain.nextNumber = nextNumber

local function between(state: State, range: { Min: number, Max: number }): number
	return range.Min + nextNumber(state) * (range.Max - range.Min)
end

local function pickSpeed(state: State, settings: Settings, tuning: Tuning): number
	if settings.speed == "Walk" then
		return tuning.WalkSpeed
	elseif settings.speed == "Random" then
		return if nextNumber(state) < 0.5 then tuning.WalkSpeed else tuning.RunSpeed
	end
	return tuning.RunSpeed
end

function DummyBrain.step(
	state: State,
	settings: Settings,
	offset: number,
	t: number,
	tuning: Tuning
): (number, number)
	if settings.mode == "Still" then
		-- Forget the segment so a later switch to Strafe starts fresh.
		state.mode = "Still"
		state.segmentEndsAt = -1
		state.dir = 0
		state.speed = tuning.WalkSpeed
		return 0, tuning.WalkSpeed
	end

	if state.mode ~= settings.mode then
		state.mode = settings.mode
		state.segmentEndsAt = -1
		if state.dir == 0 then
			state.dir = 1
		end
	end

	local half = state.width / 2
	local outside = math.abs(offset) > half
	if outside then
		-- Back toward the centre, and start a fresh segment from there.
		state.dir = if offset > 0 then -1 else 1
		state.speed = pickSpeed(state, settings, tuning)
		state.segmentEndsAt = t
			+ (
				if settings.intervals == "Fixed"
					then state.width / state.speed
					else between(state, tuning.RandomSegment)
			)
		return state.dir, state.speed
	end

	if t >= state.segmentEndsAt then
		local previous = state.dir
		if settings.mode == "Random" and nextNumber(state) < tuning.RandomPauseChance then
			-- Pause: stand still for a moment, then continue the other way.
			state.dir = 0
			state.speed = tuning.WalkSpeed
			state.segmentEndsAt = t + between(state, tuning.RandomPause)
			state.pausedFrom = if previous ~= 0 then previous else 1
		else
			local last = if previous == 0 then state.pausedFrom or 1 else previous
			state.dir = -last
			state.speed = pickSpeed(state, settings, tuning)
			if settings.intervals == "Fixed" then
				state.segmentEndsAt = t + state.width / state.speed
			else
				state.segmentEndsAt = t + between(state, tuning.RandomSegment)
			end
		end
	end
	return state.dir, state.speed
end

return DummyBrain
