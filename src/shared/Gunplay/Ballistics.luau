--[[
	Ballistics

	Pure gunplay math shared by client and server: projectile paths, spread,
	pellet patterns, recoil pattern lookup and damage. No side effects, so the
	server can re-run exactly what the client did when it validates a hit.
]]

local Ballistics = {}

-- Position of a projectile after t seconds (constant gravity, no drag).
function Ballistics.positionAt(origin: Vector3, velocity: Vector3, gravity: number, t: number): Vector3
	return origin + velocity * t + Vector3.new(0, -0.5 * gravity * t * t, 0)
end

function Ballistics.velocityAt(velocity: Vector3, gravity: number, t: number): Vector3
	return velocity + Vector3.new(0, -gravity * t, 0)
end

function Ballistics.gravityFor(config, weapon): number
	return config.ProjectileGravity * weapon.GravityScale
end

--[[
	Turns an aim CFrame into a shot direction offset by (right, up) degrees in the
	aim's own frame. Used for spread, pellet patterns and jitter.
]]
function Ballistics.offsetDirection(aim: CFrame, rightDegrees: number, upDegrees: number): Vector3
	return (aim * CFrame.Angles(math.rad(upDegrees), -math.rad(rightDegrees), 0)).LookVector
end

-- A random point in a circle of the given radius (uniform over the area).
function Ballistics.randomInCircle(rng: Random, radius: number): Vector2
	local r = radius * math.sqrt(rng:NextNumber())
	local theta = rng:NextNumber() * math.pi * 2
	return Vector2.new(math.cos(theta) * r, math.sin(theta) * r)
end

--[[
	All pellet directions for one trigger pull.
	  aim          camera CFrame at the moment of firing
	  spreadWidth  current full cone width (degrees) for this shot
	  patternRadius (shotguns) current pattern radius in degrees
]]
function Ballistics.shotDirections(
	weapon,
	aim: CFrame,
	spreadWidth: number,
	patternRadius: number?,
	rng: Random
): { Vector3 }
	local directions = {}
	-- One random offset for the whole shot: a shotgun's pattern moves as a unit.
	local center = Ballistics.randomInCircle(rng, spreadWidth / 2)
	if weapon.PelletPattern then
		local radius = patternRadius or weapon.PatternRadius
		for i = 1, weapon.Pellets do
			local spot = weapon.PelletPattern[((i - 1) % #weapon.PelletPattern) + 1]
			local jitter = Ballistics.randomInCircle(rng, weapon.PelletJitter or 0)
			local offset = center + spot * radius + jitter
			table.insert(directions, Ballistics.offsetDirection(aim, offset.X, offset.Y))
		end
	else
		for _ = 1, weapon.Pellets do
			table.insert(directions, Ballistics.offsetDirection(aim, center.X, center.Y))
			center = Ballistics.randomInCircle(rng, spreadWidth / 2)
		end
	end
	return directions
end

-- Recoil for the n-th shot of a spray (1-based). Returns pitch up, yaw right (degrees).
function Ballistics.recoilFor(weapon, shotIndex: number): (number, number)
	local pattern = weapon.Recoil
	local count = #pattern
	local index = shotIndex
	if index > count then
		local loopFrom = math.clamp(weapon.RecoilLoopFrom or 1, 1, count)
		local loopLength = count - loopFrom + 1
		index = loopFrom + ((index - count - 1) % loopLength)
	end
	local entry = pattern[index]
	return entry[1] * weapon.RecoilScale, entry[2] * weapon.RecoilScale
end

-- Damage of one bullet/pellet on a zone. Returns damage and whether it counted as a headshot.
function Ballistics.damageFor(weapon, zone: string, distance: number): (number, boolean)
	if zone == "Head" and distance <= weapon.HeadshotMaxDistance then
		return math.floor(weapon.Damage * weapon.HeadMultiplier), true
	elseif zone == "Legs" then
		return math.floor(weapon.Damage * weapon.LegMultiplier), false
	end
	return weapon.Damage, false
end

--[[
	Applies damage to a shield + health pool the Apex way: the shield takes it
	first, and whatever is left over from the hit that breaks it goes to health.
	Returns new shield, new health, shield damage dealt, health damage dealt.
]]
function Ballistics.applyToPool(
	shield: number,
	health: number,
	amount: number,
	bypassShield: boolean?
): (number, number, number, number)
	local shieldDamage = 0
	if not bypassShield and shield > 0 then
		shieldDamage = math.min(shield, amount)
		shield -= shieldDamage
		amount -= shieldDamage
	end
	local healthDamage = math.min(health, amount)
	health -= healthDamage
	return shield, health, shieldDamage, healthDamage
end

-- Seconds between shots.
function Ballistics.fireInterval(weapon): number
	return 60 / weapon.RPM
end

-- Vertical field of view after zooming by `zoom` (1 = no zoom).
function Ballistics.zoomedFieldOfView(baseFov: number, zoom: number): number
	return math.deg(2 * math.atan(math.tan(math.rad(baseFov) / 2) / zoom))
end

return Ballistics
