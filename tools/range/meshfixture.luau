-- In-memory geometry sink for Lune. It exercises data, topology and skinning,
-- not the Roblox renderer, permissions or EditableMesh allocation.
local serde = require("@lune/serde")
local r = require("@lune/roblox")
return function(place, meshes)
	local library = {}
	local art = place.find("StarterPlayer.StarterPlayerScripts.Client.Gunplay.YardArt")
	for _, name in { "Left", "Right", "SleeveLeft", "SleeveRight", "Kestrel", "Wisp", "Breaker" } do
		local chunks = {}
		for i = 1, 8 do
			local chunk = art:FindFirstChild(name .. tostring(i))
			if not chunk then
				break
			end
			chunks[i] = place.require(chunk)
		end
		local data = serde.decode("json", table.concat(chunks))
		local mesh = { rest = {}, posed = {}, writes = 0, peak = 0, faces = 0, colors = 0 }
		local uv, corners = {}, 0
		function mesh:AddUV(coord)
			table.insert(uv, math.round(coord.X * 4095) * 4096 + math.round(coord.Y * 4095))
			return #uv
		end
		function mesh:SetFaceUVs(_, values)
			for _, id in values do
				corners += 1
				assert(uv[id] == data.uv[corners], "wrong corner UV")
			end
		end
		function mesh:AddVertex(p)
			table.insert(self.rest, p)
			return #self.rest
		end
		function mesh:AddNormal()
			return #self.rest
		end
		function mesh:AddTriangle(a, b, c)
			assert(
				self.rest[a] and self.rest[b] and self.rest[c] and a ~= b and b ~= c and a ~= c,
				"bad triangle"
			)
			self.faces += 1
			return self.faces
		end
		function mesh:AddColor()
			self.colors += 1
			return self.colors
		end
		function mesh:SetFaceColors(_, values)
			assert(values[1] and values[2] and values[3], "missing palette entry")
		end
		mesh.SetFaceNormals = mesh.SetFaceColors
		function mesh:SetPosition(i, p)
			self.posed[i] = p
			local d = (p - self.rest[i]).Magnitude
			assert(d < 0.7, "out of range deformation")
			self.peak = math.max(self.peak, d)
			self.writes += 1
		end
		local function part()
			local p = r.Instance.new("MeshPart")
			p.Size = r.Vector3.one
			return p
		end
		library[name] = meshes.compose(name, data, mesh, part, function() end, data.uv ~= nil)
		assert(not data.uv or corners == #data.f, "missing corners")
		assert(mesh.faces == #data.f / 3 and mesh.faces > 1000, "missing faces")
		print(name, #data.v, mesh.faces)
	end
	return library
end
