--!nocheck
-- Offline harness: runs Driftline's world build code under Lune's Roblox
-- emulation (no physics, no rendering) to catch runtime errors, count parts
-- and sweep the validation probes with an OBB overlap test.
local fs = require("@lune/fs")
local luau = require("@lune/luau")
local process = require("@lune/process")
local roblox = require("@lune/roblox")

local ROOT = process.args[1]
local LOCATION = process.args[2] or "Tidewall"

local Instance = roblox.Instance
local realGame = Instance.new("DataModel")
local workspace = realGame:GetService("Workspace")

-- Random shim (Lune has no Random datatype).
local Font = {
	new = function()
		return nil
	end,
	fromEnum = function()
		return { Family = "" }
	end,
}
local Random = {}
Random.__index = Random
function Random.new(seed)
	return setmetatable({ s = (seed or 1) % 2147483647 }, Random)
end
function Random:_next()
	self.s = (self.s * 16807) % 2147483647
	return self.s / 2147483647
end
function Random:NextNumber(a, b)
	a = a or 0
	b = b or 1
	return a + (b - a) * self:_next()
end
function Random:NextInteger(a, b)
	return math.floor(a + (b - a + 1) * self:_next())
end

local services = {
	RunService = {
		IsStudio = function()
			return false
		end,
		Heartbeat = { Connect = function() end },
	},
	CollectionService = {
		HasTag = function(_, inst, tag)
			return inst:HasTag(tag)
		end,
		GetTagged = function()
			return {}
		end,
	},
}

local loaded = {}
local makeNode

