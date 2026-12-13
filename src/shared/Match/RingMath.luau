--[[
	RingMath

	Pure ring maths with no side effects, shared by the server (damage) and the
	clients (drawing). Circles live on the ground plane: a Vector2 centre is
	(world X, world Z), radius in studs.
]]

local RingMath = {}

export type Circle = {
	center: Vector2,
	radius: number,
}

export type Phase = {
	kind: string, -- "Hidden" | "Preview" | "Closing" | "Closed"
	round: number, -- 1-based; 0 before ring 1 is revealed
	duration: number, -- seconds (math.huge for "Closed")
	damage: number, -- per tick while outside
	from: Circle,
	to: Circle,
}

local MAX_TRIES = 40

function RingMath.flat(position: Vector3): Vector2
	return Vector2.new(position.X, position.Z)
end

function RingMath.lerpCircle(from: Circle, to: Circle, alpha: number): Circle
	alpha = math.clamp(alpha, 0, 1)
	return {
		center = from.center:Lerp(to.center, alpha),
		radius = from.radius + (to.radius - from.radius) * alpha,
	}
end

function RingMath.isOutside(position: Vector2, circle: Circle): boolean
	return (position - circle.center).Magnitude > circle.radius
end

-- A uniformly random point in a disc.
local function randomInDisc(rng: Random, center: Vector2, radius: number): Vector2
	local angle = rng:NextNumber(0, math.pi * 2)
	local distance = radius * math.sqrt(rng:NextNumber())
	return center + Vector2.new(math.cos(angle), math.sin(angle)) * distance
end

--[[
	Picks the centre of the next ring. The next ring always lies fully inside the
	current one (like Apex), and its centre stays inside the map, inset by
	edgeBias × its radius, so rings don't hug the map edge.
	isValid (optional) can reject spots, for example over water.
]]
function RingMath.pickNextCenter(
	rng: Random,
	current: Circle,
	nextRadius: number,
	mapCenter: Vector2,
	mapHalfSize: number,
	edgeBias: number,
	isValid: ((Vector2) -> boolean)?
): Vector2
	local freedom = math.max(current.radius - nextRadius, 0)
	local inset = math.min(nextRadius * edgeBias, mapHalfSize * 0.9)
	local limit = mapHalfSize - inset
	for _ = 1, MAX_TRIES do
		local candidate = randomInDisc(rng, current.center, freedom)
		local offset = candidate - mapCenter
		local insideMap = math.abs(offset.X) <= limit and math.abs(offset.Y) <= limit
		if insideMap and (isValid == nil or isValid(candidate)) then
			return candidate
		end
	end
	return current.center
end

export type RoundConfig = {
	Wait: number,
	Close: number,
	Damage: number,
	Diameter: number,
}

--[[
	Builds the whole ring schedule for one match: a hidden phase, then a preview
	and a closing phase per round, then the closed final ring.
	timeScale shortens every wait and close (short-match debug mode).
]]
function RingMath.buildSchedule(
	rng: Random,
	rounds: { RoundConfig },
	mapCenter: Vector2,
	mapSize: number,
	startRadiusScale: number,
	edgeBias: number,
	hiddenTime: number,
	timeScale: number,
	isValid: ((Vector2) -> boolean)?
): { Phase }
	local half = mapSize / 2
	local first: Circle = {
		center = mapCenter,
		radius = half * math.sqrt(2) * startRadiusScale,
	}
	local phases: { Phase } = {}
	local firstDamage = if rounds[1] then rounds[1].Damage else 0
	table.insert(phases, {
		kind = "Hidden",
		round = 0,
		duration = hiddenTime * timeScale,
		damage = firstDamage,
		from = first,
		to = first,
	})

	local current = first
	for index, round in rounds do
		local radius = round.Diameter * mapSize / 2
		local center = RingMath.pickNextCenter(rng, current, radius, mapCenter, half, edgeBias, isValid)
		local nextCircle: Circle = { center = center, radius = radius }
		table.insert(phases, {
			kind = "Preview",
			round = index,
			duration = round.Wait * timeScale,
			damage = round.Damage,
			from = current,
			to = nextCircle,
		})
		table.insert(phases, {
			kind = "Closing",
			round = index,
			duration = round.Close * timeScale,
			damage = round.Damage,
			from = current,
			to = nextCircle,
		})
		current = nextCircle
	end

	local lastDamage = if #rounds > 0 then rounds[#rounds].Damage else 0
	table.insert(phases, {
		kind = "Closed",
		round = #rounds,
		duration = math.huge,
		damage = lastDamage,
		from = current,
		to = current,
	})
	return phases
end

-- The circle players are measured against during a phase, `elapsed` seconds in.
function RingMath.circleAt(phase: Phase, elapsed: number): Circle
	if phase.kind == "Closing" and phase.duration > 0 then
		return RingMath.lerpCircle(phase.from, phase.to, elapsed / phase.duration)
	elseif phase.kind == "Closing" then
		return phase.to
	end
	return phase.from
end

return RingMath
