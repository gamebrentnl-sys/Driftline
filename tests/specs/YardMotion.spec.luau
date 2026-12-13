local roblox = require("@lune/roblox")
local Vector3, CFrame = roblox.Vector3, roblox.CFrame

return function(t, place)
	local motion = place.require(place.find("ReplicatedStorage.Shared.Range.YardMotion"))
	local fov = place.require(place.find("ReplicatedStorage.Shared.Gunplay.ViewmodelFov"))
	local function close(a, b)
		t.near((a - b).Magnitude, 0, 0.00002)
	end
	t.test("yard inspection cancellation blends from visible pose and settles at every frame rate", function()
		for _, fps in { 30, 60, 120, 144 } do
			local state = {}
			local held = motion.inspect("Wisp", 0.3)
			local neutral = CFrame.identity
			motion.transition(state, true, 1 / fps, held, held, held)
			local previous = held.Position.Magnitude
			for _ = 1, math.ceil(fps * 0.15) do
				local body, palm, prop = motion.transition(state, false, 1 / fps, neutral, neutral, neutral)
				t.ok(body.Position.Magnitude <= previous + 0.00001)
				close(body.Position, palm.Position)
				close(body.Position, prop.Position)
				previous = body.Position.Magnitude
			end
			close(state.body.Position, Vector3.zero)
		end
	end)
	t.test("yard authored arcs have neutral endpoints and bounded per-frame rotations", function()
		for _, id in { "Wisp", "Breaker" } do
			local last = motion.inspect(id, 0)
			close(last.Position, Vector3.zero)
			for i = 1, 120 do
				local current = motion.inspect(id, i / 120)
				local _, angle = last:ToObjectSpace(current):ToAxisAngle()
				t.ok(math.abs(angle) < math.rad(5))
				last = current
			end
			close(last.Position, Vector3.zero)
			close(last.LookVector, CFrame.identity.LookVector)
		end
	end)
	local wrist = Vector3.new(-0.16, -0.3, -1.2)
	local elbow = Vector3.new(-0.55, -0.95, -0.4)
	local pivot = Vector3.new(0, -0.25, -0.9)
	t.test("yard sleeve keeps wrist contact and limb length through rotation", function()
		for i = 0, 120 do
			local angle = i * 0.05
			local hand = CFrame.new(0, math.sin(angle), 0.2) * CFrame.Angles(angle, 0.2, 0.1)
			local sleeve = motion.sleeve(hand, wrist, elbow, elbow)
			close(hand * wrist, sleeve * wrist)
			t.near((sleeve * elbow - hand * wrist).Magnitude, (elbow - wrist).Magnitude, 0.00002)
			t.ok((sleeve * elbow - elbow).Magnitude <= (hand * elbow - elbow).Magnitude + 0.00002)
		end
	end)
	t.test("yard elbow solver remains finite at zero reach", function()
		close(motion.sleeve(CFrame.identity, wrist, elbow, wrist) * elbow, elbow)
		close(motion.sleeve(CFrame.identity, wrist, wrist, elbow) * wrist, wrist)
	end)
	t.test("yard rotation and translation preserve palm contact as FOV changes", function()
		local hand = CFrame.new(0.1, 0.2, -0.1) * CFrame.Angles(0.8, 0.35, -0.5)
		for _, scale in { 0.45, 0.87, 1, 1.3, 1.7 } do
			local pose = motion.mapTransform(hand, scale, pivot)
			close(pose * fov.map(wrist, scale, pivot), fov.map(hand * wrist, scale, pivot))
		end
	end)
	t.test("yard inspection and equip start and end at neutral and fade fully", function()
		for _, time in { 0, 1 } do
			close(motion.performance(time, time, 0, 0, 1) * wrist, wrist)
		end
		close(motion.performance(0.6, 0.44, 1, 0.4, 0) * elbow, elbow)
		t.ok(motion.performance(1, 0.29, 0, 0, 1).Position.Magnitude > 0.05)
	end)
end
