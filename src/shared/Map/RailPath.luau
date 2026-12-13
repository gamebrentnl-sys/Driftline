--[[
	RailPath

	Pure geometry of the freight rail line (MapLayout.Rail): sample points every
	30 studs along it, the deck height at each (ground + 22 on open stretches,
	smoothed and grade-limited), and where the access stairs go (every 250-350
	studs and at every location the line touches). The server's Rail builder
	and the Lune tests both read this, so the numbers always agree.

	Spec: docs/specs/map/p0e-greybox-rail-markers.md section 2.3.
]]

local MapHeight = require(script.Parent.MapHeight)
local MapLayout = require(script.Parent.MapLayout)

export type Sample = {
	x: number,
	z: number,
	arc: number,
	ground: number,
	deck: number,
	dx: number,
	dz: number,
	halt: boolean?,
}

local RailPath = {}

RailPath.Step = 30 -- studs between samples (also the pier spacing)
RailPath.DeckAboveGround = 22 -- just above the 21-stud climb cap
RailPath.MinDeck = 4 -- the line is never lower than this (at grade)
RailPath.EndDeck = 0.6 -- the last sample sits this far above the ground (the line ends at grade in Ferrous Quay)
RailPath.MaxDeck = 56 -- over the Shelf saddle the deck stays below this
RailPath.MaxGradeDegrees = 6 -- freight lines are gentle
RailPath.StairSpacing = 300 -- target; at most 350 between stairs
-- Stretches where the line runs at grade (a halt): { location name, radius }. The deck drops to
-- RailPath.HaltDeck above the ground inside the radius and the grade limit ramps it back up.
RailPath.Halts = { { name = "Gale Row", radius = 80 } }
RailPath.HaltDeck = 0.6

local cache: { Sample }? = nil

-- Samples along the line. Cached: the terrain function is deterministic.
function RailPath.samples(): { Sample }
	if cache then
		return cache
	end
	local step = RailPath.Step
	local points = MapLayout.Rail.points
	local out: { Sample } = {}
	local arc = 0
	for i = 1, #points - 1 do
		local a, b = points[i], points[i + 1]
		local dx, dz = b.x - a.x, b.z - a.z
		local length = math.sqrt(dx * dx + dz * dz)
		local tx, tz = dx / length, dz / length
		local count = math.floor(length / step)
		for s = 0, count do
			local d = s * step
			local x, z = a.x + tx * d, a.z + tz * d
			table.insert(out, {
				x = x,
				z = z,
				arc = arc + d,
				ground = (MapHeight.heightAt(x, z)),
				deck = 0,
				dx = tx,
				dz = tz,
			})
		end
		-- Remainder so the line reaches the vertex.
		if length - count * step > 1 then
			table.insert(out, {
				x = b.x,
				z = b.z,
				arc = arc + length,
				ground = (MapHeight.heightAt(b.x, b.z)),
				deck = 0,
				dx = tx,
				dz = tz,
			})
		end
		arc += length
	end
	-- Deck height: smoothed ground + 22, clamped, then grade-limited both ways.
	local window = 5
	local count = #out
	local maxStep = step * math.tan(math.rad(RailPath.MaxGradeDegrees))
	local deck = table.create(count, 0)
	for i = 1, count do
		local sum, n = 0, 0
		for j = math.max(1, i - window), math.min(count, i + window) do
			sum += out[j].ground
			n += 1
		end
		deck[i] = math.clamp(sum / n + RailPath.DeckAboveGround, RailPath.MinDeck, RailPath.MaxDeck)
	end
	deck[count] = out[count].ground + RailPath.EndDeck
	-- Halts: pin the deck near the ground, then keep every other sample inside the grade cone around
	-- the pinned ones (the line must descend early enough for the 6 degree limit).
	local pinned: { number } = {}
	for _, halt in RailPath.Halts do
		local location = assert(MapLayout.location(halt.name), halt.name)
		for i = 1, count do
			if math.sqrt((out[i].x - location.x) ^ 2 + (out[i].z - location.z) ^ 2) <= halt.radius then
				deck[i] = out[i].ground + RailPath.HaltDeck
				out[i].halt = true
				table.insert(pinned, i)
			end
		end
	end
	for _, j in pinned do
		for i = 1, count do
			deck[i] = math.min(deck[i], deck[j] + maxStep * math.abs(i - j))
		end
	end
	for i = 2, count do
		deck[i] = math.clamp(deck[i], deck[i - 1] - maxStep, deck[i - 1] + maxStep)
	end
	for i = count - 1, 1, -1 do
		deck[i] = math.clamp(deck[i], deck[i + 1] - maxStep, deck[i + 1] + maxStep)
	end
	for i = 1, count do
		out[i].deck = deck[i]
	end
	cache = out
	return out
end

-- Indexes (into samples) where access stairs go: every ~300 studs, plus the closest sample to every
-- location the line passes within its radius, unless a stair is already within 100 studs.
function RailPath.stairIndexes(): { number }
	local samples = RailPath.samples()
	local chosen: { number } = {}
	local nextArc = RailPath.StairSpacing / 2
	for i, sample in samples do
		if sample.arc >= nextArc then
			table.insert(chosen, i)
			nextArc = sample.arc + RailPath.StairSpacing
		end
	end
	for _, location in MapLayout.Locations do
		local bestIndex, bestDistance = 0, math.huge
		for i, sample in samples do
			local d = math.sqrt((sample.x - location.x) ^ 2 + (sample.z - location.z) ^ 2)
			if d < bestDistance then
				bestIndex, bestDistance = i, d
			end
		end
		if bestIndex > 0 and bestDistance < location.radius then
			local arc = samples[bestIndex].arc
			local tooClose = false
			for _, index in chosen do
				if math.abs(samples[index].arc - arc) < 100 then
					tooClose = true
				end
			end
			if not tooClose then
				table.insert(chosen, bestIndex)
			end
		end
	end
	table.sort(chosen)
	return chosen
end

-- Total length of the line in studs.
function RailPath.length(): number
	local samples = RailPath.samples()
	return samples[#samples].arc
end

-- Wagon placement: arc distances of the freight wagons used as deck cover.
function RailPath.wagonArcs(count: number): { number }
	local total = RailPath.length()
	local out = {}
	for i = 1, count do
		table.insert(out, total * (i - 0.5) / count)
	end
	return out
end

return RailPath
