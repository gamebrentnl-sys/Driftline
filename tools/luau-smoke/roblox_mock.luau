--[[
	Minimal Roblox API mock for smoke-running build scripts outside Studio.
	It is NOT an engine: it only checks that builders run without errors
	and produces part counts. Covers what the interior builders use.
]]
local root = ...

-- Vector3 ----------------------------------------------------------------
local V = {}
V.__index = function(v, k)
	if k == "Magnitude" then
		return math.sqrt(v.X * v.X + v.Y * v.Y + v.Z * v.Z)
	elseif k == "Unit" then
		local m = math.sqrt(v.X * v.X + v.Y * v.Y + v.Z * v.Z)
		return Vector3.new(v.X / m, v.Y / m, v.Z / m)
	elseif k == "Dot" then
		return function(a, b)
			return a.X * b.X + a.Y * b.Y + a.Z * b.Z
		end
	elseif k == "Cross" then
		return function(a, b)
			return Vector3.new(a.Y * b.Z - a.Z * b.Y, a.Z * b.X - a.X * b.Z, a.X * b.Y - a.Y * b.X)
		end
	elseif k == "Lerp" then
		return function(a, b, t)
			return a + (b - a) * t
		end
	end
	error("Vector3 has no member " .. tostring(k), 2)
end
local function isV(x)
	return type(x) == "table" and getmetatable(x) == V
end
V.__add = function(a, b)
	assert(isV(a) and isV(b), "Vector3 + non-Vector3")
	return Vector3.new(a.X + b.X, a.Y + b.Y, a.Z + b.Z)
end
V.__sub = function(a, b)
	assert(isV(a) and isV(b), "Vector3 - non-Vector3")
	return Vector3.new(a.X - b.X, a.Y - b.Y, a.Z - b.Z)
end
V.__mul = function(a, b)
	if type(a) == "number" then
		a, b = b, a
	end
	if type(b) == "number" then
		return Vector3.new(a.X * b, a.Y * b, a.Z * b)
	end
	assert(isV(b), "Vector3 * bad operand")
	return Vector3.new(a.X * b.X, a.Y * b.Y, a.Z * b.Z)
end
V.__div = function(a, b)
	if isV(b) then
		return Vector3.new(a.X / b.X, a.Y / b.Y, a.Z / b.Z)
	end
	assert(type(b) == "number", "Vector3 / non-number")
	return Vector3.new(a.X / b, a.Y / b, a.Z / b)
end
V.__unm = function(a)
	return Vector3.new(-a.X, -a.Y, -a.Z)
end
V.__eq = function(a, b)
	return a.X == b.X and a.Y == b.Y and a.Z == b.Z
end
Vector3 = {
	new = function(x, y, z)
		for _, n in { x or 0, y or 0, z or 0 } do
			assert(type(n) == "number" and n == n, "Vector3.new: bad number")
		end
		return setmetatable({ X = x or 0, Y = y or 0, Z = z or 0 }, V)
	end,
}
Vector3.one = Vector3.new(1, 1, 1)
Vector3.zero = Vector3.new(0, 0, 0)
Vector3.xAxis = Vector3.new(1, 0, 0)
Vector3.yAxis = Vector3.new(0, 1, 0)
Vector3.zAxis = Vector3.new(0, 0, 1)

-- CFrame (rotation matrix rows r, position p) ------------------------------
local CF = {}
local function mk(p, r)
	return setmetatable({ p = p, r = r }, CF)
end
local function rot(r, v)
	return Vector3.new(
		r[1] * v.X + r[2] * v.Y + r[3] * v.Z,
		r[4] * v.X + r[5] * v.Y + r[6] * v.Z,
		r[7] * v.X + r[8] * v.Y + r[9] * v.Z
	)
