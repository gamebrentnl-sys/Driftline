--[[
	Cable

	Pure geometry for ziplines and balloon cables (shared by server, client and
	the Lune tests). A cable runs from A to B; it may sag in Y only, as a
	parabola: point(t) = A + (B - A)·t - (0, 4·sag·t·(1 - t), 0), t in [0, 1].
	sag is the drop at the middle in studs (≤ 3% of the length by the build
	rules). t is NOT arc length: move along the cable with
	t += speed·dt / |tangent(t)|.

	A Roblox Beam draws the same curve exactly when both control points sit a
	third of the way along the chord and 4/3·sag below it (see Cable.beamCurve).
]]

local Cable = {}
Cable.__index = Cable

export type Cable = {
	a: Vector3,
	b: Vector3,
	sag: number,
	chord: Vector3,
	length: number,
	vertical: boolean,
	id: string,
}

local LENGTH_SAMPLES = 24
local NEWTON_STEPS = 4

-- Angle of the chord above or below the horizon, in degrees.
function Cable.chordAngle(a: Vector3, b: Vector3): number
	local d = b - a
	local flat = math.sqrt(d.X * d.X + d.Z * d.Z)
	return math.deg(math.atan2(math.abs(d.Y), flat))
end

function Cable.new(id: string, a: Vector3, b: Vector3, sag: number?, verticalAngle: number?): Cable
	local self = setmetatable({}, Cable) :: any
	self.id = id
	self.a = a
	self.b = b
	self.sag = math.max(sag or 0, 0)
	self.chord = b - a
	self.vertical = Cable.chordAngle(a, b) >= (verticalAngle or 45)
	-- Arc length by sampling (only used for timing and checks).
	local length = 0
	local previous = a
	for i = 1, LENGTH_SAMPLES do
		local point = self:point(i / LENGTH_SAMPLES)
		length += (point - previous).Magnitude
		previous = point
	end
	self.length = length
	return self
end

function Cable.point(self: Cable, t: number): Vector3
	t = math.clamp(t, 0, 1)
	return self.a + self.chord * t - Vector3.new(0, 4 * self.sag * t * (1 - t), 0)
end

-- Derivative of point(t) (not normalised).
function Cable.tangent(self: Cable, t: number): Vector3
	t = math.clamp(t, 0, 1)
	return self.chord - Vector3.new(0, 4 * self.sag * (1 - 2 * t), 0)
end

function Cable.direction(self: Cable, t: number): Vector3
	local tangent = Cable.tangent(self, t)
	local m = tangent.Magnitude
	return if m > 1e-6 then tangent / m else Vector3.new(0, 1, 0)
end

-- t of the point on the cable closest to `position` (clamped to the ends).
function Cable.closestT(self: Cable, position: Vector3): number
	local chord = self.chord
	local lengthSq = chord:Dot(chord)
	if lengthSq < 1e-9 then
		return 0
	end
	local t = math.clamp((position - self.a):Dot(chord) / lengthSq, 0, 1)
	if self.sag <= 1e-6 then
		return t
	end
	-- Newton steps on f(t) = (p(t) - x)·p'(t) = 0. p'' = (0, 8·sag, 0).
	local second = Vector3.new(0, 8 * self.sag, 0)
	for _ = 1, NEWTON_STEPS do
		local offset = Cable.point(self, t) - position
		local tangent = Cable.tangent(self, t)
		local f = offset:Dot(tangent)
		local df = tangent:Dot(tangent) + offset:Dot(second)
		if math.abs(df) < 1e-9 then
			break
		end
		t = math.clamp(t - f / df, 0, 1)
	end
	return t
end

-- Closest point, its t and the distance to it.
function Cable.closest(self: Cable, position: Vector3): (Vector3, number, number)
	local t = Cable.closestT(self, position)
	local point = Cable.point(self, t)
	return point, t, (point - position).Magnitude
end

-- How far t moves for `distance` studs along the cable at t.
function Cable.advance(self: Cable, t: number, distance: number): number
	local speed = Cable.tangent(self, t).Magnitude
	if speed < 1e-6 then
		return t
	end
	return math.clamp(t + distance / speed, 0, 1)
end

-- Lowest point of the cable's curve (for clearance checks): samples count points.
function Cable.samples(self: Cable, step: number): { Vector3 }
	local count = math.max(2, math.ceil(self.length / step) + 1)
	local points = table.create(count)
	for i = 0, count - 1 do
		table.insert(points, Cable.point(self, i / (count - 1)))
	end
	return points
end

-- Beam curve sizes that reproduce the parabola: returns the two control-point
-- offsets (world vectors) from A and from B. Beam.CurveSize0 = |c0| along
-- Attachment0's X axis = c0.Unit, CurveSize1 = -|c1| along Attachment1's X = c1.Unit.
function Cable.beamCurve(self: Cable): (Vector3, Vector3)
	local drop = Vector3.new(0, -4 / 3 * self.sag, 0)
	local c0 = self.chord / 3 + drop
	local c1 = -self.chord / 3 + drop
	return c0, c1
end

-- Which way along the cable (+1 toward B, -1 toward A) for a look direction.
-- Vertical cables always go up.
function Cable.travelSign(self: Cable, t: number, look: Vector3): number
	if self.vertical then
		return if self.chord.Y >= 0 then 1 else -1
	end
	return if Cable.direction(self, t):Dot(look) >= 0 then 1 else -1
end

-- Validation of a cable's dimensions against the build rules. Returns a list of
-- problems (empty when fine). heightAt (optional) gives ground height for clearance.
function Cable.check(
	self: Cable,
	rules: {
		MinLength: number,
		MaxLength: number,
		MaxSagRatio: number,
		MinClearance: number,
		ClearanceStep: number,
	},
	heightAt: ((x: number, z: number) -> number)?,
	endMargin: number?
): { string }
	local problems = {}
	if self.length < rules.MinLength then
		table.insert(problems, string.format("too short (%.0f studs)", self.length))
	elseif self.length > rules.MaxLength then
		table.insert(problems, string.format("too long (%.0f studs)", self.length))
	end
	if self.sag > rules.MaxSagRatio * self.length + 1e-6 then
		table.insert(problems, string.format("sag %.1f over %.0f%%", self.sag, rules.MaxSagRatio * 100))
	end
	if heightAt then
		-- Skip the ends (they sit on poles at grab height) by endMargin studs.
		local margin = endMargin or 0
		local worst, worstAt = math.huge, nil
		for _, point in Cable.samples(self, rules.ClearanceStep) do
			local fromA = (point - self.a).Magnitude
			local fromB = (point - self.b).Magnitude
			if fromA >= margin and fromB >= margin then
				local clearance = point.Y - heightAt(point.X, point.Z)
				if clearance < worst then
					worst, worstAt = clearance, point
				end
			end
		end
		if worstAt and worst < rules.MinClearance then
			table.insert(
				problems,
				string.format(
					"clearance %.1f studs at (%.0f, %.0f, %.0f)",
					worst,
					worstAt.X,
					worstAt.Y,
					worstAt.Z
				)
			)
		end
	end
	return problems
end

return Cable
