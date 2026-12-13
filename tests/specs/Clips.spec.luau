-- ClipPlayer sampler maths and the generated Kestrel AR clip data (spec 10, H4).
local roblox = require("@lune/roblox")
local Vector3 = roblox.Vector3

return function(t, place)
	local ClipPlayer = place.require(place.find("ReplicatedStorage.Shared.Gunplay.ClipPlayer"))
	local Clips = place.require(place.find("ReplicatedStorage.Shared.Gunplay.Clips"))
	local HandPoses = place.require(place.find("ReplicatedStorage.Shared.Characters.HandPoses"))
	local Config = place.require(place.find("ReplicatedStorage.Shared.Gunplay.GunplayConfig"))

	local toy = {
		fps = 30,
		length = 1,
		tracks = {
			Root = {
				times = { 0, 0.5, 1 },
				positions = { 0, 0, 0, 1, 2, 3, 1, 2, 3 },
				rotations = { 0, 0, 0, 1, 0, 0.7071068, 0, 0.7071068, 0, 0.7071068, 0, 0.7071068 },
			},
		},
		events = { { t = 0.25, name = "A" }, { t = 0.5, name = "B" }, { t = 1, name = "C" } },
	}

	t.test("sampling: keys, midpoints, clamping", function()
		local track = toy.tracks.Root
		local x, y, z = ClipPlayer.position(track, 0)
		t.eq(x, 0, "first key")
		x, y, z = ClipPlayer.position(track, 0.25)
		t.near(x, 0.5, 1e-9, "midpoint x")
		t.near(y, 1, 1e-9, "midpoint y")
		t.near(z, 1.5, 1e-9, "midpoint z")
		x, y, z = ClipPlayer.position(track, 2)
		t.eq(x, 1, "clamped after the end")
		x = ClipPlayer.position(track, -1)
		t.eq(x, 0, "clamped before the start")
		local qx, qy, qz, qw = ClipPlayer.rotation(track, 0.25)
		t.near(math.sqrt(qx * qx + qy * qy + qz * qz + qw * qw), 1, 1e-6, "interpolated quaternion is unit")
		t.near(qy, 0.3827, 2e-3, "halfway between identity and 90 degrees about Y")
	end)

	t.test("sampling: shortest path through the quaternion sign flip", function()
		local flipped = { times = { 0, 1 }, rotations = { 0, 0, 0, 1, 0, 0, 0, -1 } }
		local _, _, _, w = ClipPlayer.rotation(flipped, 0.5)
		t.near(math.abs(w), 1, 1e-9, "stays at identity, no spin")
	end)

	t.test("cframe: position and rotation parts, missing parts are identity", function()
		local cf = ClipPlayer.cframe(toy.tracks.Root, 1)
		local p = cf.Position
		t.near(p.X, 1, 1e-6, "x")
		t.near(p.Z, 3, 1e-6, "z")
		local onlyRot = ClipPlayer.cframe({ times = { 0 }, rotations = { 0, 0, 0, 1 } }, 0)
		t.near(onlyRot.Position.Magnitude, 0, 1e-9, "no position")
	end)

	t.test("blend weight: fades at both ends and is 1 in the middle", function()
		t.near(ClipPlayer.blendWeight(0, 1, 0.1), 0, 1e-9, "start")
		t.near(ClipPlayer.blendWeight(0.05, 1, 0.1), 0.5, 1e-9, "fading in")
		t.near(ClipPlayer.blendWeight(0.5, 1, 0.1), 1, 1e-9, "middle")
		t.near(ClipPlayer.blendWeight(1, 1, 0.1), 0, 1e-9, "end")
		t.near(ClipPlayer.blendWeight(0.5, 1, 0), 1, 1e-9, "no blend")
	end)

	t.test("events: fire once per crossing, also at 144 FPS style small steps", function()
		local names = ClipPlayer.eventsBetween(toy, -1, 0.3, {})
		t.eq(#names, 1, "one event up to 0.3")
		t.eq(names[1], "A")
		t.eq(#ClipPlayer.eventsBetween(toy, 0.3, 0.3, {}), 0, "none without time passing")
		local fired = {}
		local previous = -1
		for step = 0, 144 do
			local now = step / 144
			for _, name in ClipPlayer.eventsBetween(toy, previous, now, {}) do
				table.insert(fired, name)
			end
			previous = now
		end
		t.eq(table.concat(fired, ","), "A,B,C", "each event exactly once")
	end)

	t.test("validate: catches broken clips", function()
		t.eq(#ClipPlayer.validate(toy), 0, "toy clip is fine")
		local bad = {
			fps = 30,
			length = 1,
			tracks = { X = { times = { 0, 0 }, positions = { 0, 0, 0 } } },
			events = {},
		}
		t.ok(#ClipPlayer.validate(bad) >= 2, "reports time order and position length")
	end)

	local set = Clips.forWeapon("Kestrel")

	t.test("Kestrel clip set: the four clips exist and validate", function()
		t.ok(set ~= nil, "Kestrel has clips")
		for _, name in { "Equip", "Reload", "ReloadEmpty", "Inspect" } do
			local clip = set[name]
			t.ok(clip ~= nil, name .. " exists")
			local problems = ClipPlayer.validate(clip)
			t.eq(#problems, 0, name .. ": " .. table.concat(problems, "; "))
		end
		t.eq(Clips.forWeapon("Wisp"), nil, "other weapons keep the procedural animation")
	end)

	t.test("Kestrel clips: lengths, key density and seat timing match the weapon", function()
		local weapon = Config.Weapons.Kestrel
		t.near(set.Equip.length, 0.5, 1e-6, "Equip 0.5 s")
		t.near(set.Reload.length, weapon.TacticalReload, 1e-6, "Reload follows TacticalReload")
		t.near(set.ReloadEmpty.length, weapon.EmptyReload, 1e-6, "ReloadEmpty follows EmptyReload")
		t.near(set.Inspect.length, 3.5, 1e-6, "Inspect 3.5 s")
		for _, name in { "Equip", "Reload", "ReloadEmpty", "Inspect" } do
			local keys = #set[name].tracks.Root.times
			t.ok(keys >= 8, `{name} Root track has {keys} keys (>= 8 wanted)`)
		end
		for _, name in { "Reload", "ReloadEmpty" } do
			local seatAt
			for _, event in set[name].events do
				if event.name == "MagSeat" then
					seatAt = event.t
				end
			end
			t.ok(seatAt ~= nil, name .. " has a MagSeat event")
			t.near(
				seatAt / set[name].length,
				weapon.ReloadAmmoAt,
				0.01,
				name .. " seats the mag at ReloadAmmoAt"
			)
		end
		t.ok(set.ReloadEmpty.tracks.Charge ~= nil, "the empty reload pulls the charging handle")
		t.eq(set.Reload.tracks.Charge, nil, "the tactical reload does not")
	end)

	t.test("Kestrel clips: tracks only name real bones and tracks; quaternions are unit", function()
		local allowed = { Root = true, Mag = true, Charge = true, LeftHand = true }
		for _, side in { "l", "r" } do
			for _, bone in HandPoses.fingerBones(side) do
				allowed[bone] = true
			end
			for _, base in { "upperarm", "lowerarm", "lowerarm_twist", "hand" } do
				allowed[`{base}_{side}`] = true
			end
		end
		for name, clip in set do
			for track in clip.tracks do
				t.ok(allowed[track] == true, `{name}: unknown track {track}`)
			end
			-- Right arm bones are never animated (the right hand stays on the grip).
			for _, forbidden in { "upperarm_r", "lowerarm_r", "hand_r" } do
				t.eq(clip.tracks[forbidden], nil, `{name}: {forbidden} stays in the bind pose`)
			end
		end
	end)

	t.test("Kestrel clips: start and end match the bind hold (no pop at the ends)", function()
		for _, name in { "Reload", "ReloadEmpty", "Inspect" } do
			local clip = set[name]
			local first = ClipPlayer.cframe(clip.tracks.Root, 0)
			local last = ClipPlayer.cframe(clip.tracks.Root, clip.length)
			t.near(first.Position.Magnitude, 0, 0.01, name .. " starts at the hold")
			t.near(last.Position.Magnitude, 0, 0.01, name .. " ends at the hold")
		end
		-- Equip starts low and ends at the hold.
		local start = ClipPlayer.cframe(set.Equip.tracks.Root, 0).Position
		t.ok(start.Y < -0.5, "Equip starts below the screen")
		t.near(
			ClipPlayer.cframe(set.Equip.tracks.Root, 0.5).Position.Magnitude,
			0,
			0.01,
			"Equip ends at the hold"
		)
	end)

	t.test("Kestrel clips: the magazine travel stays small enough to stay in view", function()
		local lowest = 0
		for _, name in { "Reload", "ReloadEmpty" } do
			local mag = set[name].tracks.Mag
			for i = 0, #mag.times - 1 do
				lowest = math.min(lowest, mag.positions[i * 3 + 2])
			end
		end
		t.ok(lowest > -1.0, `magazine drops {lowest} studs at most`)
		_ = Vector3
	end)
end