end
CF.__index = function(c, k)
	if k == "Position" or k == "p" then
		return rawget(c, "p")
	elseif k == "LookVector" then
		return -Vector3.new(c.r[3], c.r[6], c.r[9])
	elseif k == "RightVector" then
		return Vector3.new(c.r[1], c.r[4], c.r[7])
	elseif k == "UpVector" then
		return Vector3.new(c.r[2], c.r[5], c.r[8])
	elseif k == "X" or k == "Y" or k == "Z" then
		return c.p[k]
	elseif k == "Rotation" then
		return mk(Vector3.zero, c.r)
	elseif k == "PointToWorldSpace" then
		return function(self, v)
			return self * v
		end
	elseif k == "Inverse" then
		return function(self)
			local r = self.r
			local t = { r[1], r[4], r[7], r[2], r[5], r[8], r[3], r[6], r[9] }
			return mk(-rot(t, self.p), t)
		end
	elseif k == "Lerp" then
		return function(a, b, t)
			return mk(a.p + (b.p - a.p) * t, b.r)
		end
	elseif k == "ToObjectSpace" then
		return function(a, b)
			return a:Inverse() * b
		end
	elseif k == "PointToObjectSpace" then
		return function(a, v)
			return a:Inverse() * v
		end
	end
	error("CFrame has no member " .. tostring(k), 2)
end
CF.__mul = function(a, b)
	assert(getmetatable(a) == CF, "CFrame * : left is not a CFrame")
	if isV(b) then
		return a.p + rot(a.r, b)
	end
	assert(getmetatable(b) == CF, "CFrame * bad operand")
	local x, y = a.r, b.r
	local r = {}
	for i = 0, 2 do
		for j = 1, 3 do
			r[i * 3 + j] = x[i * 3 + 1] * y[j] + x[i * 3 + 2] * y[3 + j] + x[i * 3 + 3] * y[6 + j]
		end
	end
	return mk(a.p + rot(a.r, b.p), r)
end
CF.__add = function(a, b)
	return mk(a.p + b, a.r)
end
CF.__sub = function(a, b)
	return mk(a.p - b, a.r)
end
local I = { 1, 0, 0, 0, 1, 0, 0, 0, 1 }
CFrame = {}
CFrame.new = function(x, y, z, ...)
	if x == nil then
		return mk(Vector3.zero, I)
	elseif isV(x) then
		return mk(x, I)
	end
	assert(type(x) == "number" and type(y) == "number" and type(z) == "number", "CFrame.new: bad args")
	return mk(Vector3.new(x, y, z), I)
end
local function rx(a)
	local c, s = math.cos(a), math.sin(a)
	return mk(Vector3.zero, { 1, 0, 0, 0, c, -s, 0, s, c })
end
local function ry(a)
	local c, s = math.cos(a), math.sin(a)
	return mk(Vector3.zero, { c, 0, s, 0, 1, 0, -s, 0, c })
end
local function rz(a)
	local c, s = math.cos(a), math.sin(a)
	return mk(Vector3.zero, { c, -s, 0, s, c, 0, 0, 0, 1 })
end
CFrame.Angles = function(x, y, z)
	assert(type(x) == "number" and type(y) == "number" and type(z) == "number", "CFrame.Angles: bad args")
	return rx(x) * ry(y) * rz(z)
end
CFrame.fromEulerAnglesXYZ = CFrame.Angles
CFrame.fromEulerAnglesYXZ = function(x, y, z)
	return ry(y) * rx(x) * rz(z)
end
CFrame.fromMatrix = function(p, rx_, ry_, rz_)
	rz_ = rz_ or rx_:Cross(ry_)
	return mk(p, { rx_.X, ry_.X, rz_.X, rx_.Y, ry_.Y, rz_.Y, rx_.Z, ry_.Z, rz_.Z })
end
CFrame.lookAt = function(at, target, up)
	assert(isV(at) and isV(target), "CFrame.lookAt: bad args")
	local look = target - at
	assert(look.Magnitude > 1e-6, "CFrame.lookAt: zero-length direction")
	look = look.Unit
	up = up or Vector3.yAxis
	local right = look:Cross(up)
	if right.Magnitude < 1e-6 then
		right = Vector3.xAxis
	end
	right = right.Unit
	local up2 = right:Cross(look)
	return CFrame.fromMatrix(at, right, up2, -look)
