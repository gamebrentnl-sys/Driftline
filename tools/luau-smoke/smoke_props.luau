-- Smoke-tests PropLibrary's swap path with a fake "imported" prop: builds
-- DriftlineAssets.Props.Crate/Console/Reactor (markers + one mesh each, at a
-- 0.01 import scale and an offset, like a careless import) and then the
-- interior, and checks the mesh lands where the Part version was.
local root = "."
local mock = loadsource(readfile(root .. "/tools/luau-smoke/roblox_mock.luau"), "roblox_mock")
mock(root)

local RS = game:GetService("ReplicatedStorage")
local assets = Instance.new("Folder")
assets.Name = "DriftlineAssets"
assets.Parent = RS
local props = Instance.new("Folder")
props.Name = "Props"
props.Parent = assets
local importScale, importOffset = 0.01, Vector3.new(100, 50, -20)
local function fake(name: string, meshName: string, designCenter: Vector3, designSize: Vector3)
	local m = Instance.new("Model")
	m.Name = name
	m.Parent = props
	local function p(n: string, pos: Vector3, size: Vector3)
		local part = Instance.new("MeshPart")
		part.Name = n
		part.Size = size * importScale
		part.CFrame = CFrame.new(importOffset + pos * importScale)
		part.Parent = m
		return part
	end
	p("Marker_Root", Vector3.zero, Vector3.one * 0.03)
	p("Marker_Front", Vector3.new(0, 0, -1), Vector3.one * 0.03)
	p("Marker_Top", Vector3.new(0, 1, 0), Vector3.one * 0.03)
	p(meshName, designCenter, designSize)
	p(name .. "Glow_Glow", designCenter, designSize * 0.1)
end
fake("Crate", "Crate_Baked", Vector3.new(0, 2, 0), Vector3.new(5, 4, 5))
fake("Console", "Console_Baked", Vector3.new(0, 2.6, 0), Vector3.new(5, 5.3, 2.5))
fake("Reactor", "Reactor_Baked", Vector3.new(0, 9.3, 0), Vector3.new(12.6, 18.6, 12.6))

runFile(root .. "/src/server/InteriorPoi.server.luau", game:GetService("ServerScriptService"))
local folder = game:GetService("Workspace"):FindFirstChild("DriftlineInterior")
local meshes, crates = 0, 0
for _, d in folder:GetDescendants() do
	if d.ClassName == "MeshPart" then
		meshes += 1
		assert(d.CanCollide == false, "mesh collides")
	end
	if d.Name == "Crate" and d.ClassName == "Model" then
		crates += 1
		local mesh = d:FindFirstChild("CrateMesh")
		assert(mesh, "crate was not swapped")
		local baked = mesh:FindFirstChild("Crate_Baked")
		-- Visible Part leftovers must be gone; collision proxy stays invisible.
		for _, p in d:GetChildren() do
			if p:IsA("BasePart") then
				assert(p.Transparency == 1, "visible leftover part " .. p.Name)
			end
		end
		local body = d:FindFirstChild("Body")
		local offset = (baked.Position - body.Position).Magnitude
		assert(offset < 0.6, string.format("crate mesh %.2f studs from its body", offset))
		assert(math.abs(baked.Size.Y - body.Size.Y) < 0.01, "crate mesh height " .. baked.Size.Y)
	end
end
assert(crates > 0, "no crates")
print("meshes placed", meshes, "crates", crates)
print("PROPS SMOKE OK")
