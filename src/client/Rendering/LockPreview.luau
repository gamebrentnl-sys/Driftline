-- Local renderer for unuploaded art. Never creates server geometry or changes hit tests.
local Assets = game:GetService("AssetService")
local Http = game:GetService("HttpService")
local Studio = game:GetService("RunService")
local Data: Instance
local Lock = {}
local function decode(name: string)
	local Encoding = game:GetService("EncodingService")
	local encoded = require(Data:WaitForChild(name) :: ModuleScript)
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
			local face = mesh:AddTriangle(verts[tris[i] + 1], verts[tris[i + 1] + 1], verts[tris[i + 2] + 1])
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
function Lock.install(model: Model)
	assert(Studio:IsStudio() and Studio:IsClient(), "Lock preview requires a Studio client")
	local origin = model:GetAttribute("BenchmarkOrigin")
	local collision = model:WaitForChild("Collision")
	local visual = model:WaitForChild("Visual")
	if #visual:GetChildren() > 0 then
		return nil, "Studio kit already present"
	end
	if model:FindFirstChild("LockReview") then
		return nil, "Already built"
	end
	Data = assert(model:WaitForChild("LockData", 10), "LockData unavailable")
	local appearance = material()
	local folder = Instance.new("Folder")
	folder.Name = "LockReview"
	local function add(p: MeshPart, cf: CFrame)
		local copy = p:Clone()
		copy.CFrame = origin * cf
		appearance:Clone().Parent = copy
		copy.Parent = folder
	end
	local portal = template("Lock01")
	local wall = template("ServiceWall")
	local deck = template("DrainDeck")
	local air = template("ReturnAir")
	local hood = template("LightWell")
	-- The mesh origin is the Blender origin, independent of its bounding box.
	add(portal, CFrame.new(0, 0, -64))
	for _, z in { -52, -60 } do
		add(wall, CFrame.new(-7.94, 0, z) * CFrame.Angles(0, math.pi / 2, 0))
	end
	add(air, CFrame.new(0, 0, -87.9))
	for _, x in { -10.2, 10.2 } do
		add(wall, CFrame.new(x, 0, -87.9))
	end
	for _, x in { -4, 4 } do
		for _, z in { -52, -60, -68, -76, -84 } do
			add(hood, CFrame.new(x, 11.98, z))
		end
	end
	for _, x in { -4, 4 } do
		for _, z in { -52, -60, -68, -76, -84 } do
			add(deck, CFrame.new(x, 0.02, z))
		end
	end
	-- Bounce below the two near light wells and a warm pool at the air return.
	for _, spot in
		{
			{ -3, 9, -53, Color3.fromRGB(202, 225, 255), 2.3 },
			{ 4, 8, -59, Color3.fromRGB(255, 214, 164), 2.6 },
			{ -3, 9, -81, Color3.fromRGB(255, 199, 136), 3.2 },
		}
	do
		local anchor = Instance.new("Part")
		anchor.Name = "FixtureBounce"
		anchor.Size = Vector3.one * 0.1
		anchor.Anchored = true
		anchor.CanCollide = false
		anchor.CanTouch = false
		anchor.CanQuery = false
		anchor.Transparency = 1
		anchor.CFrame = origin * CFrame.new(spot[1], spot[2], spot[3])
		local lamp = Instance.new("PointLight")
		lamp.Color = spot[4]
		lamp.Brightness = spot[5] * 0.38
		lamp.Range = 15
		lamp.Shadows = true
		lamp.Parent = anchor
		anchor.Parent = folder
	end
	local hidden = {}
	local function backing(p, size, cf)
		local panel = p:Clone()
		panel.Size = size
		panel.CFrame = origin * cf
		panel.CanCollide = false
		panel.CanTouch = false
		panel.CanQuery = false
		panel.Color = Color3.fromRGB(73, 85, 91)
		panel.Material = Enum.Material.DiamondPlate
		panel.Parent = folder
	end
	for _, p in collision:GetChildren() do
		if not p:IsA("BasePart") then
			continue
		end
		local name = p.Name
		if name == "CorridorWallW" then
			backing(p, Vector3.new(2.4, 14, 56), CFrame.new(-7.8, 7, -20))
			backing(p, Vector3.new(0.45, 14, 16), CFrame.new(-8.77, 7, -56))
		elseif name == "BayWallBack" then
			backing(p, Vector3.new(32, 14, 1), CFrame.new(0, 7, -89.5))
		elseif name == "Railing" and origin:PointToObjectSpace(p.Position).Z < -48 then
			backing(p, p.Size, origin:ToObjectSpace(p.CFrame))
		elseif name == "Column" then
			if (origin:PointToObjectSpace(p.Position) - Vector3.new(8, 7, -56)).Magnitude > 0.1 then
				continue
			end
		elseif name ~= "ConsoleW" and name ~= "ConsoleE" and string.sub(name, 1, 4) ~= "Door" then
			continue
		end
		table.insert(hidden, p)
	end
	local function show(on: boolean)
		folder.Parent = if on then model else nil
		for _, p in hidden do
			p.LocalTransparencyModifier = if on then 1 else 0
		end
	end
	show(true)
	return show, "Lock 01 / E"
end
return Lock