end
CFrame.fromAxisAngle = function(axis, angle)
	local u = axis.Unit
	local c, s, t = math.cos(angle), math.sin(angle), 1 - math.cos(angle)
	local x, y, z = u.X, u.Y, u.Z
	return mk(Vector3.zero, {
		t * x * x + c,
		t * x * y - s * z,
		t * x * z + s * y,
		t * x * y + s * z,
		t * y * y + c,
		t * y * z - s * x,
		t * x * z - s * y,
		t * y * z + s * x,
		t * z * z + c,
	})
end
CFrame.identity = CFrame.new()

-- Color3, Enum, misc ---------------------------------------------------------
local C3 = {
	__index = function(_, k)
		error("Color3 has no member " .. tostring(k), 2)
	end,
}
C3.__eq = function(a, b)
	return a.R == b.R and a.G == b.G and a.B == b.B
end
local V2 = {}
V2.__index = V2
Vector2 = {
	new = function(x, y)
		return setmetatable({ X = x or 0, Y = y or 0 }, V2)
	end,
}
V2.__add = function(a, b)
	return Vector2.new(a.X + b.X, a.Y + b.Y)
end
V2.__sub = function(a, b)
	return Vector2.new(a.X - b.X, a.Y - b.Y)
end
V2.__mul = function(a, b)
	if type(a) == "number" then
		return Vector2.new(a * b.X, a * b.Y)
	elseif type(b) == "number" then
		return Vector2.new(a.X * b, a.Y * b)
	end
	return Vector2.new(a.X * b.X, a.Y * b.Y)
end
V2.__div = function(a, b)
	return Vector2.new(a.X / b, a.Y / b)
end
Vector2.zero = Vector2.new(0, 0)
Vector2.one = Vector2.new(1, 1)

-- Deterministic Random (LCG); NextNumber/NextInteger only.
Random = {
	new = function(seed)
		local state = (seed or 1) % 2147483647
		local r = {}
		local function step()
			state = (state * 48271) % 2147483647
			return state / 2147483647
		end
		function r:NextNumber(lo, hi)
			lo, hi = lo or 0, hi or 1
			return lo + (hi - lo) * step()
		end
		function r:NextInteger(lo, hi)
			return math.floor(lo + (hi - lo + 1) * step())
		end
		return r
	end,
}

-- Opaque value types (only constructed, never inspected here).
local function opaque(kind)
	return {
		new = function(...)
			return { _kind = kind, _args = { ... } }
		end,
		fromRGB = function(...)
			return { _kind = kind, _args = { ... } }
		end,
		fromOffset = function(...)
			return { _kind = kind, _args = { ... } }
		end,
		fromScale = function(...)
			return { _kind = kind, _args = { ... } }
		end,
	}
end
for _, kind in
	{
		"ColorSequence",
		"ColorSequenceKeypoint",
		"NumberSequence",
		"NumberSequenceKeypoint",
		"NumberRange",
		"UDim",
		"UDim2",
		"Font",
		"Rect",
		"PhysicalProperties",
	}
do
	if _G[kind] == nil then
		_G[kind] = opaque(kind)
	end
end

Color3 = {
	new = function(r, g, b)
		return setmetatable({ R = r or 0, G = g or 0, B = b or 0 }, C3)
	end,
}
Color3.fromRGB = function(r, g, b)
	return Color3.new(r / 255, g / 255, b / 255)
end
C3.__index = function(c, k)
	if k == "Lerp" then
		return function(a, b, t)
			return Color3.new(a.R + (b.R - a.R) * t, a.G + (b.G - a.G) * t, a.B + (b.B - a.B) * t)
		end
	end
	error("Color3 has no member " .. tostring(k), 2)
end

