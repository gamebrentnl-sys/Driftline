--[[
	LobbyIdle (pure)

	The idle layer of a lobby rig (spec 11, 6.4): breathing, a slow weight shift,
	a head look-around every few seconds, and a fidget now and then. Every rig has its
	own seed, so the three never move in sync. Returns plain numbers (degrees and a
	0..1 envelope); HeroPreview turns them into joint rotations.

	  local idle = LobbyIdle.new(seed, LobbyConfig.Idle)
	  local out = idle:step(dt)   -- out.breath, out.shoulder, out.roll, out.knee,
	                              -- out.lookYaw, out.lookPitch, out.fidget (0..1)
]]

local LobbyIdle = {}
LobbyIdle.__index = LobbyIdle

export type Config = {
	BreathHz: number,
	BreathDeg: number,
	ShiftHz: number,
	ShiftDeg: number,
	LookEvery: { number },
	LookYaw: number,
	LookPitch: number,
	FidgetEvery: { number },
}

local TURN_TIME = 0.8
local HOLD_MIN, HOLD_MAX = 1, 2
local FIDGET_TIME = 1.6
local TAU = math.pi * 2

-- Small deterministic generator (Lune has no Random with a seed we control).
local function nextRandom(state: number): (number, number)
	state = (state * 1103515245 + 12345) % 2147483648
	return state, state / 2147483648
end

local function smooth(x: number): number
	x = math.clamp(x, 0, 1)
	return x * x * (3 - 2 * x)
end

function LobbyIdle.new(seed: number, config: Config)
	local self = setmetatable({}, LobbyIdle)
	self._config = config
	self._rng = (math.floor(seed) * 7919 + 17) % 2147483648
	self._t = 0
	self._breathPhase = 0
	self._shiftPhase = 0
	self._rng, self._breathPhase = nextRandom(self._rng)
	self._rng, self._shiftPhase = nextRandom(self._rng)
	self._breathPhase *= TAU
	self._shiftPhase *= TAU
	-- Look: idle until lookAt, then turn, hold, return.
	self._lookStart = 0
	self._lookTargetYaw = 0
	self._lookTargetPitch = 0
	self._lookHold = 0
	self._nextLook = 0
	self._nextFidget = 0
	self._fidgetStart = -100
	self._nextLook = self:_range(config.LookEvery)
	self._nextFidget = self:_range(config.FidgetEvery)
	return self
end

function LobbyIdle:_random(): number
	local value
	self._rng, value = nextRandom(self._rng)
	return value
end

function LobbyIdle:_range(range: { number }): number
	return range[1] + (range[2] - range[1]) * self:_random()
end

-- Advances by dt seconds; returns the current offsets.
function LobbyIdle:step(dt: number)
	local config = self._config
	self._t += dt
	local t = self._t

	local breath = math.sin(t * TAU * config.BreathHz + self._breathPhase)
	local shift = math.sin(t * TAU * config.ShiftHz + self._shiftPhase)

	-- Look-around state machine.
	if self._lookStart == 0 and t >= self._nextLook then
		self._lookStart = t
		self._lookTargetYaw = (self:_random() * 2 - 1) * config.LookYaw
		self._lookTargetPitch = (self:_random() * 2 - 1) * config.LookPitch
		self._lookHold = HOLD_MIN + (HOLD_MAX - HOLD_MIN) * self:_random()
	end
	local lookAmount = 0
	if self._lookStart ~= 0 then
		local u = t - self._lookStart
		if u < TURN_TIME then
			lookAmount = smooth(u / TURN_TIME)
		elseif u < TURN_TIME + self._lookHold then
			lookAmount = 1
		elseif u < TURN_TIME * 2 + self._lookHold then
			lookAmount = 1 - smooth((u - TURN_TIME - self._lookHold) / TURN_TIME)
		else
			self._lookStart = 0
			self._nextLook = t + self:_range(config.LookEvery)
		end
	end

	-- Fidget envelope (0..1..0 over FIDGET_TIME).
	if t >= self._nextFidget and t - self._fidgetStart > FIDGET_TIME then
		self._fidgetStart = t
		self._nextFidget = t + self:_range(config.FidgetEvery)
	end
	local fidgetU = (t - self._fidgetStart) / FIDGET_TIME
	local fidget = if fidgetU >= 0 and fidgetU <= 1 then math.sin(fidgetU * math.pi) else 0

	return {
		breath = breath * config.BreathDeg,
		shoulder = breath * config.BreathDeg * 0.66,
		roll = shift * config.ShiftDeg,
		knee = shift * config.ShiftDeg * 2, -- positive bends the left knee, negative the right
		lookYaw = self._lookTargetYaw * lookAmount,
		lookPitch = self._lookTargetPitch * lookAmount,
		fidget = fidget,
		fidgetU = math.clamp(fidgetU, 0, 1),
	}
end

return LobbyIdle
