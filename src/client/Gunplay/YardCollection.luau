-- Shared PBR sheet and complete cosmetic batches for the local Studio yard.
-- Nothing is parented until all batches of a skin are ready.
local assets = game:GetService("AssetService")
local http = game:GetService("HttpService")
local run = game:GetService("RunService")
local data = script.Parent.FinishData
local index = require(data.Index)
local Collection = {}
local shared, active
local cache, queue, shelves = {}, {}, {}

local function decode(key)
	local encoding = game:GetService("EncodingService")
	local chunks = table.create(index[key])
	for i = 1, index[key] do
		chunks[i] = require(data:WaitForChild(key .. "_" .. i, 10))
	end
	local bytes = encoding:Base64Decode(buffer.fromstring(table.concat(chunks)))
	return encoding:DecompressBuffer(bytes, Enum.CompressionAlgorithm.Zstd)
end

local function material()
	local size = Vector2.new(1024, 1024)
	local images, maps = {}, {}
	for _, key in { "Color", "Metalness", "Roughness", "Normal" } do
		local pixels = decode(key)
		assert(buffer.len(pixels) == 4194304, "bad finish map")
		local image = assert(assets:CreateEditableImage({ Size = size }), "texture allocation")
		image:WritePixelsBuffer(Vector2.zero, size, pixels)
		maps[key .. "Map"] = Content.fromObject(image)
		table.insert(images, image)
		task.wait()
	end
	return { template = assets:CreateSurfaceAppearanceAsync(maps), images = images }
end

local function vector(p)
	return Vector3.new(p[1], p[2], p[3])
end

function Collection.compose(batch, mesh, pause)
	local low, high = vector(batch.v[1]), vector(batch.v[1])
	for _, p in batch.v do
		local pos = vector(p)
		low, high = low:Min(pos), high:Max(pos)
	end
	local center = (high + low) * 0.5
	local vertices = table.create(#batch.v)
	for i, p in batch.v do
		vertices[i] = mesh:AddVertex(vector(p) - center)
		if i % 2400 == 0 then
			pause()
		end
	end
	local uvIds, normalIds = {}, {}
	local uv, normals = {}, {}
	local palette, colors = {}, {}
	local f, u, n = batch.f, batch.u, batch.n
	for i = 1, #f, 3 do
		local face = mesh:AddTriangle(vertices[f[i]], vertices[f[i + 1]], vertices[f[i + 2]])
		for corner = 1, 3 do
			local a = (i + corner - 2) * 2
			local b = (i + corner - 2) * 3
			local key = u[a + 1] * 32768 + u[a + 2]
			local dir = Vector3.new(n[b + 1], n[b + 2], n[b + 3])
			uvIds[key] = uvIds[key] or mesh:AddUV(Vector2.new(u[a + 1] / 32768, u[a + 2] / 32768))
			normalIds[dir] = normalIds[dir] or mesh:AddNormal(dir.Unit)
			local level = batch.ao[i + corner - 1]
			local shade = level / 31
			palette[level] = palette[level] or mesh:AddColor(Color3.new(shade, shade, shade), 1)
			colors[corner] = palette[level]
			uv[corner] = uvIds[key]
			normals[corner] = normalIds[dir]
		end
		mesh:SetFaceUVs(face, uv)
		mesh:SetFaceNormals(face, normals)
		mesh:SetFaceColors(face, colors)
		if i % 1800 == 1 then
			pause()
		end
	end
	return center
end

local function build(id)
	shared = shared or material()
	local result = {}
	local batches = http:JSONDecode(buffer.tostring(decode(id)))
	for i, batch in batches do
		local mesh = assert(assets:CreateEditableMesh(), "mesh allocation")
		local center = Collection.compose(batch, mesh, task.wait)
		local part = assets:CreateMeshPartAsync(
			Content.fromObject(mesh),
			{ CollisionFidelity = Enum.CollisionFidelity.Box }
		)
		part.Name = "Finish_" .. id .. "_" .. i
		part.Color = Color3.new(1, 1, 1)
		part.Material = Enum.Material.SmoothPlastic
		part.CanCollide = false
		part.CanQuery = false
		part.CanTouch = false
		part.CastShadow = false
		part.Massless = true
		part.Anchored = true
		shared.template:Clone().Parent = part
		result[i] = { group = batch.group, center = center, part = part, mesh = mesh }
	end
	return result
end

function Collection.start(built, id)
	if not built.yard or not run:IsStudio() or not run:IsClient() or not index[id] then
		return
	end
	built.pendingFinish = id
	if cache[id] ~= nil then
		return
	end
	cache[id] = false
	table.insert(queue, id)
	if active then
		return
	end
	active = true
	task.defer(function()
		while #queue > 0 do
			local name = table.remove(queue, 1)
			local ok, entry = pcall(build, name)
			if ok then
				cache[name] = entry
				if shelves[name] then
					task.defer(shelves[name])
				end
			else
				cache[name] = "failed"
				warn("[Yard finish] " .. name .. ": " .. tostring(entry))
			end
			shelves[name] = nil
		end
		active = false
	end)
end

-- One template per shelf type. Reuse the same EditableMeshes as the local view.
function Collection.shelf(id, ready)
	if not run:IsStudio() or not run:IsClient() or not index[id] then
		return
	end
	if type(cache[id]) == "table" then
		task.defer(ready)
	elseif cache[id] ~= "failed" then
		shelves[id] = ready
		Collection.start({ yard = true }, id)
	end
end

function Collection.install(built, library)
	local items = (library or cache)[built.pendingFinish]
	if not items then
		return false
	end
	built.pendingFinish = nil
	if items == "failed" or #items == 0 then
		return false
	end
	local staged = {}
	for i, item in items do
		local part = item.part:Clone()
		part.CollisionGroup = built.parts[1].CollisionGroup
		staged[i] = part
	end
	for i, part in built.parts do
		local group, look = built.groups[i], built.looks[i]
		if
			(group == "Gun" or group == "Guard" or group == "Mag" or group == "Pump")
			and look ~= "Glow"
			and look ~= "Glass"
			and look ~= "Screen"
			and look ~= "YardArt"
			and not part:GetAttribute("HeroArm")
		then
			part.Transparency = 1
		end
	end
	for i, item in items do
		local part = staged[i]
		part.Parent = built.model
		table.insert(built.parts, part)
		table.insert(built.offsets, CFrame.new(item.center))
		table.insert(built.groups, item.group)
		table.insert(built.looks, "Finish")
	end
	return true
end
return Collection