Enum = setmetatable({}, {
	__index = function(t, enumName)
		local e = setmetatable({}, {
			__index = function(e, item)
				local v = { Name = item, EnumType = enumName }
				rawset(e, item, v)
				return v
			end,
		})
		rawset(t, enumName, e)
		return e
	end,
})
TweenInfo = {
	new = function(...)
		return { ... }
	end,
}
UDim2 = {
	new = function(...)
		return { ... }
	end,
	fromOffset = function(...)
		return { ... }
	end,
	fromScale = function(...)
		return { ... }
	end,
}
NumberSequence = {
	new = function(...)
		return { ... }
	end,
}
ColorSequence = NumberSequence
NumberRange = NumberSequence

-- Instances ------------------------------------------------------------------
Stats = { parts = 0, instances = 0, byClass = {}, lights = 0, shadowLights = 0, tags = {} }
local Inst = {}
local methods = {}
Inst.__index = function(self, k)
	if methods[k] then
		return methods[k]
	end
	local props = rawget(self, "_props")
	if props[k] ~= nil then
		return props[k]
	end
	for _, child in rawget(self, "_children") do
		if child.Name == k then
			return child
		end
	end
	if k == "Parent" then
		return nil
	end
	if k == "Position" and props.CFrame then
		return props.CFrame.Position
	end
	local class = props.ClassName
	if
		class == "Part"
		or class == "MeshPart"
		or class == "WedgePart"
		or class == "Model"
		or class == "Folder"
	then
		local defaults = { Transparency = 0, CanCollide = true, Material = Enum.Material.Plastic }
		if defaults[k] ~= nil then
			return defaults[k]
		end
	end
	error(string.format("%s is not a valid member of %s %q", tostring(k), class, tostring(props.Name)), 2)
end
Inst.__newindex = function(self, k, v)
	local props = rawget(self, "_props")
	if k == "Parent" then
		local old = props.Parent
		if old then
			local list = rawget(old, "_children")
			for i, c in list do
				if c == self then
					table.remove(list, i)
					break
				end
			end
		end
		props.Parent = v
		if v then
			table.insert(rawget(v, "_children"), self)
		end
		return
	end
	if k == "Shape" then
		assert(props.ClassName == "Part", "Shape on non-Part")
	end
	if k == "Angle" or k == "Face" then
		local ok = props.ClassName == "SpotLight" or props.ClassName == "SurfaceLight"
		if k == "Face" then
			ok = ok
				or props.ClassName == "SurfaceGui"
				or props.ClassName == "Decal"
				or props.ClassName == "Texture"
		end
		assert(ok, k .. " on " .. props.ClassName)
	end
	if
		k == "Size"
		and (props.ClassName == "Part" or props.ClassName == "MeshPart" or props.ClassName == "WedgePart")
	then
		assert(isV(v), "Size must be Vector3")
		assert(
			v.X >= 0 and v.Y >= 0 and v.Z >= 0,
			string.format("negative size on %s: %g %g %g", tostring(props.Name), v.X, v.Y, v.Z)
		)
		if v.X < 0.001 or v.Y < 0.001 or v.Z < 0.001 then
			Stats.tinyParts = (Stats.tinyParts or 0) + 1
		end
	end
	if k == "CFrame" then
		assert(getmetatable(v) == CF, "CFrame property must be a CFrame (" .. tostring(props.Name) .. ")")
	end
	if
		k == "Color"
		and (props.ClassName == "Part" or props.ClassName == "MeshPart" or props.ClassName == "WedgePart")
	then
		assert(getmetatable(v) == C3, "Color must be Color3 on " .. tostring(props.Name))
	end
	props[k] = v
end
local function newInstance(class, path)
	Stats.instances += 1
	Stats.byClass[class] = (Stats.byClass[class] or 0) + 1
	if class == "Part" or class == "MeshPart" or class == "WedgePart" then
		Stats.parts += 1
	end
	if class == "PointLight" or class == "SpotLight" or class == "SurfaceLight" then
		Stats.lights += 1
	end
	local o = setmetatable(
		{
			_props = { ClassName = class, Name = class },
			_children = {},
			_path = path,
			_attrs = {},
			_tags = {},
		},
		Inst
	)
	if class == "PointLight" or class == "SpotLight" or class == "SurfaceLight" then
		o._props.Shadows = false
	end
	return o
