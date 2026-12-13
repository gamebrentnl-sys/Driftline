--[[
	FakeRandom: a deterministic stand-in for Roblox's Random class.
	Same seed, same sequence, on every machine. Not the same numbers as
	Roblox's PCG generator, only the same API (NextNumber, NextInteger, Clone).
]]

local FakeRandom = {}
FakeRandom.__index = FakeRandom

local MOD = 2 ^ 31 - 1 -- Park-Miller minimal standard generator
local MUL = 48271

function FakeRandom.new(seed: number?)
	local s = math.floor(math.abs(seed or 12345)) % MOD
	if s == 0 then
		s = 1
	end
	return setmetatable({ seed = s }, FakeRandom)
end

local function step(self): number
	self.seed = (self.seed * MUL) % MOD
	return (self.seed - 1) / (MOD - 1) -- [0, 1)
end

function FakeRandom:NextNumber(min: number?, max: number?): number
	local u = step(self)
	if min == nil then
		return u
	end
	return min + (max - min) * u
end

function FakeRandom:NextInteger(min: number, max: number): number
	return math.min(max, min + math.floor(step(self) * (max - min + 1)))
end

function FakeRandom:Clone()
	return setmetatable({ seed = self.seed }, FakeRandom)
end

return FakeRandom
