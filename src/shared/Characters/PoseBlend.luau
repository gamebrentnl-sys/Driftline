--[[
	PoseBlend

	Blends the finger poses of HandPoses (spec 10, section 6.3) into one rotation per
	finger bone. Pure data maths (no engine calls): per bone the pose quaternions
	are averaged by weight (normalised lerp, sign-aligned), which is exact enough for
	the small angles between poses and cheap.

	  PoseBlend.blend("l", { Handguard = 0.7, MagGrab = 0.3 }) -> { [bone] = {x,y,z,w} }

	Weights need not add up to 1; they are normalised. A pose that does not cover
	the side is ignored. No weights at all give the rest pose (identity).
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local HandPoses = require(ReplicatedStorage.Shared.Characters.HandPoses)

local PoseBlend = {}

export type Quat = { number }

local IDENTITY: Quat = { 0, 0, 0, 1 }

function PoseBlend.blend(side: string, weights: { [string]: number }): { [string]: Quat }
	local bones = HandPoses.fingerBones(side)
	local total = 0
	local used = {}
	for name, weight in weights do
		local pose = HandPoses.Poses[name]
		if pose and weight > 1e-4 and table.find(pose.sides, side) then
			total += weight
			table.insert(used, { pose = pose, weight = weight })
		end
	end
	local out: { [string]: Quat } = {}
	for _, bone in bones do
		if total <= 0 then
			out[bone] = IDENTITY
			continue
		end
		local x, y, z, w = 0, 0, 0, 0
		for _, entry in used do
			local q = entry.pose.bones[bone] or IDENTITY
			local f = entry.weight / total
			-- Keep every quaternion in the same hemisphere as the identity.
			local sign = if q[4] < 0 then -1 else 1
			x += q[1] * f * sign
			y += q[2] * f * sign
			z += q[3] * f * sign
			w += q[4] * f * sign
		end
		local len = math.sqrt(x * x + y * y + z * z + w * w)
		if len < 1e-9 then
			out[bone] = IDENTITY
		else
			out[bone] = { x / len, y / len, z / len, w / len }
		end
	end
	return out
end

-- Bone.Transform for one blended quaternion.
function PoseBlend.toCFrame(q: Quat): CFrame
	return CFrame.new(0, 0, 0, q[1], q[2], q[3], q[4])
end

-- Stable string key of a weight table (to skip recomputing when nothing changed).
function PoseBlend.key(weights: { [string]: number }): string
	local names = {}
	for name in weights do
		table.insert(names, name)
	end
	table.sort(names)
	local parts = {}
	for _, name in names do
		table.insert(parts, string.format("%s=%.2f", name, weights[name]))
	end
	return table.concat(parts, ",")
end

return PoseBlend
