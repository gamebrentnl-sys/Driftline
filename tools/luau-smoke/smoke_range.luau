-- Smoke-runs the Proving Yard build (Range/RangeBuilder) on the mock.
-- Usage: luaurun tools/luau-smoke/smoke_range.luau  (from the repo root)
local root = "."
local mock = loadsource(readfile(root .. "/tools/luau-smoke/roblox_mock.luau"), "roblox_mock")
mock(root)

local SSS = game:GetService("ServerScriptService")
local terrain = Instance.new("Terrain")
terrain.Name = "Terrain"
terrain.Parent = game:GetService("Workspace")
local RangeBuilder = require(SSS.Range.RangeBuilder)
local yard, targets = RangeBuilder.build()

local ws = game:GetService("Workspace")
assert(ws:FindFirstChild("DriftlineProvingYard") == yard, "yard not in Workspace")
assert(ws:FindFirstChild("DriftlineRangeTargets") == targets, "targets not in Workspace")
assert(yard:GetAttribute("RangeOrigin") ~= nil, "RangeOrigin missing")

local parts, billboards, shadowLights, lights = 0, 0, 0, 0
for _, d in yard:GetDescendants() do
	if d:IsA("BasePart") then
		parts += 1
		local size = d.Size
		assert(size.X > 0 and size.Y > 0 and size.Z > 0, "bad part size: " .. d.Name)
	elseif d:IsA("BillboardGui") then
		billboards += 1
	elseif d:IsA("Light") then
		lights += 1
		if d.Shadows then
			shadowLights += 1
		end
	end
end
local targetParts = 0
for _, d in targets:GetDescendants() do
	if d:IsA("BasePart") then
		targetParts += 1
	end
end
print(string.format("yard parts %d, target parts %d, lights %d (shadowed %d)", parts, targetParts, lights, shadowLights))
assert(billboards == 0, "the range must not build floating labels")
assert(parts <= 2500, "part budget exceeded: " .. parts)
assert(targetParts <= 200, "target model too big: " .. targetParts)
print("SMOKE OK")
