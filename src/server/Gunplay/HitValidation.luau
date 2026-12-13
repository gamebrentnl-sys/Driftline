--[[
	HitValidation

	The pure checks behind GunplayServer: argument validation, the fire-time
	window, the bullet path error and the lag-compensation rewind window.
	No Instances, remotes or services: only numbers, vectors and tables, so
	these rules can be unit-tested headless (tests/gunplay, tests/specs).

	Every function takes the values it needs (config tables, ping, the time),
	and returns plain results. Codes are short strings the client may see
	(GunplayNet Rejected); details are for server logs only.
]]

local HitValidation = {}

export type LagConfig = {
	MaxRewind: number,
	InterpolationDelay: number,
	ExtraRewindMargin: number,
	PathTolerance: number,
	FireTimeTolerance: number,
}

-- A real number: not NaN, not infinite.
function HitValidation.isFinite(value: any): boolean
	return type(value) == "number" and value == value and value > -math.huge and value < math.huge
end

-- A Vector3 with only real components.
function HitValidation.isVector(value: any): boolean
	if typeof(value) ~= "Vector3" then
		return false
	end
	return HitValidation.isFinite(value.X)
		and HitValidation.isFinite(value.Y)
		and HitValidation.isFinite(value.Z)
end

-- Is value a number in [low, high] (and not NaN)?
function HitValidation.isNumberIn(value: any, low: number, high: number): boolean
	return HitValidation.isFinite(value) and value >= low and value <= high
end

--[[
	Checks the shape of a Fire request. pellets = the weapon's pellet count.
	Returns ok, code, detail.
]]
function HitValidation.fireArgs(
	shotId: any,
	fireTime: any,
	origin: any,
	directions: any,
	pellets: number
): (boolean, string?, string?)
	if not HitValidation.isFinite(shotId) or shotId % 1 ~= 0 then
		return false, "invalid", "bad shot id"
	end
	if not HitValidation.isFinite(fireTime) then
		return false, "invalid", "bad fire time"
	end
	if not HitValidation.isVector(origin) then
		return false, "invalid", "bad origin"
	end
	if type(directions) ~= "table" or #directions ~= pellets then
		return false, "invalid", "wrong pellet count"
	end
	for _, direction in directions do
		if not HitValidation.isVector(direction) or math.abs(direction.Magnitude - 1) > 0.01 then
			return false, "invalid", "bad direction"
		end
	end
	return true, nil, nil
end

--[[
	The fire-time window. A client's timestamp may be a little in the future
	(clock error) and as far in the past as its ping plus tolerance. Anything
	older is clamped, so a fake old timestamp can't push the rewind further
	back than MaxRewind (QA bug B5).

	Returns ok, the fire time to record (clamped), code, detail.
]]
function HitValidation.fireTime(
	fireTime: number,
	now: number,
	ping: number,
	lag: LagConfig
): (boolean, number, string?, string?)
	if fireTime > now + lag.FireTimeTolerance then
		return false, fireTime, "timing", string.format("fire time %.2fs in the future", fireTime - now)
	end
	-- Very old: not a lagging client, a replay.
	if fireTime < now - ping - 1 - lag.FireTimeTolerance then
		return false, fireTime, "timing", string.format("fire time %.2fs in the past", now - fireTime)
	end
	local earliest = now - ping - lag.FireTimeTolerance
	return true, math.max(fireTime, earliest), nil, nil
end

-- Where a bullet is after t seconds (same formula as Ballistics.positionAt).
function HitValidation.positionAt(origin: Vector3, velocity: Vector3, gravity: number, t: number): Vector3
	return origin + velocity * t + Vector3.new(0, -0.5 * gravity * t * t, 0)
end

-- How far the claimed hit sits from the simulated bullet at that flight time.
function HitValidation.pathError(
	origin: Vector3,
	velocity: Vector3,
	gravity: number,
	flightTime: number,
	hitPosition: Vector3
): number
	return (HitValidation.positionAt(origin, velocity, gravity, flightTime) - hitPosition).Magnitude
end

--[[
	Checks one entry of a Hit batch: { shotId, pellet, hitPart, hitPosition, flightTime }.
	pelletCount and used come from the recorded shot. maxLifetime = ProjectileMaxLifetime.
	Returns ok, code, detail. (The hit part itself is checked by the caller.)
]]
function HitValidation.hitArgs(
	hit: any,
	pelletCount: number,
	used: { [number]: boolean },
	maxLifetime: number
): (boolean, string?, string?)
	if type(hit) ~= "table" then
		return false, "invalid", "hit is not a table"
	end
	local pellet, hitPosition, flightTime = hit[2], hit[4], hit[5]
	if not HitValidation.isNumberIn(pellet, 1, pelletCount) or pellet % 1 ~= 0 then
		return false, "invalid", "bad pellet"
	end
	if used[pellet] then
		return false, "invalid", "reused pellet"
	end
	if not HitValidation.isVector(hitPosition) then
		return false, "invalid", "bad hit position"
	end
	-- NaN fails here too (QA finding G1).
	if not HitValidation.isNumberIn(flightTime, 0, maxLifetime) then
		return false, "invalid", "bad flight time"
	end
	return true, nil, nil
end

--[[
	How far back the server may look for the target: the shooter's ping, half
	the target's (if it's a player), Roblox's interpolation delay and a margin,
	never more than MaxRewind.
]]
function HitValidation.rewindWindow(shooterPing: number, targetPing: number?, lag: LagConfig): number
	local window = shooterPing + (targetPing or 0) * 0.5 + lag.InterpolationDelay + lag.ExtraRewindMargin
	return math.min(window, lag.MaxRewind)
end

-- Muzzle check allowance: fixed tolerance + distance the shooter could move in
-- their ping. speed should be server-observed, not the client's claim.
function HitValidation.muzzleAllowance(tolerance: number, speed: number, ping: number): number
	return tolerance + math.clamp(speed, 0, 100) * (ping + 0.1)
end

return HitValidation
