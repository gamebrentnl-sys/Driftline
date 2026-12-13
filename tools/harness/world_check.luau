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
local Font = { new = function() return nil end, fromEnum = function() return { Family = "" } end }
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
	RunService = { IsStudio = function() return false end, Heartbeat = { Connect = function() end } },
	CollectionService = {
		HasTag = function(_, inst, tag) return inst:HasTag(tag) end,
		GetTagged = function() return {} end,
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
			assert(type(target) == "table" and target.__path, "require target not a module: " .. tostring(target))
			local file = target.__file
			assert(file, "no module file for " .. target.__path)
			return loadFile(file, target)
		end,
		game = setmetatable({}, {
			__index = function(_, key)
				if key == "GetService" then
					return function(_, name)
						if name == "ReplicatedStorage" then
							return makeNode(ROOT .. "/src/shared", "ReplicatedStorage", { Shared = ROOT .. "/src/shared" })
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
		warn = function(...) print("WARN", ...) end,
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
local origin = roblox.CFrame.new(1285.7, 0, 9964.3)
local t0 = os.clock()
local labelHeight = location.build(structure, detail, origin)
print(string.format("built %s in %.2fs, label height %s", LOCATION, os.clock() - t0, tostring(labelHeight)))

-- Stats.
local stats = { parts = 0, colliding = 0, decor = 0, lights = 0, shadowLights = 0, guis = 0, emitters = 0, structureParts = 0 }
local colliders = {}
for _, root in { structure, detail } do
	for _, d in root:GetDescendants() do
		if d:IsA("BasePart") then
			stats.parts += 1
			if root == structure then
				stats.structureParts += 1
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

-- OBB overlap (separating axis theorem) between a part and a probe box.
local function axes(cf)
	return { cf.RightVector, cf.UpVector, cf.LookVector }
end
local function project(cf, size, axis)
	local r = 0
	local a = axes(cf)
	r += math.abs(a[1]:Dot(axis)) * size.X / 2
	r += math.abs(a[2]:Dot(axis)) * size.Y / 2
	r += math.abs(a[3]:Dot(axis)) * size.Z / 2
	return r
end
local function overlaps(cfA, sizeA, cfB, sizeB)
	local d = cfB.Position - cfA.Position
	local list = {}
	for _, v in axes(cfA) do table.insert(list, v) end
	for _, v in axes(cfB) do table.insert(list, v) end
	for _, a in axes(cfA) do
		for _, b in axes(cfB) do
			local c = a:Cross(b)
			if c.Magnitude > 1e-4 then table.insert(list, c.Unit) end
		end
	end
	for _, axis in list do
		if math.abs(d:Dot(axis)) > project(cfA, sizeA, axis) + project(cfB, sizeB, axis) - 0.02 then
			return false
		end
	end
	return true
end
-- Shapes: balls/cylinders are approximated by an inscribed box (slightly
-- optimistic) to avoid corner false positives.
local function shapeOf(p)
	local size = p.Size
	if p:IsA("Part") then
		if p.Shape == roblox.Enum.PartType.Ball then
			local s = math.min(size.X, size.Y, size.Z) * 0.75
			return p.CFrame, roblox.Vector3.new(s, s, s)
		elseif p.Shape == roblox.Enum.PartType.Cylinder then
			local d = math.min(size.Y, size.Z) * 0.75
			return p.CFrame, roblox.Vector3.new(size.X, d, d)
		end
	end
	return p.CFrame, size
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
			local cf = if look.Magnitude > 0.01 then roblox.CFrame.lookAt(p, p + roblox.Vector3.new(look.X, 0, look.Z) + roblox.Vector3.new(0, 0, 1e-3)) else roblox.CFrame.new(p)
			for _, part in colliders do
				local pcf, psize = shapeOf(part)
				if (pcf.Position - p).Magnitude < psize.Magnitude / 2 + 4 and overlaps(cf, size, pcf, psize) then
					local l = origin:PointToObjectSpace(p)
					blocked = string.format("leg %d blocked by %s at (%.1f, %.1f, %.1f)", i, part:GetFullName(), l.X, l.Y - 1 - size.Y / 2, l.Z)
					break
				end
			end
			if blocked then break end
		end
		if blocked then break end
	end
	if blocked then
		fails += 1
		print("FAIL", probe.name, blocked)
	else
		print("ok  ", probe.name)
	end
end
print(string.format("%d/%d probes clear", #location.probes - fails, #location.probes))
