--[[
	ArmIK

	Pure maths for the skinned first-person arms (spec 10, section 6.4). No engine
	calls beyond Vector3/CFrame, so it runs in the Lune unit tests.

	Everything is in "design space" (the weapon space the arms FBX is authored in).
	A "delta" is a world-axis rotation about a joint, relative to the bind pose.
	Bone.Transform for a bone with bind rotation W (design axes), parent delta Rp
	and own delta R is  W^-1 * Rp^-1 * R * W  (see boneTransform).
]]

local ArmIK = {}

export type Rig = {
	shoulder: Vector3,
	elbow: Vector3, -- bind pose
	wrist: Vector3, -- bind pose
	pole: Vector3?, -- fallback bend direction when the bind arm is straight
}

export type Result = {
	upper: CFrame, -- delta of the upper arm (rotation only)
	lower: CFrame, -- delta of the forearm
	twist: CFrame, -- delta for the twist bone (forearm + half the hand roll)
	hand: CFrame, -- delta of the hand
	elbow: Vector3, -- solved elbow position
	wrist: Vector3, -- solved wrist position (== target unless clamped)
	clamped: boolean, -- target was out of reach (hand stops short)
	roll: number, -- hand roll about the forearm, radians (before the 50 % split)
}

local EPSILON = 1e-6

-- Smallest rotation taking direction `from` onto direction `to` (rotation only).
function ArmIK.aim(from: Vector3, to: Vector3): CFrame
	local a, b = from.Unit, to.Unit
	local dot = math.clamp(a:Dot(b), -1, 1)
	if dot > 1 - 1e-9 then
		return CFrame.identity
	end
	local axis = a:Cross(b)
	if axis.Magnitude < 1e-7 then
		-- Opposite directions: turn half a circle about any perpendicular axis.
		local base = if math.abs(a.X) < 0.9 then Vector3.new(1, 0, 0) else Vector3.new(0, 1, 0)
		local perp = base:Cross(a)
		return CFrame.fromAxisAngle(perp.Unit, math.pi)
	end
	return CFrame.fromAxisAngle(axis.Unit, math.acos(dot))
end

-- Angle (radians) of the twist part of `rotation` about `axis` (swing-twist split).
function ArmIK.twistAngle(rotation: CFrame, axis: Vector3): number
	local ax, angle = rotation:ToAxisAngle()
	local s = math.sin(angle / 2)
	local vector = ax * s
	local projection = vector:Dot(axis.Unit)
	return 2 * math.atan2(projection, math.cos(angle / 2))
end

-- Elbow for a two-bone chain. Returns elbow, wrist (clamped to reach) and whether it clamped.
function ArmIK.solve(
	shoulder: Vector3,
	upperLen: number,
	lowerLen: number,
	target: Vector3,
	bendDir: Vector3
): (Vector3, Vector3, boolean)
	local toTarget = target - shoulder
	local dist = toTarget.Magnitude
	local maxReach = upperLen + lowerLen - 1e-4
	local minReach = math.abs(upperLen - lowerLen) + 1e-4
	local clamped = false
	if dist > maxReach then
		dist = maxReach
		clamped = true
	elseif dist < minReach then
		dist = minReach
		clamped = true
	end
	local forward = if toTarget.Magnitude > EPSILON then toTarget.Unit else Vector3.new(0, 0, 1)
	local wrist = shoulder + forward * dist
	local along = (upperLen * upperLen - lowerLen * lowerLen + dist * dist) / (2 * dist)
	local height = math.sqrt(math.max(upperLen * upperLen - along * along, 0))
	-- Bend direction made perpendicular to the shoulder->wrist line.
	local side = bendDir - forward * bendDir:Dot(forward)
	if side.Magnitude < 1e-5 then
		local up = Vector3.new(0, 1, 0)
		side = up - forward * up:Dot(forward)
		if side.Magnitude < 1e-5 then
			side = Vector3.new(1, 0, 0)
		end
	end
	local elbow = shoulder + forward * along + side.Unit * height
	return elbow, wrist, clamped
end

-- Full arm: deltas for upper arm, forearm, twist bone and hand.
-- `targetWrist`: where the wrist should be; `handRotation`: wanted hand rotation delta
-- (rotation about the wrist, relative to the bind pose).
function ArmIK.pose(rig: Rig, targetWrist: Vector3, handRotation: CFrame): Result
	local upperVec = rig.elbow - rig.shoulder
	local lowerVec = rig.wrist - rig.elbow
	local upperLen, lowerLen = upperVec.Magnitude, lowerVec.Magnitude

	-- Bend direction: the bind arm's own bend, else the configured pole.
	local line = rig.wrist - rig.shoulder
	local bend = rig.pole or Vector3.new(0, -1, 0)
	if line.Magnitude > EPSILON then
		local lineDir = line.Unit
		local own = upperVec - lineDir * upperVec:Dot(lineDir)
		if own.Magnitude > 0.04 then
			bend = own
		end
	end

	local elbow, wrist, clamped = ArmIK.solve(rig.shoulder, upperLen, lowerLen, targetWrist, bend)
	local upper = ArmIK.aim(upperVec, elbow - rig.shoulder)
	local lower = ArmIK.aim(upper:VectorToWorldSpace(lowerVec), wrist - elbow) * upper

	-- Hand roll about the forearm axis, relative to the forearm: half goes to the twist bone.
	local relative = lower:Inverse() * handRotation
	local roll = ArmIK.twistAngle(relative, lowerVec.Unit)
	local twist = lower * CFrame.fromAxisAngle(lowerVec.Unit, roll * 0.5)

	return {
		upper = upper,
		lower = lower,
		twist = twist,
		hand = handRotation,
		elbow = elbow,
		wrist = wrist,
		clamped = clamped,
		roll = roll,
	}
end

-- Bone.Transform (rotation only) for a bone with bind rotation `bindRotation`
-- (design axes), the delta of its parent and its own delta.
function ArmIK.boneTransform(bindRotation: CFrame, parentDelta: CFrame, delta: CFrame): CFrame
	return bindRotation:Inverse() * parentDelta:Inverse() * delta * bindRotation
end

return ArmIK
