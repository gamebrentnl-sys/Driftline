-- Compare the distributable Studio place with both inputs after serialization.
local fs = require("@lune/fs")
local r = require("@lune/roblox")
local args = require("@lune/process").args
local function read(i)
	return r.deserializePlace(fs.readFile(args[i]))
end
local rojo, source, out = read(1), read(2), read(3)
local function sources(root)
	local result = {}
	local n = 0
	for _, o in root:GetDescendants() do
		if o:IsA("LuaSourceContainer") then
			local key = o:GetFullName()
			assert(not result[key], "Duplicate script " .. key)
			result[key] = o.Source
			n += 1
		end
	end
	return result, n
end
local wanted, n = sources(rojo)
local found, m = sources(out)
assert(n == m, "Unexpected script count")
for path, src in wanted do
	assert(found[path] == src, "Changed " .. path)
end
print(n, "matching scripts and modules")
local function art(root)
	local ids = {}
	local meshes, surfaces, variants = 0, 0, 0
	for _, o in root:GetDescendants() do
		local sig = o:GetFullName() .. " " .. o.ClassName
		if o:IsA("MeshPart") then
			meshes += 1
			sig ..= " " .. tostring(o.MeshContent) .. " " .. tostring(o.Size) .. " " .. tostring(o.CFrame)
		elseif o:IsA("SurfaceAppearance") or o:IsA("MaterialVariant") then
			if o:IsA("SurfaceAppearance") then
				surfaces += 1
			else
				variants += 1
			end
			for _, property in { "ColorMap", "NormalMap", "MetalnessMap", "RoughnessMap" } do
				sig ..= " " .. tostring(o[property .. "Content"])
			end
		else
			continue
		end
		table.insert(ids, sig)
	end
	table.sort(ids)
	print(meshes, "meshes", surfaces, "surface sets", variants, "material variants")
	return table.concat(ids, "\n")
end
assert(art(source) == art(out), "Art library drift")
assert(not out.StarterPlayer.StarterPlayerScripts:FindFirstChild("PracticeProbe"), "QA controls in release")
print("Place content checks passed")
