local r = require("@lune/roblox")
local serde = require("@lune/serde")
return function(t, place)
	local path = "StarterPlayer.StarterPlayerScripts.Client.Gunplay."
	local module = place.require(place.find(path .. "GloveMotion"))
	local art = place.find(path .. "YardArt")
	for _, side in { "Left", "Right" } do
		local chunks = {}
		for i = 1, 8 do
			local chunk = art:FindFirstChild(side .. i)
			if not chunk then
				break
			end
			chunks[i] = place.require(chunk)
		end
		local data = serde.decode("json", table.concat(chunks))
		local function sample()
			return {
				inspect = nil,
				gesture = 2,
				reach = 0,
				draw = 1,
				pull = 0,
				pose = "Handguard",
				weight = 0,
			}
		end
		t.test(side .. " glove vertex weights are bounded and all joints have geometry", function()
			local used = {}
			for _, v in data.v do
				local sum = 0
				for i = 5, #v, 2 do
					t.ok(data.b[v[i]] ~= nil and v[i + 1] >= 0)
					sum += v[i + 1]
					used[v[i]] = true
				end
				t.ok(sum <= 1.00001)
			end
			t.eq(#data.b, 15)
			for i = 1, 15 do
				t.ok(used[i])
			end
		end)
		t.test(
			side .. " glove bends all five digits without separating links and sleeps after cancellation",
			function()
				local model = module.new(data, side == "Left")
				local info = sample()
				local function sink() end
				info.inspect = if side == "Left" then 0.72 else 0.45
				t.ok(module.step(model, 1 / 60, info, sink) > 0)
				for i, b in model.bones do
					local parent = if (i - 1) % 3 == 0 then r.CFrame.identity else model.bones[i - 1].skin
					t.near((parent * b.bind.Position - b.skin * b.bind.Position).Magnitude, 0, 0.00001)
					if (i - 1) % 3 == 0 then
						t.ok(
							(b.pose.UpVector - r.CFrame.identity.UpVector).Magnitude
									+ (b.pose.LookVector - r.CFrame.identity.LookVector).Magnitude
								> 0.00001
						)
					end
				end
				info.inspect = nil
				for _ = 1, 36 do
					module.step(model, 1 / 60, info, sink)
				end
				t.eq(module.step(model, 1 / 60, info, sink), 0)
				for _, b in model.bones do
					t.near((b.skin.LookVector - r.CFrame.identity.LookVector).Magnitude, 0, 0.001)
				end
			end
		)
	end
end
