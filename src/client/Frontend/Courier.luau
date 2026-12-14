-- Kestrel's local showcase model. Seven rigid surfaces share one lazy template.
local Courier = {}
local order = { "Root", "Waist", "Head", "RightShoulder", "LeftShoulder", "RightElbow", "LeftElbow" }
local waiting, template, failed = nil, nil, false

function Courier.compose(mesh, data, pause)
	local low, high = Vector3.one * 100, -Vector3.one * 100
	for _, v in data.v do
		local p = Vector3.new(v[1], v[2], v[3])
		low, high = low:Min(p), high:Max(p)
	end
	local center = (low + high) * 0.5
	local vertices, palette = {}, {}
	for i, v in data.v do
		vertices[i] = mesh:AddVertex(Vector3.new(v[1], v[2], v[3]) - center)
		if i % 2500 == 0 then
			pause()
		end
	end
	local f = data.f
	for i = 1, #f, 3 do
		local a, b, c = f[i], f[i + 1], f[i + 2]
		local face = mesh:AddTriangle(vertices[a], vertices[b], vertices[c])
		local key = data.c[a]
		local tint = palette[key] or mesh:AddColor(Color3.fromHex(key), 1)
		palette[key] = tint
		mesh:SetFaceColors(face, { tint, tint, tint })
		if i % 5400 == 1 then
			pause()
		end
	end
	return center
end

local function build(result)
	local assets = game:GetService("AssetService")
	local encoding = game:GetService("EncodingService")
	local raw = encoding:Base64Decode(buffer.fromstring(require(script.Parent.CourierData)))
	local groups = game:GetService("HttpService"):JSONDecode(
		buffer.tostring(encoding:DecompressBuffer(raw, Enum.CompressionAlgorithm.Zstd))
	)
	for _, key in order do
		local mesh = assert(assets:CreateEditableMesh(), "courier mesh budget")
		local entry = { mesh = mesh }
		result[key] = entry
		entry.center = Courier.compose(mesh, groups[key], task.wait)
		local part = assets:CreateMeshPartAsync(
			Content.fromObject(mesh),
			{ CollisionFidelity = Enum.CollisionFidelity.Box }
		)
		entry.part = part
		part.Name = key
		part.Anchored = true
		part.CanCollide = false
		part.CanTouch = false
		part.CanQuery = false
		part.Massless = true
		part.Color = Color3.new(1, 1, 1)
		part.Material = Enum.Material.SmoothPlastic
	end
end

function Courier.request(callback)
	if failed then
		return
	end
	if template then
		callback(template)
		return
	end
	if waiting then
		table.insert(waiting, callback)
		return
	end
	waiting = { callback }
	task.defer(function()
		local result = {}
		local ok, err = pcall(build, result)
		local listeners = waiting
		waiting = nil
		if not ok then
			for _, entry in result do
				if entry.part then
					entry.part:Destroy()
				end
				entry.mesh:Destroy()
			end
			failed = true
			warn("Kestrel lobby model unavailable, keeping the imported rig. " .. tostring(err))
			return
		end
		template = result
		for _, listener in listeners do
			task.defer(listener, result)
		end
	end)
end

local function joint(parent, x, y, z, angles)
	local p = CFrame.new(x, y, z)
	return parent
		* p
		* CFrame.Angles(math.rad(-angles.X), math.rad(angles.Y), math.rad(-angles.Z))
		* p:Inverse()
end

function Courier.frames(feet, pose, base)
	local function delta(key)
		return (pose[key] or Vector3.zero) - (base[key] or Vector3.zero)
	end
	local root = feet * CFrame.Angles(0, math.rad(-11 + delta("Root").Y), 0)
	local waist = joint(root, 0, 3.05, 0, delta("Waist") + Vector3.new(0, 5, delta("Root").Z - 2))
	local head = joint(waist, 0, 4.57, 0, delta("Neck") + Vector3.new(0, 8, 4))
	local right = joint(waist, -0.577, 4.099, 0, delta("RightShoulder"))
	local left = joint(waist, 0.577, 4.099, 0, delta("LeftShoulder"))
	return {
		Root = root,
		Waist = waist,
		Head = head,
		RightShoulder = right,
		LeftShoulder = left,
		RightElbow = joint(right, -0.746, 3.49, -0.01, delta("RightElbow")),
		LeftElbow = joint(left, 0.914, 3.49, -0.082, delta("LeftElbow")),
	}
end

function Courier.pose(rig, feet, pose, base)
	local frames = Courier.frames(feet, pose, base)
	for _, key in order do
		rig[key].CFrame = frames[key] * CFrame.new(template[key].center)
	end
end

function Courier.clone(entries)
	local rig = Instance.new("Model")
	rig.Name = "KestrelCourier"
	for _, key in order do
		entries[key].part:Clone().Parent = rig
	end
	local anchor = Instance.new("Attachment")
	anchor.Position = Vector3.new(-1, 0.65, 2.1)
	anchor.Parent = rig.Head
	local light = Instance.new("PointLight")
	light.Color = Color3.fromRGB(255, 224, 190)
	light.Range = 6
	light.Brightness = 1.65
	light.Parent = anchor
	return rig
end

return Courier
