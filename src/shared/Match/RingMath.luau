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

--[[
	Builds the schedule BACKWARDS from an end zone (Apex-style): the final point is `endPoint`, and
	each earlier ring is placed so it contains the next one. `isValid(center, radius)` can reject
	rings (for example under 60% playable ground). Ring 0 (the start) is the map centre as in the
	forward builder. Returns nil if no valid chain was found (the caller falls back to buildSchedule).
	Containment guarantee: |c_k - c_(k+1)| + r_(k+1) <= r_k.
]]
function RingMath.buildScheduleBackward(
	rng: Random,
	rounds: { RoundConfig },
	mapCenter: Vector2,
	mapSize: number,
	startRadiusScale: number,
	edgeBias: number,
	hiddenTime: number,
	timeScale: number,
	endPoint: Vector2,
	isValid: ((Vector2, number) -> boolean)?
): { Phase }?
	local half = mapSize / 2
	local count = #rounds
	local radii = table.create(count, 0)
	for index, round in rounds do
		radii[index] = round.Diameter * mapSize / 2
	end
	local centers = table.create(count, endPoint)
	local nextCenter = endPoint
	local nextRadius = 0
	for k = count, 1, -1 do
		local radius = radii[k]
		local room = math.max(radius - nextRadius, 0)
		local inset = math.min(radius * edgeBias, half * 0.9)
		local limit = half - inset
		local chosen: Vector2? = nil
		for _ = 1, 30 do
			-- Pull the ring towards the map centre so the match keeps moving inwards.
			local angle = rng:NextNumber(0, math.pi * 2)
			local random = Vector2.new(math.cos(angle), math.sin(angle))
			local toward = mapCenter - nextCenter
			local pull = if toward.Magnitude > 1e-3 then toward.Unit else Vector2.zero
			local mix = random * 0.5 + pull * 0.5
			local direction = if mix.Magnitude > 1e-3 then mix.Unit else random
			local candidate = nextCenter + direction * room * rng:NextNumber(0.3, 0.9)
			local offset = candidate - mapCenter
			local insideMap = math.abs(offset.X) <= limit and math.abs(offset.Y) <= limit
			if insideMap and (isValid == nil or isValid(candidate, radius)) then
				chosen = candidate
				break
			end
		end
		if not chosen then
			-- Concentric fallback if that is valid.
			local offset = nextCenter - mapCenter
			local insideMap = math.abs(offset.X) <= limit and math.abs(offset.Y) <= limit
			if insideMap and (isValid == nil or isValid(nextCenter, radius)) then
				chosen = nextCenter
			else
				return nil
			end
		end
		centers[k] = chosen
		nextCenter = chosen
		nextRadius = radius
	end

	local first: Circle = { center = mapCenter, radius = half * math.sqrt(2) * startRadiusScale }
	local phases: { Phase } = {}
	table.insert(phases, {
		kind = "Hidden",
		round = 0,
		duration = hiddenTime * timeScale,
		damage = if rounds[1] then rounds[1].Damage else 0,
		from = first,
		to = first,
	})
	local current = first
	for index, round in rounds do
		local nextCircle: Circle = { center = centers[index], radius = radii[index] }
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
	table.insert(phases, {
		kind = "Closed",
		round = count,
		duration = math.huge,
		damage = if count > 0 then rounds[count].Damage else 0,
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
