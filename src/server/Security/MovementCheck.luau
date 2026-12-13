--[[
	MovementCheck

	The pure maths behind MovementMonitor, kept free of Roblox services so it
	can be unit tested. Given recent position samples of one character it says
	whether the newest movement is possible for the custom movement controller.

	It only knows distances over time. It does not try to re-simulate slides,
	wall climbs or ability launches, because the client owns that physics and
	the server sees it late and in bursts. Limits are therefore the fastest
	legal speed plus slack (see SecurityConfig.Movement).
]]

local MovementCheck = {}

export type Sample = { t: number, position: Vector3 }

export type Verdict = {
	ok: boolean,
	reason: string?,
	weight: number, -- how much the violation adds to the score
}

local OK: Verdict = { ok = true, weight = 0 }

-- samples: oldest first; the last one is the newest.
function MovementCheck.evaluate(samples: { Sample }, config): Verdict
	local count = #samples
	if count < 2 then
		return OK
	end
	local newest = samples[count]
	local previous = samples[count - 1]

	-- 1. Teleport: one sample to the next.
	local step = newest.position - previous.position
	if step.Magnitude > config.TeleportDistance then
		return { ok = false, reason = "teleport", weight = 3 }
	end

	-- 2. Speed over the window: compare against the oldest sample that is at
	-- least most of a window old, so one burst of delayed packets averages out.
	local oldest: Sample? = nil
	for i = count - 1, 1, -1 do
		local sample = samples[i]
		if newest.t - sample.t >= config.Window * 0.8 then
			oldest = sample
			break
		end
	end
	if not oldest then
		return OK
	end
	local elapsed = newest.t - oldest.t
	if elapsed <= 0 then
		return OK
	end
	local delta = newest.position - oldest.position
	local horizontal = Vector3.new(delta.X, 0, delta.Z).Magnitude
	local allowedHorizontal = config.MaxHorizontalSpeed * config.HorizontalSlack * elapsed
		+ config.HorizontalFlatSlack
	if horizontal > allowedHorizontal then
		return { ok = false, reason = "horizontal speed", weight = 1 }
	end
	local allowedUp = config.MaxUpwardSpeed * elapsed + config.UpwardFlatSlack
	if delta.Y > allowedUp then
		return { ok = false, reason = "upward speed", weight = 1 }
	end
	return OK
end

-- Average horizontal speed over roughly the last `window` seconds, or nil
-- when the samples don't cover enough time yet.
function MovementCheck.horizontalSpeed(samples: { Sample }, window: number): number?
	local count = #samples
	if count < 2 then
		return nil
	end
	local newest = samples[count]
	for i = count - 1, 1, -1 do
		local sample = samples[i]
		local elapsed = newest.t - sample.t
		if elapsed >= window * 0.8 then
			local delta = newest.position - sample.position
			return Vector3.new(delta.X, 0, delta.Z).Magnitude / elapsed
		end
	end
	return nil
end

-- Drops samples older than `keepSeconds` before `now` (in place).
function MovementCheck.trim(samples: { Sample }, now: number, keepSeconds: number)
	local cut = 0
	for i, sample in samples do
		if now - sample.t > keepSeconds then
			cut = i
		else
			break
		end
	end
	if cut > 0 then
		local count = #samples
		table.move(samples, cut + 1, count, 1)
		for i = count - cut + 1, count do
			samples[i] = nil
		end
	end
end

-- Score with exponential-free linear decay; never below 0.
function MovementCheck.decay(score: number, dt: number, perSecond: number): number
	return math.max(0, score - perSecond * dt)
end

return MovementCheck