end
methods.IsA = function(self, class)
	local c = self.ClassName
	if class == c then
		return true
	end
	if class == "BasePart" then
		return c == "Part" or c == "MeshPart" or c == "WedgePart"
	end
	if class == "Light" then
		return c == "PointLight" or c == "SpotLight" or c == "SurfaceLight"
	end
	if class == "Light" then
		return c == "PointLight" or c == "SpotLight" or c == "SurfaceLight"
	end
	if class == "Instance" then
		return true
	end
	return false
end
methods.GetChildren = function(self)
	return table.clone(rawget(self, "_children"))
end
methods.GetDescendants = function(self)
	local out = {}
	local function walk(o)
		for _, c in rawget(o, "_children") do
			table.insert(out, c)
			walk(c)
		end
	end
	walk(self)
	return out
end
methods.FindFirstChild = function(self, name)
	for _, c in rawget(self, "_children") do
		if c.Name == name then
			return c
		end
	end
	return nil
end
methods.WaitForChild = function(self, name)
	return assert(methods.FindFirstChild(self, name), "WaitForChild would hang: " .. name)
end
methods.FindFirstChildOfClass = function(self, class)
	for _, c in rawget(self, "_children") do
		if c.ClassName == class then
			return c
		end
	end
	return nil
end
methods.SetAttribute = function(self, k, v)
	rawget(self, "_attrs")[k] = v
end
methods.GetAttribute = function(self, k)
	return rawget(self, "_attrs")[k]
end
methods.AddTag = function(self, tag)
	rawget(self, "_tags")[tag] = true
	Stats.tags[tag] = (Stats.tags[tag] or 0) + 1
end
methods.RemoveTag = function(self, tag)
	rawget(self, "_tags")[tag] = nil
end
methods.FindFirstChildWhichIsA = function(self, class)
	for _, c in rawget(self, "_children") do
		if methods.IsA(c, class) then
			return c
		end
	end
	return nil
end
methods.Clone = function(self)
	local props = table.clone(rawget(self, "_props"))
	props.Parent = nil
	local o = setmetatable(
		{ _props = props, _children = {}, _attrs = table.clone(rawget(self, "_attrs")), _tags = {} },
		getmetatable(self)
	)
	Stats.instances += 1
	if props.ClassName == "Part" or props.ClassName == "MeshPart" then
		Stats.parts += 1
	end
	for _, c in rawget(self, "_children") do
		local cc = methods.Clone(c)
		cc.Parent = o
	end
	return o
end
methods.HasTag = function(self, tag)
	return rawget(self, "_tags")[tag] == true
end
methods.Destroy = function(self)
	self.Parent = nil
end
methods.ClearAllChildren = function(self)
	for _, c in methods.GetChildren(self) do
		c.Parent = nil
	end
end
methods.PivotTo = function() end
methods.Connect = function()
	return { Disconnect = function() end }
end
methods.GetPropertyChangedSignal = function()
	return { Connect = methods.Connect }
end
local signal = setmetatable({}, {
	__index = function()
		return function()
			return { Disconnect = function() end }
		end
	end,
})

Instance = {
	new = function(class, parent)
		local o = newInstance(class)
		local props = rawget(o, "_props")
		if class == "Part" then
			props.Touched = { Connect = methods.Connect }
		end
		if parent then
			o.Parent = parent
		end
		return o
	end,
}

-- Module tree mirroring default.project.json --------------------------------
local function dirInstance(name, path)
	local o = newInstance("Folder", path)
	rawget(o, "_props").Name = name
	return o
end
local function fileExists(p)
	return readfile(p) ~= ""
end
local function mountDir(parent, path, list)
	-- list: names of entries (without extension) we need, discovered lazily
end

local lazyMeta
local function moduleNode(name, path, parent)
	local o = newInstance("ModuleScript", path)
	local props = rawget(o, "_props")
	props.Name = name
	props.Parent = parent
	return o
