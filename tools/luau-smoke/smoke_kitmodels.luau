-- Checks that the finished-look details on ability deployables (KitModels)
-- never grow a model's bounding box (the server's deployable hit check uses
-- it) and never collide or take queries.
local root = "."
local mock = loadsource(readfile(root .. "/tools/luau-smoke/roblox_mock.luau"), "roblox_mock")
mock(root)
local KitModels = require(game:GetService("ReplicatedStorage").Shared.Abilities.KitModels)

local function bounds(model, onlyFunctional: boolean, frame)
	local lo, hi = Vector3.new(1e9, 1e9, 1e9), Vector3.new(-1e9, -1e9, -1e9)
	for _, p in model:GetDescendants() do
		if p:IsA("BasePart") and (not onlyFunctional or p.CanQuery ~= false or p.Name == "Body") then
			if onlyFunctional and p:GetAttribute("_detail") then
				continue
			end
			local cf, s = p.CFrame, p.Size / 2
			for _, x in { -1, 1 } do
				for _, y in { -1, 1 } do
					for _, z in { -1, 1 } do
						local w = frame:Inverse() * (cf * Vector3.new(x * s.X, y * s.Y, z * s.Z))
						lo = Vector3.new(math.min(lo.X, w.X), math.min(lo.Y, w.Y), math.min(lo.Z, w.Z))
						hi = Vector3.new(math.max(hi.X, w.X), math.max(hi.Y, w.Y), math.max(hi.Z, w.Z))
					end
				end
			end
		end
	end
	return lo, hi
end

local function check(name, model, functionalNames)
	local lo0, hi0 = Vector3.new(1e9, 1e9, 1e9), Vector3.new(-1e9, -1e9, -1e9)
	-- Model:GetBoundingBox is oriented like the PrimaryPart, so measure there.
	local frame = if model.PrimaryPart then model.PrimaryPart.CFrame else CFrame.new()
	local loA, hiA = bounds(model, false, frame)
	-- functional = parts named in functionalNames
	for _, p in model:GetChildren() do
		if p:IsA("BasePart") and functionalNames[p.Name] then
			local cf, s = p.CFrame, p.Size / 2
			for _, x in { -1, 1 } do
				for _, y in { -1, 1 } do
					for _, z in { -1, 1 } do
						local w = frame:Inverse() * (cf * Vector3.new(x * s.X, y * s.Y, z * s.Z))
						lo0 = Vector3.new(math.min(lo0.X, w.X), math.min(lo0.Y, w.Y), math.min(lo0.Z, w.Z))
						hi0 = Vector3.new(math.max(hi0.X, w.X), math.max(hi0.Y, w.Y), math.max(hi0.Z, w.Z))
					end
				end
			end
		elseif p:IsA("BasePart") then
			assert(
				p.CanCollide == false and p.CanQuery == false,
				name .. ": detail " .. p.Name .. " is solid"
			)
		end
	end
	local grow =
		math.max(lo0.X - loA.X, lo0.Y - loA.Y, lo0.Z - loA.Z, hiA.X - hi0.X, hiA.Y - hi0.Y, hiA.Z - hi0.Z)
	print(string.format("%s: %d parts, bounding box grows by %.3f", name, #model:GetChildren(), grow))
	assert(grow < 0.01, name .. " details grow the bounding box")
end

local color = Color3.fromRGB(80, 170, 230)
local spot = CFrame.new(10, 0, 5) * CFrame.Angles(0, 0.7, 0)
check("gate", KitModels.gate(spot, 8, 9, color), { Pylon = true, Bar = true, Field = true })
check("wall", KitModels.wall(spot, 10, 6, 1.2, color), { Slab = true, Trim = true })
check(
	"stake",
	KitModels.stake("SonarDart", Vector3.new(1, 2, 3), Vector3.new(0.3, 1, 0.2), 1.6, color),
	{ Body = true, Light = true }
)
check(
	"post",
	KitModels.stake("AnchorPost", Vector3.new(1, 2, 3), Vector3.yAxis, 3.5, color),
	{ Body = true, Light = true }
)
print("KITMODELS SMOKE OK")
