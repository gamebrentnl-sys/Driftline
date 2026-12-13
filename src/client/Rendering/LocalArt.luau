-- Local renderer for unuploaded art. Never creates server geometry or changes hit tests.
local Assets = game:GetService("AssetService")
local Http = game:GetService("HttpService")

return function(Data: Instance)
	local function decode(name: string)
		local Encoding = game:GetService("EncodingService")
		local encoded = require(assert(Data:WaitForChild(name, 10), name) :: ModuleScript)
		local compressed = Encoding:Base64Decode(buffer.fromstring(encoded))
		return Encoding:DecompressBuffer(compressed, Enum.CompressionAlgorithm.Zstd)
	end
	local function material()
		local content = {}
		for _, key in { "Color", "Metalness", "Roughness", "Normal" } do
			local size = Vector2.new(1024, 1024)
			local img = assert(Assets:CreateEditableImage({ Size = size }), "image allocation")
			img:WritePixelsBuffer(Vector2.zero, size, decode(key))
			content[key .. "Map"] = Content.fromObject(img)
		end
		return Assets:CreateSurfaceAppearanceAsync(content)
	end
	local function template(name: string)
		local meshName = name
		local mesh = assert(Assets:CreateEditableMesh(), "mesh allocation " .. name)
		local texcoords = {}
		local normals = {}
		local function append(source, cf)
			local data = Http:JSONDecode(buffer.tostring(decode(source)))
			local verts = {}
			for i, v in data[1] do
				verts[i] = mesh:AddVertex(cf * Vector3.new(v[1], v[2], v[3]))
			end
			local tris, uv = data[2], data[3]
			local cursor = 1
			for i = 1, #tris, 4 do
				local face =
					mesh:AddTriangle(verts[tris[i] + 1], verts[tris[i + 1] + 1], verts[tris[i + 2] + 1])
				local corners = {}
				for j = 1, 3 do
					local p = uv[cursor]
					local key = Vector3.new(p[1], p[2], 0)
					texcoords[key] = texcoords[key] or mesh:AddUV(Vector2.new(p[1], p[2]))
					corners[j] = texcoords[key]
					cursor += 1
				end
				mesh:SetFaceUVs(face, corners)
				local a, b, c =
					mesh:GetPosition(verts[tris[i] + 1]),
					mesh:GetPosition(verts[tris[i + 1] + 1]),
					mesh:GetPosition(verts[tris[i + 2] + 1])
				local n = (b - a):Cross(c - a)
				if n.Magnitude == 0 then
					continue
				end
				n = n.Unit
				normals[n] = normals[n] or mesh:AddNormal(n)
				local normal = normals[n]
				mesh:SetFaceNormals(face, { normal, normal, normal })
			end
		end
		append(meshName, CFrame.identity)
		if name == "Lock01" then
			append("Pier", CFrame.new(8, 0, 8) * CFrame.Angles(0, -math.pi / 2, 0))
		elseif name == "ReturnAir" then
			for _, x in { -6, 6 } do
				append("Desk", CFrame.new(x, 0, 1.9))
			end
		end
		local part = Assets:CreateMeshPartAsync(
			Content.fromObject(mesh),
			{ CollisionFidelity = Enum.CollisionFidelity.Box }
		)
		part.Name = name
		part.Material = Enum.Material.SmoothPlastic
		part.Color = Color3.new(1, 1, 1)
		part.Anchored = true
		part.CanCollide = false
		part.CanTouch = false
		part.CanQuery = false
		return part
	end
	return { material = material, template = template }
end
