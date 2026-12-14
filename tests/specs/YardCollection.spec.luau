local r = require("@lune/roblox")
return function(t, place)
	local client = "StarterPlayer.StarterPlayerScripts.Client.Gunplay."
	local collection = place.require(place.find(client .. "YardCollection"))
	local folder = place.find(client .. "FinishData")
	local index = place.require(folder.Index)
	t.test("yard geometry and all four maps are present in the Rojo place", function()
		for _, key in { "Kestrel", "Wisp", "Breaker", "Color", "Metalness", "Roughness", "Normal" } do
			t.ok(index[key] > 0)
			for i = 1, index[key] do
				local encoded = place.require(folder:FindFirstChild(key .. "_" .. i))
				t.ok(#encoded > 0 and #encoded <= 160000 and #encoded % 4 == 0)
			end
			t.ok(not folder:FindFirstChild(key .. "_" .. (index[key] + 1)))
		end
	end)
	t.test("yard shading preserves corner order and shares repeated colors", function()
		local batch = {
			v = { { 0, 0, 0 }, { 1, 0, 0 }, { 0, 1, 0 } },
			f = { 1, 2, 3 },
			u = { 1, 1, 2, 1, 1, 2 },
			n = { 0, 0, 1, 0, 0, 1, 0, 0, 1 },
			ao = { 17, 31, 17 },
		}
		local function stub()
			return 1
		end
		local mesh = {
			AddVertex = stub,
			AddTriangle = stub,
			AddUV = stub,
			AddNormal = stub,
			SetFaceUVs = stub,
			SetFaceNormals = stub,
		}
		local palette, result = {}, {}
		function mesh:AddColor(color, alpha)
			t.eq(alpha, 1)
			table.insert(palette, math.round(color.R * 31))
			return #palette
		end
		function mesh:SetFaceColors(_, ids)
			result = table.clone(ids)
		end
		collection.compose(batch, mesh, stub)
		t.eq(#palette, 2)
		for k, level in batch.ao do
			t.eq(palette[result[k]], level)
		end
	end)
	local function fixture()
		local b = {
			pendingFinish = "Wisp",
			model = r.Instance.new("Model"),
			groups = {},
			looks = {},
			parts = {},
			offsets = {},
		}
		for i, look in { "Body", "Glass", "Screen", "Glow", "YardArt", "Glove" } do
			local p = r.Instance.new("Part")
			p.Transparency = 0
			p.CollisionGroup = "Default"
			p.Parent = b.model
			if i == 6 then
				p:SetAttribute("HeroArm", true)
			end
			b.parts[i] = p
			b.groups[i] = if i == 6 then "Pump" else "Gun"
			b.looks[i] = look
			b.offsets[i] = r.CFrame.identity
		end
		return b
	end
	t.test("yard allocation failure leaves all imported art intact", function()
		local b = fixture()
		t.ok(not collection.install(b, {}))
		t.eq(b.pendingFinish, "Wisp")
		t.ok(not collection.install(b, { Wisp = "failed" }))
		t.eq(b.pendingFinish, nil)
		t.eq(#b.parts, 6)
		for _, part in b.parts do
			t.eq(part.Transparency, 0)
		end
	end)
	t.test("yard material switch preserves glass, counter, light and glove", function()
		local b = fixture()
		local item = { group = "Gun", part = r.Instance.new("MeshPart"), center = r.Vector3.new(0, 0.2, 0) }
		t.ok(collection.install(b, { Wisp = { item } }))
		t.eq(b.parts[1].Transparency, 1)
		for i = 2, 6 do
			t.eq(b.parts[i].Transparency, 0)
		end
		t.eq(b.offsets[7].Position, item.center)
		t.eq(b.looks[7], "Finish")
		t.eq(#b.parts, #b.offsets)
	end)
end
