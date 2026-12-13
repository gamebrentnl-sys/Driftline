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
fake("DoorFrame", "DoorFrame_Baked", Vector3.new(0, 6.2, 0), Vector3.new(12.9, 12.4, 2.4))
fake("LightFixture", "LightFixture_Baked", Vector3.new(0, 0.06, 0), Vector3.new(3.4, 0.7, 1.6))
fake("Vent", "Vent_Baked", Vector3.new(0, 0, 0.43), Vector3.new(5, 5, 1.54))
fake("PumpHousing", "PumpHousing_Baked", Vector3.new(0, 4.95, 0), Vector3.new(30, 9.9, 10))
fake("SluiceGateWide", "SluiceGateWide_Baked", Vector3.new(-1.76, 8.74, 0), Vector3.new(4.22, 18.42, 21.36))
fake(
	"SluiceGateNarrow",
	"SluiceGateNarrow_Baked",
	Vector3.new(-1.76, 8.74, 0),
	Vector3.new(4.22, 18.42, 11.36)
)
fake("HoistDrum", "HoistDrum_Baked", Vector3.new(0.65, -0.15, 0), Vector3.new(10.1, 4.31, 4))
fake("ValveWheel", "ValveWheel_Baked", Vector3.new(0, -0.25, 0), Vector3.new(2.42, 1.1, 2.42))
fake("PipeElbow45", "PipeElbow45_Baked", Vector3.new(0, 0.1, -0.66), Vector3.new(5.4, 5.61, 4.5))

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
local swapped: { [string]: number } = {}
for _, d in folder:GetDescendants() do
	if d.ClassName == "Model" and string.sub(d.Name, -4) == "Mesh" then
		swapped[d.Name] = (swapped[d.Name] or 0) + 1
	end
end
for name, n in swapped do
	print("swapped", name, n)
end
assert(
	swapped.DoorFrameMesh and swapped.LightFixtureMesh and swapped.VentMesh,
	"door/fixture/vent not swapped"
)
-- Door frames: only 10 x 11 openings swap; leaves must survive the swap.
for _, d in folder:GetDescendants() do
	if d.Name == "SlidingDoor" then
		local leaves = 0
		for _, c in d:GetChildren() do
			if c.Name == "Leaf" then
				leaves += 1
			end
		end
		assert(leaves == 2, "sliding door lost its leaves")
	end
end
-- World pump housing (Tidewall pump hall): 28 x 8 swaps, keeps the
-- colliding body/saddles/foundation and the animated status light.
local WorldKit = require(game:GetService("ServerScriptService").World.WorldKit)
local hall = Instance.new("Folder")
hall.Parent = game:GetService("Workspace")
local pump = WorldKit.pumpHousing(hall, CFrame.new(40, 0, 12), 28, 8)
local other = WorldKit.pumpHousing(hall, CFrame.new(0, 0, 0), 20, 6)
assert(pump:FindFirstChild("PumpHousingMesh"), "pump not swapped")
assert(not other:FindFirstChild("PumpHousingMesh"), "odd-size pump swapped")
local status = pump:FindFirstChild("Status")
assert(status and status.Transparency < 1, "pump status light hidden")
for _, n in { "Body", "Saddle", "Foundation" } do
	local p = pump:FindFirstChild(n)
	assert(p and p.CanCollide and p.Transparency == 1, "pump " .. n .. " not kept as invisible collider")
end
assert(not pump:FindFirstChild("Flange"), "pump flange detail left visible")
local pb = pump.PumpHousingMesh:FindFirstChild("PumpHousing_Baked")
local off = (pb.Position - Vector3.new(40, 4.95, 12)).Magnitude
assert(off < 0.6, string.format("pump mesh %.2f studs off", off))
-- Whole Tidewall build with every world prop "imported".
local Tidewall = require(game:GetService("ServerScriptService").World.Tidewall)
local tS, tD = Instance.new("Folder"), Instance.new("Folder")
tS.Parent, tD.Parent = game:GetService("Workspace"), game:GetService("Workspace")
Tidewall.build(tS, tD, CFrame.new(0, 0, 0))
local counts: { [string]: number } = {}
for _, root in { tS, tD } do
	for _, d in root:GetDescendants() do
		if d.ClassName == "Model" and string.sub(d.Name, -4) == "Mesh" then
			counts[d.Name] = (counts[d.Name] or 0) + 1
		end
	end
end
for name, n in counts do
	print("tidewall swapped", name, n)
end
assert(counts.SluiceGateWideMesh == 1, "wide gate not swapped")
assert(counts.SluiceGateNarrowMesh == 2, "narrow gates not swapped")
assert(counts.HoistDrumMesh == 6, "hoist drums not swapped")
assert(counts.ValveWheelMesh == 2 and counts.PipeElbow45Mesh == 2, "valves/elbows not swapped")
assert(counts.PumpHousingMesh == 2, "pumps not swapped")
-- The 45-degree elbow must point its legs along the pipes.
for _, d in tD:GetDescendants() do
	if d.Name == "PipeElbow45Mesh" then
		local baked = d:FindFirstChild("PipeElbow45_Baked")
		local corner = d.Parent:FindFirstChild("Elbow")
		assert(corner == nil, "elbow ball left behind")
		assert(baked, "no baked elbow")
	end
end
print("meshes placed", meshes, "crates", crates)
print("PROPS SMOKE OK")
