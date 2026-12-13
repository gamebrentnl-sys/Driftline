--!strict
--[[
	ArmIK

	Pure maths for the third-person weapon hold (spec 10 task C4): a two-bone
	arm solver and the Motor6D.Transform conversion. No instances, so Lune tests
	cover it.

	Everything is in one frame (the UpperTorso's, X right, Y up, -Z forward).
	An R15 limb at rest points straight down (-Y) and its part axes equal the
	torso's, so a limb's rotation "Q" is the shortest arc from -Y to its
	direction; the Motor6D.Transform for a joint is then
	    C0rot^-1 * (parentQ^-1 * Q) * C1rot.
]]

local ArmIK = {}

local DOWN = Vector3.new(0, -1, 0)
ArmIK.Down = DOWN

-- Shortest rotation taking unit vector `a` onto unit vector `b` (identity for
-- equal vectors, a half turn about a perpendicular axis for opposite ones).
function ArmIK.fromTo(a: Vector3, b: Vector3): CFrame
	local d = math.clamp(a:Dot(b), -1, 1)
	if d > 0.999999 then
		return CFrame.identity
	end
	local axis = a:Cross(b)
	if axis.Magnitude < 1e-6 then
		-- Opposite: any perpendicular axis.
		local perp = if math.abs(a.X) < 0.9 then Vector3.new(1, 0, 0) else Vector3.new(0, 1, 0)
		axis = a:Cross(perp)
	end
	return CFrame.fromAxisAngle(axis.Unit, math.acos(d))
end

export type Solution = {
	elbow: Vector3, -- elbow joint position
	wrist: Vector3, -- wrist position actually reached (target, or clamped toward it)
	upperQ: CFrame, -- upper arm rotation (from straight down)
	lowerQ: CFrame, -- lower arm rotation (from straight down)
	stretched: boolean, -- target was out of reach and was clamped
}

--[[
	Solves shoulder -> elbow -> wrist for `target`.
	  pole        direction the elbow bends toward (need not be unit or perpendicular)
	  maxStretch  fraction of full reach allowed, 0.5..1 (target is clamped to it)
]]
function ArmIK.solve(
	shoulder: Vector3,
	target: Vector3,
	upperLen: number,
	lowerLen: number,
	pole: Vector3,
	maxStretch: number?
): Solution
	local stretch = math.clamp(maxStretch or 0.999, 0.5, 1)
	local reach = (upperLen + lowerLen) * stretch
	local minReach = math.abs(upperLen - lowerLen) + 1e-3

	local toTarget = target - shoulder
	local dist = toTarget.Magnitude
	local dir: Vector3
	if dist < 1e-4 or dist ~= dist then
		dir = DOWN -- zero-length: keep the arm hanging
		dist = minReach
	else
		dir = toTarget / dist
	end
	local stretched = dist > reach
	dist = math.clamp(dist, minReach, reach)

	-- Law of cosines: distance along `dir` to the elbow's foot point and its height.
	local along = (upperLen * upperLen - lowerLen * lowerLen + dist * dist) / (2 * dist)
	local height = math.sqrt(math.max(upperLen * upperLen - along * along, 0))

	-- Pole direction made perpendicular to the shoulder-wrist line.
	local side = pole - dir * pole:Dot(dir)
	if side.Magnitude < 1e-4 then
		-- Pole parallel to the line (or zero): any perpendicular, prefer down.
		side = DOWN - dir * DOWN:Dot(dir)
		if side.Magnitude < 1e-4 then
			side = Vector3.new(1, 0, 0) - dir * dir.X
		end
	end
	side = side.Unit

	local wrist = shoulder + dir * dist
	local elbow = shoulder + dir * along + side * height
	local upperDir = (elbow - shoulder).Unit
	local lowerDir = (wrist - elbow).Unit
	return {
		elbow = elbow,
		wrist = wrist,
		upperQ = ArmIK.fromTo(DOWN, upperDir),
		lowerQ = ArmIK.fromTo(DOWN, lowerDir),
		stretched = stretched,
	}
end

-- Motor6D.Transform of a joint whose parent limb has rotation `parentQ` and
-- whose child limb should have rotation `childQ` (both from straight down).
function ArmIK.transformFor(parentQ: CFrame, childQ: CFrame, c0: CFrame, c1: CFrame): CFrame
	return c0.Rotation:Inverse() * (parentQ:Inverse() * childQ) * c1.Rotation
end

return ArmIK
