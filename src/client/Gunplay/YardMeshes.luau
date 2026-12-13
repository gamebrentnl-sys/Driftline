-- Practice-only, client-local Blender meshes. Keep the saved art until BOTH
-- gloves are ready. Async creation never changes a live viewmodel mid-frame.
local run = game:GetService("RunService")
local http = game:GetService("HttpService")
local assets = game:GetService("AssetService")
local Motion = require(script.Parent.GloveMotion)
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

local function build(name)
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
	return Meshes.compose(name, data, mesh, function()
		return assets:CreateMeshPartAsync(
			Content.fromObject(mesh),
			{ CollisionFidelity = Enum.CollisionFidelity.Box }
		)
	end, task.wait)
end

function Meshes.compose(name, data, mesh, makePart, pause)
	local glove = data.b ~= nil
	local colors = if glove
		then cloth
		else { rgb(38, 42, 49), rgb(102, 110, 115), rgb(174, 172, 156), accent[name], rgb(193, 191, 180) }
	local lo, hi = vector(data.v[1]), vector(data.v[1])
	for _, row in data.v do
		local p = vector(row)
		lo, hi = lo:Min(p), hi:Max(p)
	end
	local center = (lo + hi) * 0.5
	local ids, shades, normals, palette = {}, {}, {}, {}
	for i, c in colors do
		palette[i] = mesh:AddColor(c, 1)
	end
	for i, row in data.v do
		ids[i] = mesh:AddVertex(vector(row) - center)
		shades[i] = palette[row[4]]
		if glove then
			normals[i] = mesh:AddNormal()
		end
	end
	for i = 1, #data.f, 3 do
		local a, b, c = data.f[i], data.f[i + 1], data.f[i + 2]
		local face = mesh:AddTriangle(ids[a], ids[b], ids[c])
		mesh:SetFaceColors(face, { shades[a], shades[b], shades[c] })
		if glove then
			mesh:SetFaceNormals(face, { normals[a], normals[b], normals[c] })
		end
		if i % 2400 == 1 then
			pause()
		end
	end
	local part = makePart()
	part.Name = "Yard_" .. name
	part.Color = rgb(255, 255, 255)
	part.Material = if glove then Enum.Material.SmoothPlastic else Enum.Material.Metal
	part.CanCollide = false
	part.CanQuery = false
	part.CanTouch = false
	part.CastShadow = false
	part.Massless = true
	part.Anchored = true
	local result = { part = part, center = center, mesh = mesh }
	if glove then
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

function Meshes.start(built, id)
	if not built.yard or not run:IsClient() or not run:IsStudio() then
		return
	end
	if built.joints and built.joints.Left and built.joints.Right and built.heroArms == "Kestrel" then
		built.waitForHands = true
		request("Left")
		request("Right")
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
			local left = side == "Left"
			local offset = if left and built.leftHand then built.leftHand - item.palm else Vector3.zero
			local joint = built.joints[side]
			local delta = item.wrist + offset - joint.wrist
			for i, part in built.parts do
				if
					built.sleeves[i] == side
					or part.Name == side .. "Hand_Rubber"
					or part.Name == side .. "Hand_Accent"
				then
					built.offsets[i] += delta
				elseif part.Name == side .. "Hand_Glove" or part.Name == side .. "Hand_Armor" then
					part.Transparency = 1
				end
			end
			joint.wrist += delta
			joint.elbow += delta
			attach(built, item, offset, if left then built.leftGroup else "RightArm")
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
