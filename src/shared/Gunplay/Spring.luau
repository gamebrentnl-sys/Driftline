--[[
	Spring

	A damped spring on a Vector3, used for the viewmodel's kick, sway, inertia
	and landing motion. The value is pulled toward `target`; `impulse` adds
	velocity (for example one shot's kick).

	  frequency  oscillation speed in Hz (undamped)
	  damping    damping ratio: 1 = critically damped (no overshoot),
	             < 1 bouncy, > 1 sluggish

	`step(dt)` uses the exact closed-form solution of the damped harmonic
	oscillator, so the motion is identical at 30, 60, 144 or 240 FPS and it never
	explodes on a long frame (no substeps, no integration error).
]]

local Spring = {}
Spring.__index = Spring

export type Spring = typeof(setmetatable(
	{} :: {
		frequency: number,
		damping: number,
		value: Vector3,
		velocity: Vector3,
		target: Vector3,
	},
	Spring
))

function Spring.new(frequency: number, damping: number): Spring
	local self = setmetatable({}, Spring)
	self.frequency = frequency
	self.damping = damping
	self.value = Vector3.zero
	self.velocity = Vector3.zero
	self.target = Vector3.zero
	return self
end

function Spring:impulse(velocity: Vector3)
	self.velocity += velocity
end

function Spring:reset()
	self.value = self.target
	self.velocity = Vector3.zero
end

-- Coefficients of the exact solution after `t` seconds:
--   x' = x * pp + v * pv,  v' = x * vp + v * vv   (x measured from the target)
local function coefficients(omega: number, zeta: number, t: number): (number, number, number, number)
	if omega < 1e-4 then
		return 1, t, 0, 1
	end
	if zeta > 1.0001 then
		local za = -omega * zeta
		local zb = omega * math.sqrt(zeta * zeta - 1)
		local z1, z2 = za - zb, za + zb
		local e1, e2 = math.exp(z1 * t), math.exp(z2 * t)
		local inv = 1 / (2 * zb)
		local e1o, e2o = e1 * inv, e2 * inv
		local z1e1o, z2e2o = z1 * e1o, z2 * e2o
		return e1o * z2 - z2e2o + e2, -e1o + e2o, (z1e1o - z2e2o + e2) * z2, -z1e1o + z2e2o
	elseif zeta < 0.9999 then
		local oz = omega * zeta
		local alpha = omega * math.sqrt(1 - zeta * zeta)
		local e = math.exp(-oz * t)
		local c, s = math.cos(alpha * t), math.sin(alpha * t)
		local es, ec = e * s, e * c
		local eozs = e * oz * s / alpha
		return ec + eozs, es / alpha, -es * alpha - oz * eozs, ec - eozs
	else
		local e = math.exp(-omega * t)
		local te = t * e
		local tef = te * omega
		return tef + e, te, -omega * tef, -tef + e
	end
end

function Spring:step(dt: number): Vector3
	local omega = self.frequency * 2 * math.pi
	local pp, pv, vp, vv = coefficients(omega, self.damping, dt)
	local x = self.value - self.target
	local v = self.velocity
	self.value = self.target + x * pp + v * pv
	self.velocity = x * vp + v * vv
	return self.value
end

return Spring