end
-- Resolve children lazily from the filesystem when indexed.
local oldIndex = Inst.__index
Inst.__index = function(self, k)
	local ok, v = pcall(oldIndex, self, k)
	if ok then
		return v
	end
	local base = rawget(self, "_dir")
	if base and type(k) == "string" then
		for _, ext in { ".luau", ".lua" } do
			if fileExists(base .. "/" .. k .. ext) then
				local m = moduleNode(k, base .. "/" .. k .. ext, self)
				table.insert(rawget(self, "_children"), m)
				return m
			end
		end
		if fileExists(base .. "/" .. k .. "/init.luau") then
			local m = moduleNode(k, base .. "/" .. k .. "/init.luau", self)
			rawset(m, "_dir", base .. "/" .. k)
			table.insert(rawget(self, "_children"), m)
			return m
		end
		-- a plain directory: probe by assuming it exists if a known file is inside; we mark it as dir.
		local d = dirInstance(k)
		rawset(d, "_dir", base .. "/" .. k)
		rawget(d, "_props").Parent = self
		table.insert(rawget(self, "_children"), d)
		return d
	end
	error(v, 2)
end

local cache = {}
local function makeScript(path, parent)
	local s = newInstance("Script", path)
	rawget(s, "_props").Parent = parent
	return s
end
function runFile(path, parent)
	local code = readfile(path)
	assert(code ~= "", "missing file " .. path)
	local fn = loadsource(code, path)
	local env = setmetatable({ script = makeScript(path, parent) }, { __index = _G })
	setfenv(fn, env)
	return fn()
end
require = function(mod)
	assert(type(mod) == "table" and rawget(mod, "_path"), "require: not a ModuleScript")
	local path = rawget(mod, "_path")
	if cache[path] == nil then
		local code = readfile(path)
		assert(code ~= "", "missing module " .. path)
		local fn = loadsource(code, path)
		local env = setmetatable({ script = mod }, { __index = _G })
		setfenv(fn, env)
		cache[path] = fn()
	end
	return cache[path]
end

local services = {}
local function service(name)
	if not services[name] then
		local s = newInstance(name)
		rawget(s, "_props").Name = name
		services[name] = s
	end
	return services[name]
end
local RS = service("ReplicatedStorage")
local shared = dirInstance("Shared")
rawset(shared, "_dir", root .. "/src/shared")
rawget(shared, "_props").Parent = RS
table.insert(rawget(RS, "_children"), shared)
local SSS = service("ServerScriptService")
rawset(SSS, "_dir", root .. "/src/server")

local Players = service("Players")
methods.GetPlayers = function()
	return {}
end
local TweenService = service("TweenService")
methods.Create = function()
	return { Play = function() end }
end
local CollectionService = service("CollectionService")
methods.GetTagged = function()
	return {}
end
local MaterialService = service("MaterialService")
methods.FillBlock = function() end -- Workspace.Terrain
methods.FillCylinder = function() end
methods.IsStudio = function() return false end
methods.FillBall = function() end
methods.FillWedge = function() end
methods.FillRegion = function() end
warn = warn or print
game = setmetatable({}, {
	__index = function(_, k)
		if k == "GetService" then
			return function(_, name)
				return service(name)
			end
		end
		return service(k)
	end,
})
workspace = service("Workspace")
local pending = {}
task = {
	spawn = function(f, ...)
		table.insert(pending, f)
	end,
	defer = function(f, ...)
		table.insert(pending, f)
	end,
	delay = function(_, f)
		table.insert(pending, f)
	end,
	wait = function()
		return 0
	end,
}
typeof = function(v)
	if isV(v) then
		return "Vector3"
	elseif type(v) == "table" and getmetatable(v) == CF then
		return "CFrame"
	elseif type(v) == "table" and getmetatable(v) == C3 then
		return "Color3"
	elseif type(v) == "table" and getmetatable(v) == Inst then
		return "Instance"
	end
	return type(v)
end
print = print
