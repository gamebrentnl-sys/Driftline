-- Practice-only, client-local Blender meshes. Keep the saved art until BOTH
-- gloves are ready. Async creation never changes a live viewmodel mid-frame.
local run = game:GetService("RunService")
local http = game:GetService("HttpService")
local assets = game:GetService("AssetService")
local Motion = require(script.Parent.GloveMotion)
local Material = require(script.Parent.YardMaterial)
local Meshes = {}
local cache = {}
local rgb = Color3.fromRGB
local cloth = {
	rgb(110, 106, 98),
	rgb(66, 63, 60),
	rgb(146, 139, 123),
	rgb(53, 58, 66),
	rgb(67, 74, 81),
	rgb(157, 146, 126),
}
local accent = { Kestrel = rgb(243, 151, 53), Wisp = rgb(101, 212, 190), Breaker = rgb(227, 95, 60) }
local function vector(v)
	return Vector3.new(v[1], v[2], v[3])
end

local function build(name, surface)
	local art = script.Parent.YardArt
	local chunks = {}
	for i = 1, 8 do
		local item = art:FindFirstChild(name .. tostring(i))
		if not item then
			break
		end
		chunks[i] = require(item)
	end
	local data = http:JSONDecode(table.concat(chunks))
	local mesh = assert(assets:CreateEditableMesh(), "local mesh budget")
	local entry = Meshes.compose(name, data, mesh, function()
		return assets:CreateMeshPartAsync(
			Content.fromObject(mesh),
			{ CollisionFidelity = Enum.CollisionFidelity.Box }
		)
	end, task.wait, surface ~= nil)
	if surface then
		surface.template:Clone().Parent = entry.part
	end
	return entry
end

function Meshes.compose(name, data, mesh, makePart, pause, textured)
	local glove = data.b ~= nil
	local smooth = glove or data.elbow ~= nil
	local colors = if smooth
		then cloth
		else { rgb(38, 42, 49), rgb(102, 110, 115), rgb(174, 172, 156), accent[name], rgb(193, 191, 180) }
	local lo, hi = vector(data.v[1]), vector(data.v[1])
	for _, row in data.v do
		local p = vector(row)
		lo, hi = lo:Min(p), hi:Max(p)
	end
	local center = (lo + hi) * 0.5
	local ids, shades, normals, palette = {}, {}, {}, {}
	if not textured then
		for i, c in colors do
			palette[i] = mesh:AddColor(c, 1)
		end
	end
	for i, row in data.v do
		ids[i] = mesh:AddVertex(vector(row) - center)
		shades[i] = palette[row[4]]
		if smooth then
			normals[i] = mesh:AddNormal()
		end
	end
	local uvIds = {}
	local function corner(i)
		local key = data.uv[i]
		if not uvIds[key] then
			uvIds[key] = mesh:AddUV(Vector2.new(math.floor(key / 4096) / 4095, key % 4096 / 4095))
		end
		return uvIds[key]
	end
	for i = 1, #data.f, 3 do
		local a, b, c = data.f[i], data.f[i + 1], data.f[i + 2]
		local face = mesh:AddTriangle(ids[a], ids[b], ids[c])
		if textured then
			mesh:SetFaceUVs(face, { corner(i), corner(i + 1), corner(i + 2) })
		else
			mesh:SetFaceColors(face, { shades[a], shades[b], shades[c] })
		end
		if smooth then
			mesh:SetFaceNormals(face, { normals[a], normals[b], normals[c] })
		end
		if i % 2400 == 1 then
			pause()
		end
	end
	local part = makePart()
	part.Name = "Yard_" .. name
	part.Color = rgb(255, 255, 255)
	part.Material = if smooth then Enum.Material.SmoothPlastic else Enum.Material.Metal
	part.CanCollide = false
	part.CanQuery = false
	part.CanTouch = false
	part.CastShadow = false
	part.Massless = true
	part.Anchored = true
	local result = { part = part, center = center, mesh = mesh }
	if data.elbow then
		result.elbow = vector(data.elbow)
		result.wrist = vector(data.w)
	elseif glove then
		result.motion = Motion.new(data, name == "Left")
		result.palm = vector(data.palm)
		result.wrist = vector(data.w)
		result.write = function(i, p)
			mesh:SetPosition(ids[i], p - center)
		end
	end
	return result
