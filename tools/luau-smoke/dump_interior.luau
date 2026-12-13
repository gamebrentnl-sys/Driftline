-- Builds the interior on the mock and prints every part and light as one
-- line of tab-separated values, for tools/blender/render_interior.py.
local root = "."
local mock = loadsource(readfile(root .. "/tools/luau-smoke/roblox_mock.luau"), "roblox_mock")
mock(root)
local SSS = game:GetService("ServerScriptService")
runFile(root .. "/src/server/InteriorPoi.server.luau", SSS)
local folder = game:GetService("Workspace"):FindFirstChild("DriftlineInterior")
local function f(n)
	return string.format("%.4f", n)
end
for _, d in folder:GetDescendants() do
	if d:IsA("BasePart") and rawget(rawget(d, "_props"), "Color") and d.Transparency < 1 then
		local cf, s, c = d.CFrame, d.Size, d.Color
		local r = rawget(cf, "r")
		local shape = rawget(rawget(d, "_props"), "Shape")
		print(table.concat({
			"PART",
			d.Name,
			f(cf.Position.X),
			f(cf.Position.Y),
			f(cf.Position.Z),
			f(r[1]),
			f(r[2]),
			f(r[3]),
			f(r[4]),
			f(r[5]),
			f(r[6]),
			f(r[7]),
			f(r[8]),
			f(r[9]),
			f(s.X),
			f(s.Y),
			f(s.Z),
			f(c.R),
			f(c.G),
			f(c.B),
			d.Material.Name,
			f(d.Transparency),
			if d.ClassName == "WedgePart" then "Wedge" elseif shape then shape.Name else "Block",
		}, "\t"))
	elseif d:IsA("Light") and d.Parent and d.Parent:IsA("BasePart") then
		local p = d.Parent.CFrame
		local c = d.Color
		print(table.concat({
			"LIGHT",
			d.ClassName,
			f(p.Position.X),
			f(p.Position.Y),
			f(p.Position.Z),
			f(c.R),
			f(c.G),
			f(c.B),
			f(d.Range),
			f(d.Brightness),
		}, "\t"))
	end
end