-- Index every source file up front (fs calls yield, which metamethods can't).
local FILES, DIRS, SOURCES = {}, {}, {}
local function walk(dir)
	DIRS[dir] = true
	for _, name in fs.readDir(dir) do
		local full = dir .. "/" .. name
		if fs.isDir(full) then
			walk(full)
		elseif string.sub(name, -5) == ".luau" then
			FILES[full] = true
			SOURCES[full] = fs.readFile(full)
		end
	end
end
walk(ROOT .. "/src")

local function loadFile(path, node)
	if loaded[path] ~= nil then
		return loaded[path]
	end
	local source = SOURCES[path]
	local env
	env = setmetatable({
		script = node,
		require = function(target)
			assert(
				type(target) == "table" and target.__path,
				"require target not a module: " .. tostring(target)
			)
			local file = target.__file
			assert(file, "no module file for " .. target.__path)
			return loadFile(file, target)
		end,
		game = setmetatable({}, {
			__index = function(_, key)
				if key == "GetService" then
					return function(_, name)
						if name == "ReplicatedStorage" then
							return makeNode(
								ROOT .. "/src/shared",
								"ReplicatedStorage",
								{ Shared = ROOT .. "/src/shared" }
							)
						end
						if services[name] then
							return services[name]
						end
						return realGame:GetService(name)
					end
				end
				return realGame[key]
			end,
		}),
		workspace = workspace,
		Instance = Instance,
		Vector3 = roblox.Vector3,
		Vector2 = roblox.Vector2,
		CFrame = roblox.CFrame,
		Color3 = roblox.Color3,
		Enum = roblox.Enum,
		UDim2 = roblox.UDim2,
		UDim = roblox.UDim,
		ColorSequence = roblox.ColorSequence,
		NumberSequence = roblox.NumberSequence,
		NumberSequenceKeypoint = roblox.NumberSequenceKeypoint,
		NumberRange = roblox.NumberRange,
		Random = Random,
		Font = roblox.Font or Font,
		UDim = roblox.UDim,
		RaycastParams = {},
		OverlapParams = {},
		typeof = typeof,
		type = type,
		print = print,
		warn = function(...)
			print("WARN", ...)
		end,
		error = error,
		assert = assert,
		pairs = pairs,
		ipairs = ipairs,
		next = next,
		select = select,
		tostring = tostring,
		tonumber = tonumber,
		pcall = pcall,
		setmetatable = setmetatable,
		getmetatable = getmetatable,
		rawget = rawget,
		math = math,
		string = string,
		table = table,
		os = os,
		task = { defer = function() end, spawn = function() end, wait = function() end },
	}, {})
	local fn = luau.load(source, { debugName = path, environment = env })
	local result = fn()
	loaded[path] = result
	return result
end

-- A node is a fake Instance for a source path (file module or directory).
function makeNode(path, name, overrides)
	local node = { __path = path, Name = name }
	if FILES[path .. ".luau"] then
		node.__file = path .. ".luau"
	elseif DIRS[path] and FILES[path .. "/init.luau"] then
		node.__file = path .. "/init.luau"
	end
	return setmetatable(node, {
		__index = function(_, key)
			if overrides and overrides[key] then
				return makeNode(overrides[key], key)
			end
			if key == "FindFirstChild" or key == "WaitForChild" then
				return function(self, childName)
					if overrides and overrides[childName] then
						return makeNode(overrides[childName], childName)
					end
					local c = path .. "/" .. childName
					if FILES[c .. ".luau"] or DIRS[c] then
						return makeNode(c, childName)
					end
					return nil
				end
			end
			if key == "Parent" then
				local parent = string.match(path, "^(.*)/[^/]+$")
				return makeNode(parent, string.match(parent, "([^/]+)$"))
			end
			local child = path .. "/" .. key
			if FILES[child .. ".luau"] or DIRS[child] then
				return makeNode(child, key)
			end
			error("no child " .. key .. " under " .. path)
		end,
	})
end

local serverRoot = ROOT .. "/src/server"
local worldNode = makeNode(serverRoot .. "/World", "World")
local World = loadFile(worldNode.__file, worldNode)
local location = World.get(LOCATION)
assert(location, "no location " .. LOCATION)

local structure = Instance.new("Model")
structure.Name = "Structure"
structure.Parent = workspace
local detail = Instance.new("Model")
detail.Name = "Detail"
detail.Parent = workspace
-- Workspace.DriftlineWorldStructure in the game: streamed, colliding structure.
local streamed = Instance.new("Model")
streamed.Name = "Streamed"
streamed.Parent = workspace
local origin = roblox.CFrame.new(100, 0, 9000)
local t0 = os.clock()
local labelHeight = location.build(structure, detail, origin, streamed)
print(string.format("built %s in %.2fs, label height %s", LOCATION, os.clock() - t0, tostring(labelHeight)))

-- Stats.
local stats = {
	parts = 0,
	colliding = 0,
	decor = 0,
	lights = 0,
	shadowLights = 0,
	guis = 0,
	emitters = 0,
	structureParts = 0,
	streamedParts = 0,
	neon = 0,
}
local colliders = {}
for _, root in { structure, streamed, detail } do
	for _, d in root:GetDescendants() do
		if d:IsA("BasePart") then
			stats.parts += 1
			if root == structure then
				stats.structureParts += 1
			elseif root == streamed then
				stats.streamedParts += 1
			end
			if d.Material == roblox.Enum.Material.Neon then
				stats.neon += 1
			end
			if d.CanCollide then
				stats.colliding += 1
				table.insert(colliders, d)
			end
			if d:HasTag("DriftlineDecor") then
				stats.decor += 1
				if d.CanCollide then
					print("DECOR COLLIDES", d:GetFullName())
				end
			end
			if d.Size.X <= 0 or d.Size.Y <= 0 or d.Size.Z <= 0 then
				print("BAD SIZE", d:GetFullName(), d.Size)
			end
		elseif d:IsA("Light") then
			stats.lights += 1
			if d.Shadows then
				stats.shadowLights += 1
			end
		elseif d:IsA("SurfaceGui") then
			stats.guis += 1
		elseif d:IsA("ParticleEmitter") then
			stats.emitters += 1
		end
		local slope = d:GetAttribute("SlopeDegrees")
		if slope then
			print(string.format("ramp %s slope %.1f", d:GetFullName(), slope))
		end
	end
end
for k, v in stats do
	print(k, v)
end
if process.env.BREAKDOWN then
	local byName = {}
	for _, c in colliders do
		local key = c.Parent and c.Parent.Name .. "/" .. c.Name or c.Name
		byName[key] = (byName[key] or 0) + 1
	end
	local rows = {}
	for k, v in byName do
		table.insert(rows, { k, v })
	end
	table.sort(rows, function(a, b)
		return a[2] > b[2]
	end)
	for i = 1, math.min(25, #rows) do
		print("BREAKDOWN", rows[i][1], rows[i][2])
	end
	-- Non-colliding parts per group (the model two levels under the location's root).
	local detailBy = {}
	for _, root in { structure, streamed, detail } do
		for _, d in root:GetDescendants() do
			if d:IsA("BasePart") and not d.CanCollide then
				local node = d
				while node.Parent and node.Parent.Parent and node.Parent.Parent.Parent ~= root do
					node = node.Parent
				end
				local key = root.Name .. "/" .. node.Name
				detailBy[key] = (detailBy[key] or 0) + 1
			end
		end
	end
	local detailRows = {}
	for k, v in detailBy do
		table.insert(detailRows, { k, v })
	end
	table.sort(detailRows, function(a, b)
		return a[2] > b[2]
	end)
	for i = 1, math.min(20, #detailRows) do
		print("DETAIL", detailRows[i][1], detailRows[i][2])
	end
end

-- Convex overlap (separating axis theorem) on vertex sets: boxes and wedges
-- exactly; balls/cylinders by an inscribed box (slightly optimistic).
local V3 = roblox.Vector3
local function boxShape(cf, size)
	local hx, hy, hz = size.X / 2, size.Y / 2, size.Z / 2
	local verts = {}
	for _, sx in { -1, 1 } do
		for _, sy in { -1, 1 } do
			for _, sz in { -1, 1 } do
				table.insert(verts, (cf * roblox.CFrame.new(sx * hx, sy * hy, sz * hz)).Position)
			end
		end
	end
	local axes = { cf.RightVector, cf.UpVector, cf.LookVector }
	return { verts = verts, normals = axes, edges = axes }
end
local function wedgeShape(cf, size)
	-- Tall end at local +Z, slope facing local -Z and up.
	local hx, hy, hz = size.X / 2, size.Y / 2, size.Z / 2
	local verts = {}
	for _, sx in { -1, 1 } do
		for _, p in { { -hy, -hz }, { -hy, hz }, { hy, hz } } do
			table.insert(verts, (cf * roblox.CFrame.new(sx * hx, p[1], p[2])).Position)
		end
	end
	local slopeNormal = (cf.Rotation * V3.new(0, size.Z, -size.Y)).Unit
	local slopeDir = (cf.Rotation * V3.new(0, size.Y, size.Z)).Unit
	return {
		verts = verts,
		normals = { cf.RightVector, cf.UpVector, cf.LookVector, slopeNormal },
		edges = { cf.RightVector, cf.UpVector, cf.LookVector, slopeDir },
	}
end
local function interval(shape, axis)
	local lo, hi = math.huge, -math.huge
	for _, v in shape.verts do
		local d = v:Dot(axis)
		lo = math.min(lo, d)
		hi = math.max(hi, d)
	end
	return lo, hi
end
local function intersects(a, b)
	local list = {}
	for _, n in a.normals do
		table.insert(list, n)
	end
	for _, n in b.normals do
		table.insert(list, n)
	end
	for _, e1 in a.edges do
		for _, e2 in b.edges do
			local c = e1:Cross(e2)
			if c.Magnitude > 1e-4 then
				table.insert(list, c.Unit)
			end
		end
	end
	for _, axis in list do
		local a0, a1 = interval(a, axis)
		local b0, b1 = interval(b, axis)
		if a1 < b0 + 0.02 or b1 < a0 + 0.02 then
			return false
		end
	end
	return true
end
local function shapeOf(p)
	local size = p.Size
	if p:IsA("WedgePart") then
		return wedgeShape(p.CFrame, size), size
	end
	if p:IsA("Part") then
		if p.Shape == roblox.Enum.PartType.Ball then
			local s = math.min(size.X, size.Y, size.Z) * 0.75
			return boxShape(p.CFrame, V3.new(s, s, s)), size
		elseif p.Shape == roblox.Enum.PartType.Cylinder then
			local d = math.min(size.Y, size.Z) * 0.75
			return boxShape(p.CFrame, V3.new(size.X, d, d)), size
		end
	end
	return boxShape(p.CFrame, size), size
end

local STAND = roblox.Vector3.new(2.2, 4.4, 2.2)
local CROUCH = roblox.Vector3.new(2.2, 2.4, 2.2)
local fails = 0
for _, probe in location.probes do
	local size = if probe.crouch then CROUCH else STAND
	local blocked
	for i = 1, #probe.points - 1 do
		local p0, p1 = probe.points[i], probe.points[i + 1]
		local a = (origin * roblox.CFrame.new(p0[1], p0[2], p0[3])).Position
		local b = (origin * roblox.CFrame.new(p1[1], p1[2], p1[3])).Position
		local steps = math.max(1, math.ceil((b - a).Magnitude / 0.5))
		for s = 0, steps do
			local p = a:Lerp(b, s / steps) + roblox.Vector3.new(0, 1 + size.Y / 2, 0)
			local look = b - a
			local cf = if look.Magnitude > 0.01
				then roblox.CFrame.lookAt(
					p,
					p + roblox.Vector3.new(look.X, 0, look.Z) + roblox.Vector3.new(0, 0, 1e-3)
				)
				else roblox.CFrame.new(p)
			local probeShape = boxShape(cf, size)
			for _, part in colliders do
				local pcf = part.CFrame
				local psize = part.Size
				if
					(pcf.Position - p).Magnitude < psize.Magnitude / 2 + 4
					and intersects(probeShape, (shapeOf(part)))
				then
					local l = origin:PointToObjectSpace(p)
					blocked = string.format(
						"leg %d blocked by %s at (%.1f, %.1f, %.1f)",
						i,
						part:GetFullName(),
						l.X,
						l.Y - 1 - size.Y / 2,
						l.Z
					)
					break
				end
			end
			if blocked then
				break
			end
		end
		if blocked then
			break
		end
	end
	if blocked then
		fails += 1
		print("FAIL", probe.name, blocked)
	else
		print("ok  ", probe.name)
	end
end
print(string.format("%d/%d probes clear", #location.probes - fails, #location.probes))
