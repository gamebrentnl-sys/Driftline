-- Lists every light the Coil Station builds (kind, parent, range, brightness, shadows)
-- and totals. Used to compare the light rig before/after (visual art pass T2).
-- Usage (repo root): tools/luau-smoke/runner/target/release/luaurun tools/luau-smoke/count_lights.luau
local root = "."
local mock = loadsource(readfile(root .. "/tools/luau-smoke/roblox_mock.luau"), "roblox_mock")
mock(root)
local SSS = game:GetService("ServerScriptService")
runFile(root .. "/src/server/InteriorPoi.server.luau", SSS)
local folder = game:GetService("Workspace"):FindFirstChild("DriftlineInterior")
local total, shadowed = 0, 0
local byKind = {}
for _, d in folder:GetDescendants() do
	if d:IsA("Light") then
		total += 1
		if d.Shadows then
			shadowed += 1
		end
		byKind[d.ClassName] = (byKind[d.ClassName] or 0) + 1
		print(
			string.format(
				"LIGHT %-11s %-14s range %-3d bright %.1f shadows %s",
				d.ClassName,
				d.Parent.Name,
				d.Range,
				d.Brightness,
				tostring(d.Shadows)
			)
		)
	end
end
local parts = 0
for _, d in folder:GetDescendants() do
	if d:IsA("BasePart") then
		parts += 1
	end
end
print(string.format("TOTAL lights %d, shadowed %d, parts %d", total, shadowed, parts))
for k, v in byKind do
	print("  " .. k, v)
end
