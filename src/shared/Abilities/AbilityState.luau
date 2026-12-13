--[[
	AbilityState

	Pure maths for tactical charges and the ultimate meter. No instances, no
	services: the server, the client prediction and the HUD all call the same
	functions, so they can never disagree about how much is charged.

	Tactical charges (Apex model):
	  - `charges` are ready right now; `nextAt` is the server time at which the
	    next charge finishes (0 when every charge is ready).
	  - Charges come back one at a time: when one finishes and you are still
	    short, the next one starts right away.
	  - Using a charge while full starts the recharge clock. Some abilities start
	    the clock only after they end (`delay`), like Apex abilities that have a
	    duration.

	Ultimate meter:
	  - Stored as `base` (0-1) measured at server time `stamp`, plus a constant
	    passive rate of 1 / chargeTime per second. Nothing has to tick on the
	    server: the current value is worked out whenever someone asks.
	  - Ultimate Accelerant style items add a flat amount (see AbilityConfig).
]]

local AbilityState = {}

-- Charges ready at time `now`, and the time the next one finishes (0 = full).
function AbilityState.chargesAt(
	charges: number,
	nextAt: number,
	maxCharges: number,
	cooldown: number,
	now: number
): (number, number)
	if charges >= maxCharges then
		return maxCharges, 0
	end
	if nextAt <= 0 then
		-- Short of charges but no clock running: should not happen, recover by starting one.
		return charges, now + cooldown
	end
	while charges < maxCharges and now >= nextAt do
		charges += 1
		if charges < maxCharges then
			nextAt += cooldown
		else
			nextAt = 0
		end
	end
	return charges, nextAt
end

--[[
	Spends one charge at time `now`. Returns the new (charges, nextAt), or nil if
	nothing was ready. `delay` pushes the start of the recharge back (abilities
	whose cooldown begins when their effect ends).
]]
function AbilityState.consume(
	charges: number,
	nextAt: number,
	maxCharges: number,
	cooldown: number,
	now: number,
	delay: number?
): (number?, number?)
	charges, nextAt = AbilityState.chargesAt(charges, nextAt, maxCharges, cooldown, now)
	if charges < 1 then
		return nil, nil
	end
	charges -= 1
	if nextAt <= 0 then
		nextAt = now + (delay or 0) + cooldown
	end
	return charges, nextAt
end

-- Gives back one charge (used when a cast is interrupted or a deployable is picked up).
function AbilityState.refund(
	charges: number,
	nextAt: number,
	maxCharges: number,
	cooldown: number,
	now: number
): (number, number)
	charges, nextAt = AbilityState.chargesAt(charges, nextAt, maxCharges, cooldown, now)
	charges = math.min(charges + 1, maxCharges)
	if charges >= maxCharges then
		nextAt = 0
	end
	return charges, nextAt
end

-- Seconds until the next charge finishes (0 if full).
function AbilityState.timeToNextCharge(nextAt: number, now: number): number
	if nextAt <= 0 then
		return 0
	end
	return math.max(0, nextAt - now)
end

-- Ultimate meter (0-1) at time `now`.
function AbilityState.ultAt(base: number, stamp: number, chargeTime: number, now: number): number
	if chargeTime <= 0 then
		return 1
	end
	return math.clamp(base + math.max(0, now - stamp) / chargeTime, 0, 1)
end

-- Seconds until the ultimate is full (0 if ready).
function AbilityState.ultTimeLeft(base: number, stamp: number, chargeTime: number, now: number): number
	return (1 - AbilityState.ultAt(base, stamp, chargeTime, now)) * chargeTime
end

return AbilityState
