-- Pass the exact exported triangles through the client batch builder in Lune.
-- A geometry sink checks indices, attributes and anchors without a renderer.
local fs = require("@lune/fs")
local serde = require("@lune/serde")
local r = require("@lune/roblox")
return function(collection)
	local results = {}
	for _, name in { "Kestrel", "Wisp", "Breaker" } do
		local data = serde.decode("json", fs.readFile("assets/models/finish/" .. name .. ".json"))
		local list = {}
		local total = 0
		for i, batch in data do
			local mesh = { p = {}, uv = 0, n = 0, faces = 0 }
			function mesh:AddVertex(p)
				table.insert(self.p, p)
				return #self.p
			end
			function mesh:AddNormal(n)
				assert(math.abs(n.Magnitude - 1) < 0.0001, "non-unit normal")
				self.n += 1
				return self.n
			end
			local palette = {}
			local shaded = 0
			function mesh:AddColor(color, alpha)
				local level = math.round(color.R * 31)
				assert(
					level >= 17 and level <= 31 and alpha == 1 and color.R == color.G and color.G == color.B,
					"invalid contact tint"
				)
				assert(not table.find(palette, level), "duplicate contact tint")
				table.insert(palette, level)
				return #palette
			end
			function mesh:SetFaceColors(face, ids)
				assert(face == self.faces and #ids == 3, "invalid face colors")
				for k, id in ids do
					assert(palette[id] == batch.ao[(face - 1) * 3 + k], "incorrect corner tint")
				end
				shaded += 1
			end
			function mesh:AddUV(uv)
				assert(uv.X > 0 and uv.X < 1 and uv.Y > 0 and uv.Y < 1, "invalid texture coordinate")
				self.uv += 1
				return self.uv
			end
			function mesh:AddTriangle(a, b, c)
				assert(a and b and c and a ~= b and b ~= c and a ~= c, "bad vertex reference")
				self.faces += 1
				return self.faces
			end
			function mesh:SetFaceUVs(face, ids)
				assert(
					self.faces == face and #ids == 3 and math.max(table.unpack(ids)) <= self.uv,
					"UV mismatch"
				)
			end
			function mesh:SetFaceNormals(face, ids)
				assert(
					self.faces == face and #ids == 3 and math.max(table.unpack(ids)) <= self.n,
					"normal mismatch"
				)
			end
			local center = collection.compose(batch, mesh, function() end)
			for j, p in mesh.p do
				local q = batch.v[j]
				assert((center + p - r.Vector3.new(q[1], q[2], q[3])).Magnitude < 0.00001, "offset drift")
			end
			assert(shaded == mesh.faces, "missing face colors")
			assert(mesh.faces == #batch.f / 3 and mesh.faces < 20000, "batch limit")
			total += mesh.faces
			local part = r.Instance.new("MeshPart")
			part.Size = r.Vector3.one
			part.Anchored = true
			part.CanCollide = false
			part.CanTouch = false
			part.CanQuery = false
			part.Name = "Finish_" .. name .. "_" .. i
			list[i] = { part = part, center = center, group = batch.group }
		end
		results[name] = list
		print(name, #list, "batches", total, "triangles")
	end
	return results
end
