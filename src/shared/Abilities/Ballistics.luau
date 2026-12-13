--[[
	Ballistics

	Steps a thrown object (darts, posts) through the world with raycasts. The
	server uses the result to place the real object; the throwing client runs
	the same maths to fly a predicted copy right away, so both land in the
	same spot.
]]

local Ballistics = {}

export type ThrowResult = {
	points: { Vector3 }, -- path, one point per step (for the client's predicted copy)
	position: Vector3, -- where it ended up
	normal: Vector3, -- surface normal at the landing spot (up if it never hit)
	instance: Instance?, -- what it hit (nil if it ran out of time)
	flightTime: number,
}

local STEP = 1 / 60

function Ballistics.throw(
	origin: Vector3,
	velocity: Vector3,
	gravity: number,
	params: RaycastParams,
	maxTime: number
): ThrowResult
	local points = { origin }
	local position = origin
	local t = 0
	while t < maxTime do
		local nextVelocity = velocity - Vector3.new(0, gravity * STEP, 0)
		local delta = (velocity + nextVelocity) * 0.5 * STEP
		local hit = workspace:Raycast(position, delta, params)
		if hit then
			local fraction = (hit.Position - position).Magnitude / math.max(delta.Magnitude, 1e-4)
			t += STEP * fraction
			table.insert(points, hit.Position)
			return {
				points = points,
				position = hit.Position,
				normal = hit.Normal,
				instance = hit.Instance,
				flightTime = t,
			}
		end
		position += delta
		velocity = nextVelocity
		t += STEP
		table.insert(points, position)
	end
	return {
		points = points,
		position = position,
		normal = Vector3.yAxis,
		instance = nil,
		flightTime = t,
	}
end

-- Position along a throw's path at time `t` (for animating the predicted copy).
function Ballistics.sample(result: ThrowResult, t: number): Vector3
	local points = result.points
	local index = math.clamp(t / STEP + 1, 1, #points)
	local i = math.floor(index)
	local a = points[i]
	local b = points[math.min(i + 1, #points)]
	return a:Lerp(b, index - i)
end

return Ballistics
