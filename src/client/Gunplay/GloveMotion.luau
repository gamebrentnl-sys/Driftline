-- Skin the original padded glove from its Blender rest frames. The forearm
-- and palm move as one assembly outside this local finger deformation.
local poses = require(game:GetService("ReplicatedStorage").Shared.Characters.HandPoses).Poses
local Motion = {}
local I = CFrame.identity
local function rotation(q)
	return if q then CFrame.new(0, 0, 0, q[1], q[2], q[3], q[4]) else I
end

function Motion.new(data, left)
	local self = { bones = {}, left = left, points = {}, time = 0 }
	for i, b in data.b do
		local bind = CFrame.new(b[2], b[3], b[4], b[5], b[6], b[7], b[8])
		local library = {}
		for key, pose in poses do
			library[key] = rotation(pose.bones[b[1]])
		end
		self.bones[i] = {
			name = b[1],
			bind = bind,
			inv = bind:Inverse(),
			library = library,
			pose = I,
			skin = I,
			delay = ({ 0.01, 0, 0.024, 0.043, 0.018 })[math.ceil(i / 3)] + (i - 1) % 3 * 0.012,
		}
	end
	for i, row in data.v do
		if #row > 4 then
			local p = Vector3.new(row[1], row[2], row[3])
			local item = { index = i, p = p, residual = 1, weights = {} }
			for j = 5, #row, 2 do
				local w = row[j + 1]
				item.residual -= w
				table.insert(item.weights, { self.bones[row[j]], w })
			end
			table.insert(self.points, item)
		end
	end
	return self
end

local function arc(t, a, b)
	if t <= a or t >= b then
		return 0
	end
	local s = math.sin(math.pi * (t - a) / (b - a))
	return s * s
end

function Motion.step(self, dt, info, write)
	local changed = false
	for i, b in self.bones do
		local t = (info.inspect or -1) - b.delay
		local relaxed = 0
		local desired
		if self.left then
			desired = b.library[info.pose] or I
			if info.reach > 0 then
				desired = desired:Lerp(b.library.MagGrab, info.reach)
			end
			relaxed = 0.16 * arc(t, 0.055, 0.34)
				+ 0.32 * arc(t, 0.54, 0.87)
				+ 0.22 * arc(info.draw - b.delay, 0.05, 0.78)
				+ 0.4 * arc(info.gesture - b.delay, 0, 0.92)
		else
			desired = b.library.GripTrigger:Lerp(I, 1 - info.pull)
			relaxed = 0.055 * arc(t, 0.23, 0.61) + 0.07 * arc(info.draw - b.delay, 0.18, 0.74)
		end
		local clip = info.bones and info.bones[b.name]
		if clip and info.weight > 0 then
			desired = desired:Lerp(rotation(clip), info.weight)
			relaxed *= 1 - 0.7 * info.weight
		end
		desired = desired:Lerp(b.library.Open, math.clamp(relaxed, 0, 1))
		local previous = b.pose
		local alpha = 1 - math.exp(-dt / (0.024 + b.delay * 0.42))
		local nextPose = previous:Lerp(desired, alpha)
		if
			(nextPose.LookVector - desired.LookVector).Magnitude
				+ (nextPose.UpVector - desired.UpVector).Magnitude
			< 0.001
		then
			nextPose = desired
		end
		local parent = if (i - 1) % 3 ~= 0 then self.bones[i - 1] else nil
		b.dirty = (parent and parent.dirty)
			or (nextPose.LookVector - previous.LookVector).Magnitude
					+ (nextPose.UpVector - previous.UpVector).Magnitude
				> 0.0001
		if b.dirty then
			b.pose = nextPose
			b.skin = (if parent then parent.skin else I) * b.bind * nextPose * b.inv
			changed = true
		end
	end
	if not changed then
		return 0
	end
	local count = 0
	for _, p in self.points do
		local dirty = false
		for _, w in p.weights do
			if w[1].dirty then
				dirty = true
				break
			end
		end
		if dirty then
			local value = p.p * p.residual
			for _, w in p.weights do
				value += (w[1].skin * p.p) * w[2]
			end
			write(p.index, value)
			count += 1
		end
	end
	return count
end
return Motion
