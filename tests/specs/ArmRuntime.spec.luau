-- Runtime maths of the skinned first-person arms (spec 10, H3): two-bone IK, pose blending,
-- viewmodel FOV emulation, screen coverage and the Kestrel framing targets.
local fs = require("@lune/fs")
local roblox = require("@lune/roblox")
local serde = require("@lune/serde")
local Vector3, CFrame = roblox.Vector3, roblox.CFrame

return function(t, place)
	local ArmIK = place.require(place.find("ReplicatedStorage.Shared.Gunplay.ArmIK"))
	local PoseBlend = place.require(place.find("ReplicatedStorage.Shared.Characters.PoseBlend"))
	local HandPoses = place.require(place.find("ReplicatedStorage.Shared.Characters.HandPoses"))
	local ViewmodelFov = place.require(place.find("ReplicatedStorage.Shared.Gunplay.ViewmodelFov"))
	local ViewCoverage = place.require(place.find("ReplicatedStorage.Shared.Gunplay.ViewCoverage"))
	local Config = place.require(place.find("ReplicatedStorage.Shared.Gunplay.GunplayConfig"))

	local function near(a: Vector3, b: Vector3, tol: number, label: string)
		t.near((a - b).Magnitude, 0, tol, label)
	end

	-- Rest arm of the Kestrel left arm (design studs, from KestrelArmsV3_report.txt).
	local rig = {
		shoulder = Vector3.new(-0.556, -0.978, 0.286),
		elbow = Vector3.new(-0.469, -0.629, -0.500),
		wrist = Vector3.new(-0.170, -0.245, -1.200),
	}

	t.test("IK: the bind target gives identity deltas", function()
		local r = ArmIK.pose(rig, rig.wrist, CFrame.identity)
		near(r.elbow, rig.elbow, 1e-3, "elbow")
		near(r.wrist, rig.wrist, 1e-3, "wrist")
		t.ok(not r.clamped, "not clamped")
		local ax, angle = r.upper:ToAxisAngle()
		t.near(angle, 0, 1e-3, "upper arm does not turn")
		t.near(r.roll, 0, 1e-3, "no roll")
	end)

	t.test("IK: reachable targets are hit exactly with the right bone lengths", function()
		local upperLen = (rig.elbow - rig.shoulder).Magnitude
		local lowerLen = (rig.wrist - rig.elbow).Magnitude
		for _, offset in
			{ Vector3.new(0, -0.4, 0.1), Vector3.new(0.2, -0.5, 0.3), Vector3.new(-0.1, 0.1, 0.2) }
		do
			local target = rig.wrist + offset
			local r = ArmIK.pose(rig, target, CFrame.identity)
			if not r.clamped then
				near(r.wrist, target, 1e-3, "wrist reaches the target")
			end
			t.near((r.elbow - rig.shoulder).Magnitude, upperLen, 1e-3, "upper arm length kept")
			t.near((r.wrist - r.elbow).Magnitude, lowerLen, 1e-3, "forearm length kept")
		end
	end)

	t.test("IK: an unreachable target stops short on the line to it, no NaN", function()
		local target = rig.shoulder + Vector3.new(0, -5, -5)
		local r = ArmIK.pose(rig, target, CFrame.identity)
		t.ok(r.clamped, "clamped")
		local reach = (rig.elbow - rig.shoulder).Magnitude + (rig.wrist - rig.elbow).Magnitude
		t.near((r.wrist - rig.shoulder).Magnitude, reach, 1e-2, "fully extended")
		t.ok(r.elbow.X == r.elbow.X and r.wrist.Y == r.wrist.Y, "finite")
		-- target on the shoulder itself
		local r2 = ArmIK.pose(rig, rig.shoulder, CFrame.identity)
		t.ok(r2.elbow.X == r2.elbow.X, "finite at the shoulder")
	end)

	t.test("IK: the elbow keeps bending to the bind side", function()
		local bindBend = rig.elbow - (rig.shoulder + (rig.wrist - rig.shoulder) * 0.5)
		local r = ArmIK.pose(rig, rig.wrist + Vector3.new(0, -0.3, 0.2), CFrame.identity)
		local mid = rig.shoulder + (r.wrist - rig.shoulder) * 0.5
		t.ok((r.elbow - mid):Dot(bindBend) > 0, "elbow on the same side")
	end)

	t.test("IK: bone transforms reproduce the solved joints (forward kinematics check)", function()
		-- Bind rotations: identity for all bones (the arms FBX rest frame), so a bone's
		-- Transform equals parentDelta^-1 * delta; chaining them must give the deltas back.
		local target = rig.wrist + Vector3.new(0.1, -0.35, 0.15)
		local handRot = CFrame.fromAxisAngle(Vector3.new(0, 0, 1), math.rad(-15))
		local r = ArmIK.pose(rig, target, handRot)
		local tUpper = ArmIK.boneTransform(CFrame.identity, CFrame.identity, r.upper)
		local tLower = ArmIK.boneTransform(CFrame.identity, r.upper, r.lower)
		local tHand = ArmIK.boneTransform(CFrame.identity, r.lower, r.hand)
		local lowerWorld = tUpper * tLower
		local handWorld = lowerWorld * tHand
		local function same(a, b)
			for _, axis in { Vector3.xAxis, Vector3.yAxis, Vector3.zAxis } do
				if (a:VectorToWorldSpace(axis) - b:VectorToWorldSpace(axis)).Magnitude > 1e-4 then
					return false
				end
			end
			return true
		end
		t.ok(same(lowerWorld, r.lower), "forearm delta recovered")
		t.ok(same(handWorld, r.hand), "hand delta recovered")
		-- Joint positions through the chain: elbow = shoulder + upper * (elbow - shoulder).
		near(
			rig.shoulder + r.upper:VectorToWorldSpace(rig.elbow - rig.shoulder),
			r.elbow,
			1e-3,
			"elbow via bones"
		)
		near(r.elbow + r.lower:VectorToWorldSpace(rig.wrist - rig.elbow), r.wrist, 1e-3, "wrist via bones")
	end)

	t.test("IK: half of the hand roll goes to the twist bone", function()
		local roll = math.rad(40)
		local forearmAxis = (rig.wrist - rig.elbow).Unit
		local r = ArmIK.pose(rig, rig.wrist, CFrame.fromAxisAngle(forearmAxis, roll))
		t.near(r.roll, roll, 1e-3, "measured roll")
		local relative = r.lower:Inverse() * r.twist
		t.near(ArmIK.twistAngle(relative, forearmAxis), roll / 2, 1e-3, "twist bone takes half")
	end)

	t.test("PoseBlend: weights, normalisation and rest pose", function()
		local rest = PoseBlend.blend("l", {})
		for _, bone in HandPoses.fingerBones("l") do
			t.eq(rest[bone][4], 1, bone .. " rest")
		end
		local pure = PoseBlend.blend("l", { Fist = 1 })
		local fist = HandPoses.Poses.Fist.bones.index_02_l
		t.near(pure.index_02_l[1], fist[1], 1e-4, "pure pose x")
		local half = PoseBlend.blend("l", { Fist = 1, Open = 1 })
		for _, bone in HandPoses.fingerBones("l") do
			local q = half[bone]
			t.near(math.sqrt(q[1] ^ 2 + q[2] ^ 2 + q[3] ^ 2 + q[4] ^ 2), 1, 1e-4, bone .. " unit")
		end
		-- Weights are normalised: 2 x Fist == 1 x Fist.
		local doubled = PoseBlend.blend("l", { Fist = 2 })
		t.near(doubled.index_02_l[1], pure.index_02_l[1], 1e-5, "normalised")
		-- A pose that does not cover the side is ignored.
		local ignored = PoseBlend.blend("l", { GripPistol = 1 })
		t.eq(ignored.index_02_l[4], 1, "right-only pose ignored on the left")
		t.eq(PoseBlend.key({ A = 0.5, B = 0.25 }), "A=0.50,B=0.25", "stable key")
	end)

	t.test("FOV: scale formula and pivot invariance", function()
		t.near(ViewmodelFov.scaleFor(70, 70), 1, 1e-9, "same fov")
		t.near(
			ViewmodelFov.scaleFor(80, 70),
			math.tan(math.rad(40)) / math.tan(math.rad(35)),
			1e-9,
			"80 vs 70"
		)
		t.ok(ViewmodelFov.scaleFor(100, 70) > ViewmodelFov.scaleFor(80, 70), "wider fov scales more")
		local pivot = Vector3.new(0, -0.25, -0.9)
		near(ViewmodelFov.map(pivot, 1.4, pivot), pivot, 1e-9, "pivot stays")
		-- The pivot lands at the same screen position at every FOV after hipOffset().
		local hip = Vector3.new(0.95, -0.4, -1.1)
		local reference
		for _, fov in { 70, 80, 90, 100 } do
			local s = ViewmodelFov.scaleFor(fov, 70)
			local cam = ViewmodelFov.map(pivot, s, pivot) + ViewmodelFov.hipOffset(hip, s, pivot)
			local x, y = ViewCoverage.project(cam, fov, 16 / 9)
			if not reference then
				reference = { x, y }
			end
			t.near(x, reference[1], 1e-6, `pivot x at {fov}`)
			t.near(y, reference[2], 1e-6, `pivot y at {fov}`)
		end
	end)

	t.test("coverage: hull rasterisation", function()
		local square = { { 0, 0 }, { 0.5, 0 }, { 0.5, 0.5 }, { 0, 0.5 }, { 0.25, 0.25 } }
		t.near(ViewCoverage.fraction({ square }, 96, 54), 0.25, 0.02, "quarter of the screen")
		t.near(ViewCoverage.fraction({ square, square }, 96, 54), 0.25, 0.02, "overlap counted once")
		t.eq(ViewCoverage.fraction({}, 96, 54), 0, "nothing")
		local x = ViewCoverage.project(Vector3.new(0, 0, 1), 70, 16 / 9)
		t.eq(x, nil, "behind the camera")
	end)

	-- Kestrel framing: real box corners of the Kestrel and arms FBX (tools/blender/viewmodel_framing.py).
	local data = serde.decode("json", fs.readFile("tests/fixtures/KestrelFraming.json"))
	local VM = Config.Viewmodel
	local function frame(fov: number)
		local s = ViewmodelFov.scaleFor(fov, VM.Fov.Reference)
		local pivot = VM.Fov.Pivot
		local hip = CFrame.new(ViewmodelFov.hipOffset(VM.HipOffset, s, pivot))
			* CFrame.Angles(
				math.rad(VM.HipRotation.X),
				math.rad(VM.HipRotation.Y),
				math.rad(VM.HipRotation.Z)
			)
		local function screen(p: Vector3)
			return ViewCoverage.project(hip:PointToWorldSpace(ViewmodelFov.map(p, s, pivot)), fov, 16 / 9)
		end
		local function corners(lo, hi)
			local out = {}
			for _, x in { lo[1], hi[1] } do
				for _, y in { lo[2], hi[2] } do
					for _, z in { lo[3], hi[3] } do
						local px, py = screen(Vector3.new(x, y, z))
						if px then
							table.insert(out, { px, py })
						end
					end
				end
			end
			return out
		end
		local sets = {}
		for _, box in data.gunBoxes do
			table.insert(sets, corners(box[2], box[3]))
		end
		for _, p in data.armBones do
			table.insert(
				sets,
				corners({ p[1] - 0.08, p[2] - 0.08, p[3] - 0.08 }, { p[1] + 0.08, p[2] + 0.08, p[3] + 0.08 })
			)
		end
		local mx, my = screen(Vector3.new(data.muzzle[1], data.muzzle[2], data.muzzle[3]))
		local sx, sy = screen(Vector3.new(data.support[1], data.support[2], data.support[3]))
		return ViewCoverage.fraction(sets, 96, 54), mx, my, sx, sy
	end

	t.test("framing: muzzle and support hand stay in their windows at FOV 70-100", function()
		for _, fov in { 70, 80, 90, 100 } do
			local _, mx, my, sx, sy = frame(fov)
			t.ok(mx >= 0.575 and mx <= 0.625, `muzzle x {mx} at {fov}`)
			t.ok(my >= 0.52 and my <= 0.58, `muzzle y {my} at {fov}`)
			t.ok(sx >= 0.60 and sx <= 0.72, `support x {sx} at {fov}`)
			-- Spec window is y 70-85; the gap to the muzzle window makes ~66-70 the best fit (spec 14c).
			t.ok(sy >= 0.64 and sy <= 0.72, `support y {sy} at {fov}`)
		end
	end)

	t.test("framing: coverage does not depend on the world FOV (box-hull measure)", function()
		local reference = frame(70)
		for _, fov in { 80, 90, 100 } do
			local coverage = frame(fov)
			t.ok(math.abs(coverage - reference) <= 0.03, `coverage {coverage} vs {reference} at {fov}`)
		end
	end)

	t.test("config: every weapon has a left hand pose that exists", function()
		for id, entry in VM.PerWeapon do
			local pose = HandPoses.Poses[entry.LeftHandPose]
			t.ok(pose ~= nil and table.find(pose.sides, "l") ~= nil, `{id}.LeftHandPose`)
		end
	end)
end
