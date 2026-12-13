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
local origin = roblox.CFrame.new(100, 0, 9000)
local t0 = os.clock()
local labelHeight = location.build(structure, detail, origin)
print(string.format("built %s in %.2fs, label height %s", LOCATION, os.clock() - t0, tostring(labelHeight)))

local serde = require("@lune/serde")
local out = {}
local function dump(root)
	for _, d in root:GetDescendants() do
		if d:IsA("BasePart") then
			local cf = d.CFrame
			local rel = origin:ToObjectSpace(cf)
			local x, y, z, r00, r01, r02, r10, r11, r12, r20, r21, r22 = rel:GetComponents()
			local kind = "Block"
			if d:IsA("WedgePart") then
				kind = "Wedge"
			elseif d:IsA("Part") then
				kind = tostring(d.Shape.Name)
			end
			local light = nil
			for _, c in d:GetChildren() do
				if c:IsA("Light") then
					light = { c.ClassName, c.Color.R, c.Color.G, c.Color.B, c.Range, c.Brightness }
				end
			end
			table.insert(out, {
				k = kind,
				s = { d.Size.X, d.Size.Y, d.Size.Z },
				p = { x, y, z },
				r = { r00, r01, r02, r10, r11, r12, r20, r21, r22 },
				c = { d.Color.R, d.Color.G, d.Color.B },
				t = d.Transparency,
				m = d.Material.Name,
				decor = d:HasTag("DriftlineDecor"),
				l = light,
			})
		end
	end
end
dump(structure)
dump(detail)
fs.writeFile(process.args[3], serde.encode("json", out))
print("exported", #out)
