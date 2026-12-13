--[[
	ClipPlayer

	Pure sampler for the first-person animation clips (spec 10, section 6.5). Clips are
	plain Luau data written by tools/blender/export_clips.py:

	  {
	    fps = 30, length = 2.3,               -- seconds
	    tracks = {
	      Root = { times = {..}, positions = {x,y,z, x,y,z, ..}, rotations = {x,y,z,w, ..} },
	      upperarm_l = { times = {..}, rotations = {x,y,z,w, ..} },   -- bone-local, relative to bind
	      Mag = { times = {..}, positions = {..}, rotations = {..} },
	    },
	    events = { { t = 1.66, name = "MagSeat" }, .. },
	  }

	times are seconds, positions are design-space studs (weapon space), rotations are unit
	quaternions x, y, z, w (flat arrays). A track may have positions, rotations or both.
	Sampling does not allocate: it returns plain numbers. Time scaling (clips follow the
	weapon state machine's progress, never the other way round) is the caller's job.
]]

local ClipPlayer = {}

export type Track = {
	times: { number },
	positions: { number }?,
	rotations: { number }?,
}

export type Clip = {
	fps: number,
	length: number,
	tracks: { [string]: Track },
	events: { { t: number, name: string } },
}

-- Index i such that times[i] <= t < times[i + 1] (clamped), via binary search.
local function segment(times: { number }, t: number): (number, number)
	local count = #times
	if count == 1 or t <= times[1] then
		return 1, 0
	end
	if t >= times[count] then
		return count, 0
	end
	local lo, hi = 1, count
	while hi - lo > 1 do
		local mid = (lo + hi) // 2
		if times[mid] <= t then
			lo = mid
		else
			hi = mid
		end
	end
	local span = times[hi] - times[lo]
	return lo, if span > 1e-9 then (t - times[lo]) / span else 0
end

-- Position of a track at time t (x, y, z). Nil components when the track has no positions.
function ClipPlayer.position(track: Track, t: number): (number?, number?, number?)
	local p = track.positions
	if not p then
		return nil, nil, nil
	end
	local i, f = segment(track.times, t)
	local a = (i - 1) * 3
	if f == 0 then
		return p[a + 1], p[a + 2], p[a + 3]
	end
	local b = a + 3
	return p[a + 1] + (p[b + 1] - p[a + 1]) * f,
		p[a + 2] + (p[b + 2] - p[a + 2]) * f,
		p[a + 3] + (p[b + 3] - p[a + 3]) * f
end

-- Rotation of a track at time t as a unit quaternion (x, y, z, w), normalised lerp between keys.
function ClipPlayer.rotation(track: Track, t: number): (number?, number?, number?, number?)
	local r = track.rotations
	if not r then
		return nil, nil, nil, nil
	end
	local i, f = segment(track.times, t)
	local a = (i - 1) * 4
	if f == 0 then
		return r[a + 1], r[a + 2], r[a + 3], r[a + 4]
	end
	local b = a + 4
	local ax, ay, az, aw = r[a + 1], r[a + 2], r[a + 3], r[a + 4]
	local bx, by, bz, bw = r[b + 1], r[b + 2], r[b + 3], r[b + 4]
	if ax * bx + ay * by + az * bz + aw * bw < 0 then
		bx, by, bz, bw = -bx, -by, -bz, -bw
	end
	local x, y, z, w = ax + (bx - ax) * f, ay + (by - ay) * f, az + (bz - az) * f, aw + (bw - aw) * f
	local len = math.sqrt(x * x + y * y + z * z + w * w)
	if len < 1e-9 then
		return 0, 0, 0, 1
	end
	return x / len, y / len, z / len, w / len
end

-- Transform of a track at time t: CFrame from position and/or rotation (identity parts if absent).
function ClipPlayer.cframe(track: Track, t: number): CFrame
	local px, py, pz = ClipPlayer.position(track, t)
	local qx, qy, qz, qw = ClipPlayer.rotation(track, t)
	if qx then
		return CFrame.new(px or 0, py or 0, pz or 0, qx, qy, qz, qw :: number)
	end
	return CFrame.new(px or 0, py or 0, pz or 0)
end

-- Fade in and out at the ends of a clip (seconds), so overriding IK never pops.
function ClipPlayer.blendWeight(t: number, length: number, blend: number): number
	if length <= 0 or blend <= 0 then
		return 1
	end
	return math.clamp(math.min(t / blend, (length - t) / blend), 0, 1)
end

-- Names of the events with previousT < t <= currentT (a clip that restarted passes previousT = -1).
function ClipPlayer.eventsBetween(
	clip: Clip,
	previousT: number,
	currentT: number,
	out: { string }?
): { string }
	local names = out or {}
	table.clear(names)
	for _, event in clip.events do
		if event.t > previousT and event.t <= currentT then
			table.insert(names, event.name)
		end
	end
	return names
end

-- Checks that a clip table is well formed (used by tests and the exporter's self-check).
function ClipPlayer.validate(clip: Clip): { string }
	local problems = {}
	if clip.length <= 0 then
		table.insert(problems, "length must be positive")
	end
	for name, track in clip.tracks do
		local n = #track.times
		if n == 0 then
			table.insert(problems, name .. ": no keys")
		end
		for i = 2, n do
			if track.times[i] <= track.times[i - 1] then
				table.insert(problems, name .. ": times not increasing")
				break
			end
		end
		if track.positions and #track.positions ~= n * 3 then
			table.insert(problems, name .. ": positions length")
		end
		if track.rotations then
			if #track.rotations ~= n * 4 then
				table.insert(problems, name .. ": rotations length")
			else
				for i = 0, n - 1 do
					local x, y, z, w =
						track.rotations[i * 4 + 1],
						track.rotations[i * 4 + 2],
						track.rotations[i * 4 + 3],
						track.rotations[i * 4 + 4]
					if math.abs(x * x + y * y + z * z + w * w - 1) > 1e-3 then
						table.insert(problems, name .. ": quaternion not unit at key " .. (i + 1))
						break
					end
				end
			end
		end
		if track.times[n] and track.times[n] > clip.length + 1e-4 then
			table.insert(problems, name .. ": key after clip end")
		end
	end
	for _, event in clip.events do
		if event.t < 0 or event.t > clip.length + 1e-4 then
			table.insert(problems, "event " .. event.name .. " outside the clip")
		end
	end
	return problems
end

return ClipPlayer
