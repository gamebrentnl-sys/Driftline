local r = require("@lune/roblox")
return function(t, place)
	local prefix = "StarterPlayer.StarterPlayerScripts.Client.Frontend."
	local courier = place.require(place.find(prefix .. "Courier"))
	local poses = place.require(place.find(prefix .. "HeroPoses"))
	local base = poses.Poses.Poised
	t.test("Kestrel lobby mesh payload is present", function()
		local encoded = place.require(place.find(prefix .. "CourierData"))
		t.ok(#encoded > 100000 and #encoded < 200000 and #encoded % 4 == 0)
	end)
	t.test("Kestrel holds her footing and each joint through the ready gesture", function()
		local feet = r.CFrame.new(12, 1, 7) * r.CFrame.Angles(0, 0.37, 0)
		local neutral = courier.frames(feet, base, base)
		local function same(a, b, p)
			t.ok((a * p - b * p).Magnitude < 0.00001)
		end
		for i = 0, 60 do
			local sample = poses.sample(poses.Gestures.ReadyOn, i / 60)
			local f = courier.frames(feet, poses.add(base, sample, 1), base)
			same(f.Root, neutral.Root, r.Vector3.zero)
			same(f.Head, f.Waist, r.Vector3.new(0, 4.57, 0))
			same(f.Waist, f.RightShoulder, r.Vector3.new(-0.577, 4.099, 0))
			same(f.RightShoulder, f.RightElbow, r.Vector3.new(-0.746, 3.49, -0.01))
			same(f.LeftShoulder, f.LeftElbow, r.Vector3.new(0.914, 3.49, -0.082))
		end
	end)
end
