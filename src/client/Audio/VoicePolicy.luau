--[[
	VoicePolicy

	Pure decision logic for the voice pool, kept free of Roblox instances so it
	can be unit tested (tests/audio).

	choose(candidates, priority, now) -> index?
	  candidates: array of { busy, priority, startedAt, loudness }
	  1. a free voice wins;
	  2. otherwise steal the voice with the lowest priority below `priority`;
	     ties go to the quietest, then the oldest;
	  3. if every busy voice outranks the new sound, return nil (drop it).

	sampleCurve(curve, distance) -> gain
	  Linear interpolation over a { [distance] = gain } table (the format
	  AudioEmitter:SetDistanceAttenuation takes). Beyond the last point the
	  last gain holds.
]]

local VoicePolicy = {}

export type Candidate = { busy: boolean, priority: number, startedAt: number, loudness: number }

function VoicePolicy.choose(candidates: { Candidate }, priority: number, _now: number): number?
	local best: number? = nil
	for index, candidate in candidates do
		if not candidate.busy then
			return index
		end
		if candidate.priority < priority then
			if not best then
				best = index
			else
				local current = candidates[best]
				if
					candidate.priority < current.priority
					or (
						candidate.priority == current.priority
						and (
							candidate.loudness < current.loudness
							or (
								candidate.loudness == current.loudness
								and candidate.startedAt < current.startedAt
							)
						)
					)
				then
					best = index
				end
			end
		end
	end
	return best
end

function VoicePolicy.sampleCurve(curve: { [number]: number }, distance: number): number
	local points = {}
	for d, gain in curve do
		table.insert(points, { d, gain })
	end
	if #points == 0 then
		return 1
	end
	table.sort(points, function(a, b)
		return a[1] < b[1]
	end)
	if distance <= points[1][1] then
		return points[1][2]
	end
	for i = 2, #points do
		local a, b = points[i - 1], points[i]
		if distance <= b[1] then
			local t = (distance - a[1]) / (b[1] - a[1])
			return a[2] + (b[2] - a[2]) * t
		end
	end
	return points[#points][2]
end

return VoicePolicy
