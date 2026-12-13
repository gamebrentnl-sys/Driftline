-- HandPoses: the generated finger-pose library for the skinned first-person arms (spec 10, H2).
return function(t, place)
	local HandPoses = place.require(place.find("ReplicatedStorage.Shared.Characters.HandPoses"))

	local REQUIRED = {
		GripPistol = { "r" },
		GripTrigger = { "r" },
		Handguard = { "l" },
		Narrow = { "l" },
		Vertical = { "l" },
		Pump = { "l" },
		MagGrab = { "l" },
		Open = { "l", "r" },
		Fist = { "l", "r" },
	}

	t.test("every spec 6.3 pose exists with its sides", function()
		for name, sides in REQUIRED do
			local pose = HandPoses.Poses[name]
			t.ok(pose ~= nil, `{name} exists`)
			if pose then
				t.eq(#pose.sides, #sides, `{name} side count`)
				for i, side in sides do
					t.ok(table.find(pose.sides, side) ~= nil, `{name} has side {side} ({i})`)
				end
			end
		end
	end)

	t.test("each pose covers all 15 finger bones of each of its sides and nothing else", function()
		for name, pose in HandPoses.Poses do
			local expected = {}
			for _, side in pose.sides do
				for _, bone in HandPoses.fingerBones(side) do
					expected[bone] = true
					t.ok(pose.bones[bone] ~= nil, `{name}.{bone}`)
				end
			end
			for bone in pose.bones do
				t.ok(expected[bone] == true, `{name} has no stray bone {bone}`)
			end
		end
	end)

	t.test("rotations are unit quaternions with w >= 0", function()
		for name, pose in HandPoses.Poses do
			for bone, q in pose.bones do
				t.eq(#q, 4, `{name}.{bone} has 4 numbers`)
				local len = math.sqrt(q[1] * q[1] + q[2] * q[2] + q[3] * q[3] + q[4] * q[4])
				t.near(len, 1, 1e-4, `{name}.{bone} unit length`)
				t.ok(q[4] >= 0, `{name}.{bone} w >= 0`)
			end
		end
	end)

	t.test("the rest poses are identity (they are baked into the bind pose)", function()
		for side, name in HandPoses.Rest do
			local pose = HandPoses.Poses[name]
			t.ok(pose ~= nil, `rest pose {name} exists`)
			for _, bone in HandPoses.fingerBones(side) do
				local q = pose.bones[bone]
				t.near(q[4], 1, 1e-5, `{name}.{bone} is identity`)
			end
		end
	end)

	t.test("Fist and Open both move every finger away from the rest grip", function()
		local function angle(q)
			return 2 * math.acos(math.clamp(q[4], -1, 1))
		end
		for _, side in { "l", "r" } do
			for _, finger in { "index", "middle", "ring", "pinky" } do
				local fist, open = 0, 0
				for i = 1, 3 do
					local bone = string.format("%s_%02d_%s", finger, i, side)
					fist += angle(HandPoses.Poses.Fist.bones[bone])
					open += angle(HandPoses.Poses.Open.bones[bone])
				end
				t.ok(fist > 0.05 and open > 0.05, `{finger}_{side} both poses move away from rest`)
			end
		end
	end)

	t.test("bone names match the 39-bone arms rig naming", function()
		local bones = HandPoses.fingerBones("r")
		t.eq(#bones, 15)
		t.eq(bones[1], "thumb_01_r")
		t.eq(bones[15], "pinky_03_r")
	end)
end
