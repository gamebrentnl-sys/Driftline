-- Authored bone rotations (clips, hand poses) on an imported rig whose bones have other
-- local axes than the Blender rig: the limb must end up where the clip was authored.
local roblox = require("@lune/roblox")
local Vector3, CFrame = roblox.Vector3, roblox.CFrame

return function(t, place)
	local BoneFrames = place.require(place.find("ReplicatedStorage.Shared.Gunplay.BoneFrames"))
	local ArmRest = place.require(place.find("ReplicatedStorage.Shared.Characters.ArmRest"))
	local ClipPlayer = place.require(place.find("ReplicatedStorage.Shared.Gunplay.ClipPlayer"))
	local Clips = place.require(place.find("ReplicatedStorage.Shared.Gunplay.Clips"))
	local HandPoses = place.require(place.find("ReplicatedStorage.Shared.Characters.HandPoses"))

	local CHAIN = { "upperarm_l", "lowerarm_l", "hand_l" }
	local PALM = Vector3.new(-0.006, -0.186, -1.317) -- Marker_LeftPalm (KestrelArmsV3_report.txt)
	local LEFT_HAND = Vector3.new(-0.02, -0.24, -1.34) -- Kestrel Marker_LeftHand, the clips' palm origin

	local function vec(p)
		return Vector3.new(p[1], p[2], p[3])
	end

	-- Deterministic "importer" frames: every bone gets its own arbitrary local axes.
	local seed = 7
	local function random()
		seed = (seed * 1103515245 + 12345) % 2147483648
		return seed / 2147483648
	end
	local function importedFrames()
		local frames = {}
		for name in ArmRest do
			frames[name] = CFrame.Angles(random() * 6, random() * 6, random() * 6)
		end
		return frames
	end

	-- Palm position after posing the left arm; `transformOf(name)` is the bone's Transform and
	-- `frames[name]` its rest rotation (design axes), exactly how a skinned mesh deforms.
	local function palmAfter(frames, transformOf)
		local delta = CFrame.identity -- design-space turn of the parent
		local head = vec(ArmRest.upperarm_l.head)
		local previous = head
		for _, name in CHAIN do
			local rest = vec(ArmRest[name].head)
			head = head + delta * (rest - previous)
			previous = rest
			delta = delta * frames[name] * transformOf(name) * frames[name]:Inverse()
		end
		return head + delta * (PALM - previous)
	end

	local function authoredFrames()
		local frames = {}
		for name, rest in ArmRest do
			frames[name] = BoneFrames.quat(rest.rot)
		end
		return frames
	end

	t.test("rest data covers the arm chain and every hand pose bone", function()
		for _, name in CHAIN do
			t.ok(ArmRest[name] ~= nil, name)
		end
		t.eq(ArmRest.hand_l.parent, "lowerarm_l")
		t.eq(ArmRest.lowerarm_l.parent, "upperarm_l")
		for poseName, pose in HandPoses.Poses do
			for bone in pose.bones do
				t.ok(ArmRest[bone] ~= nil, poseName .. " " .. bone)
			end
		end
	end)

	t.test("equal frames leave a rotation untouched", function()
		local frame = CFrame.Angles(0.3, -1.1, 0.6)
		local q = CFrame.Angles(0.2, 0.4, -0.5)
		local out = BoneFrames.remap(BoneFrames.conj(frame, frame), q)
		t.near((out.LookVector - q.LookVector).Magnitude + (out.UpVector - q.UpVector).Magnitude, 0, 1e-5)
		t.ok(BoneFrames.remap(nil, q) == q, "no frame data: rotation used as it is")
	end)

	for _, clipName in { "Equip", "Reload", "ReloadEmpty", "Inspect" } do
		t.test(
			clipName .. " clip: the support palm follows its authored path on any imported axes",
			function()
				local clip = Clips.forWeapon("Kestrel")[clipName]
				local authored = authoredFrames()
				local imported = importedFrames()
				local worstRemap, worstRaw, onPath, samples = 0, 0, 0, 0
				for step = 0, 40 do
					local time = clip.length * step / 40
					local function clipRotation(name)
						local track = clip.tracks[name]
						if not track then
							return CFrame.identity
						end
						local x, y, z, w = ClipPlayer.rotation(track, time)
						return CFrame.new(0, 0, 0, x, y, z, w)
					end
					local expected = palmAfter(authored, clipRotation)
					local remapped = palmAfter(imported, function(name)
						local conj = BoneFrames.conj(imported[name], authored[name])
						return BoneFrames.remap(conj, clipRotation(name))
					end)
					local raw = palmAfter(imported, clipRotation)
					worstRemap = math.max(worstRemap, (remapped - expected).Magnitude)
					worstRaw = math.max(worstRaw, (raw - expected).Magnitude)
					-- The clip's own record of where the palm should be (LeftHand track).
					local track = clip.tracks.LeftHand
					if track then
						local target = LEFT_HAND + ClipPlayer.cframe(track, time).Position
						samples += 1
						if (expected - target).Magnitude < 0.03 then
							onPath += 1
						end
					end
				end
				t.near(worstRemap, 0, 1e-3, "remapped rotations reproduce the authored palm path")
				if clipName ~= "Equip" then
					t.ok(worstRaw > 0.3, "the same rotations written raw throw the hand off (was the bug)")
				end
				if samples > 0 then
					t.ok(onPath >= samples * 0.9, `palm on the LeftHand track in {onPath}/{samples} samples`)
				end
			end
		)
	end
end
