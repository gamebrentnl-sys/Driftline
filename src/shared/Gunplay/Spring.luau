--[[
	Spring

	A damped spring on a Vector3, used for visual gun kick and sway. The value
	is pulled back to `target`; `impulse` adds velocity (e.g. one shot's kick).
	frequency: how fast it oscillates (Hz-ish), damping: 1 = no overshoot, <1 = bouncy.
]]

local Spring = {}
Spring.__index = Spring

function Spring.new(frequency: number, damping: number)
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
	self.value = Vector3.zero
	self.velocity = Vector3.zero
end

function Spring:step(dt: number): Vector3
	local omega = self.frequency * 2 * math.pi
	-- Small fixed substeps keep it stable at low frame rates.
	local steps = math.max(1, math.ceil(dt / (1 / 240)))
	local h = dt / steps
	for _ = 1, steps do
		local force = (self.target - self.value) * omega * omega - self.velocity * (2 * self.damping * omega)
		self.velocity += force * h
		self.value += self.velocity * h
	end
	return self.value
end

return Spring