end

local function request(name)
	if cache[name] ~= nil then
		return
	end
	cache[name] = false
	task.defer(function()
		local ok, entry = pcall(build, name)
		if ok then
			cache[name] = entry
		else
			warn("[Yard art] " .. name .. ": " .. tostring(entry))
		end
	end)
end

local function requestHands()
	if cache.Left ~= nil then
		return
	end
	cache.Left = false
	task.defer(function()
		local batch = {}
		local surface
		local ok, reason = pcall(function()
			local folder = script.Parent.GloveMaps
			surface = Material.create(folder, require(folder.Index))
			for _, name in { "Left", "Right", "SleeveLeft", "SleeveRight" } do
				batch[name] = build(name, surface)
			end
		end)
		if ok then
			cache.surface = surface
			for name, item in batch do
				cache[name] = item
			end
		else
			for _, item in batch do
				item.part:Destroy()
				item.mesh:Destroy()
			end
			if surface then
				surface.template:Destroy()
				for _, img in surface.images do
					img:Destroy()
				end
			end
			warn("[Yard art] Using simple gloves: " .. tostring(reason))
			cache.Left = nil
			request("Left")
			request("Right")
		end
	end)
end

function Meshes.start(built, id)
	if not built.yard or not run:IsClient() or not run:IsStudio() then
		return
	end
	if built.joints and built.joints.Left and built.joints.Right and built.heroArms == "Kestrel" then
		built.waitForHands = true
		requestHands()
	end
	if built.counter then
		built.waitForTrim = id
		request(id)
	end
end

local function attach(built, item, offset, group)
	local part = item.part:Clone()
	part.CollisionGroup = built.parts[1].CollisionGroup
	part:SetAttribute("HeroArm", group ~= "Gun")
	part.Parent = built.model
	table.insert(built.parts, part)
	table.insert(built.offsets, CFrame.new(item.center + offset))
	table.insert(built.groups, group)
	table.insert(built.looks, "YardArt")
end

function Meshes.install(built, library)
	local ready = library or cache
	local changed = false
	local trim = built.waitForTrim and ready[built.waitForTrim]
	if trim then
		attach(built, trim, built.counter, "Gun")
		built.waitForTrim = nil
		changed = true
	end
	if built.waitForHands and ready.Left and ready.Right then
		for _, side in { "Left", "Right" } do
			local item = ready[side]
			local sleeve = ready.SleeveLeft and ready.SleeveRight and ready["Sleeve" .. side]
			local left = side == "Left"
			local offset = if left and built.leftHand then built.leftHand - item.palm else Vector3.zero
			local joint = built.joints[side]
			local delta = item.wrist + offset - joint.wrist
			for i, part in built.parts do
				if
					(sleeve and (built.sleeves[i] == side or part.Name:find("^" .. side .. "Hand_")))
					or part.Name == side .. "Hand_Glove"
					or part.Name == side .. "Hand_Armor"
				then
					part.Transparency = 1
				elseif
					built.sleeves[i] == side
					or part.Name == side .. "Hand_Rubber"
					or part.Name == side .. "Hand_Accent"
				then
					built.offsets[i] += delta
				end
			end
			joint.wrist += delta
			local group = if left then built.leftGroup else "RightArm"
			if sleeve then
				joint.elbow = sleeve.elbow + offset
				attach(built, sleeve, offset, group)
				built.sleeves[#built.parts] = side
			else
				joint.elbow += delta
			end
			attach(built, item, offset, group)
		end
		built.waitForHands = nil
		built.fingers = { ready.Left, ready.Right }
		built.fingerClock = 0
		changed = true
	end
	return changed
end

function Meshes.animate(built, dt, info)
	built.fingerClock += dt
	if built.fingerClock < 1 / 60 - 0.0001 then
		return
	end
	for _, item in built.fingers do
		Motion.step(item.motion, built.fingerClock, info, item.write)
	end
	built.fingerClock = 0
end
return Meshes
