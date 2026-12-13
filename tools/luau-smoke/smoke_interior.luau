-- Smoke-runs the interior POI build (InteriorPoi.server.luau) on the mock.
-- Usage: luaurun tools/luau-smoke/smoke_interior.luau  (from the repo root)
local root = "."
local mock = loadsource(readfile(root .. "/tools/luau-smoke/roblox_mock.luau"), "roblox_mock")
mock(root)

local SSS = game:GetService("ServerScriptService")
runFile(root .. "/src/server/InteriorPoi.server.luau", SSS)

local ws = game:GetService("Workspace")
local folder = ws:FindFirstChild("DriftlineInterior")
assert(folder, "DriftlineInterior folder not built")

local parts, colliding, shadowLights, lights, neon = 0, 0, 0, 0, 0
local names = {}
for _, d in folder:GetDescendants() do
	if d:IsA("BasePart") then
		parts += 1
		if d.CanCollide then
			colliding += 1
		end
		if d.Material == Enum.Material.Neon then
			neon += 1
		end
		names[d.Name] = (names[d.Name] or 0) + 1
	elseif d:IsA("Light") then
		lights += 1
		if d.Shadows then
			shadowLights += 1
		end
	end
end
print(
	string.format(
		"parts %d (colliding %d, neon %d), lights %d (shadowed %d)",
		parts,
		colliding,
		neon,
		lights,
		shadowLights
	)
)
print(
	"decor-tagged",
	Stats.tags.DriftlineDecor or 0,
	"zones",
	Stats.tags.DriftlineLightingZone or 0,
	"tiny parts",
	Stats.tinyParts or 0
)
for _, n in
	{ "Leaf", "Glass", "Core", "Containment", "LightChannel", "GuideStrip", "Skirting", "WindowPanel" }
do
	print(n, names[n] or 0)
end

-- Door leaves must never collide (they are visual only).
local kit = require(SSS.Interior.SciFiKit)
print("doors", #kit.Doors)
for _, door in kit.Doors do
	assert(#door.leaves == #door.open and #door.leaves == #door.closed, "door table mismatch")
	for _, leaf in door.leaves do
		assert(leaf.CanCollide == false, "door leaf collides: " .. leaf.Name)
	end
end
-- Light budget of the Coil Station rig (docs/specs/visual-art-pass.md 6.5): no lamp grids.
assert(lights <= 44, "too many lights: " .. lights)
assert(shadowLights <= 9, "too many shadowed lights: " .. shadowLights)
print("SMOKE OK")

-- Light inventory by owner part name (for the performance report).
local byOwner = {}
for _, d in folder:GetDescendants() do
	if d:IsA("Light") then
		local key = d.Parent.Name .. "/" .. d.ClassName .. (if d.Shadows then "+shadow" else "")
		byOwner[key] = (byOwner[key] or 0) + 1
	end
end
for k, n in byOwner do
	print("light", k, n)
end
