--[[
	A minimal Vector3 for headless runs (only what the pure gunplay modules use).
	Does nothing when a real Vector3 exists (Roblox, or Lune with @lune/roblox
	put into the globals).
]]
if Vector3 ~= nil then
	return nil
end

local V = {}
V.__index = V
V.__type = "Vector3"

local function new(x: number?, y: number?, z: number?)
	local v = setmetatable({ X = x or 0, Y = y or 0, Z = z or 0 }, V)
	v.Magnitude = math.sqrt(v.X * v.X + v.Y * v.Y + v.Z * v.Z)
	return v
end

V.__add = function(a, b)
	return new(a.X + b.X, a.Y + b.Y, a.Z + b.Z)
end
V.__sub = function(a, b)
	return new(a.X - b.X, a.Y - b.Y, a.Z - b.Z)
end
V.__mul = function(a, b)
	if type(a) == "number" then
		return new(b.X * a, b.Y * a, b.Z * a)
	elseif type(b) == "number" then
		return new(a.X * b, a.Y * b, a.Z * b)
	end
	return new(a.X * b.X, a.Y * b.Y, a.Z * b.Z)
end
V.__eq = function(a, b)
	return a.X == b.X and a.Y == b.Y and a.Z == b.Z
end

local shim = { new = new, zero = new(0, 0, 0) }
_G.Vector3 = shim
local realTypeof = typeof
_G.typeof = function(value)
	if type(value) == "table" and getmetatable(value) == V then
		return "Vector3"
	end
	return realTypeof(value)
end
return nil
