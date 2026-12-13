-- TrainingFrame with the skinned Kestrel body (spec 10 C5): dressing a dummy
-- changes no body part, only adds welded cosmetic meshes; setTier recolours
-- the tier parts only. Runs on data-only instances.
local roblox = require("@lune/roblox")
local Instance, Vector3, CFrame, Color3 = roblox.Instance, roblox.Vector3, roblox.CFrame, roblox.Color3

return function(t, place)
	local TrainingFrame = place.require(place.find("ReplicatedStorage.Shared.Characters.TrainingFrame"))
	local ReferenceRig = place.require(place.find("ReplicatedStorage.Shared.Characters.ReferenceRig"))
	local replicated = place.game:GetService("ReplicatedStorage")

	local function importKestrel()
		local assets = replicated:FindFirstChild("DriftlineAssets") or Instance.new("Folder")
		assets.Name = "DriftlineAssets"
		assets.Parent = replicated
		local characters = assets:FindFirstChild("Characters") or Instance.new("Folder")
		characters.Name = "Characters"
		characters.Parent = assets
		local model = Instance.new("Model")
		model.Name = "Kestrel"
		for _, name in { "Body_Suit", "Body_Armor", "Body_Accent", "Body_Energy", "Body_Visor" } do
			local mesh = Instance.new("MeshPart")
			mesh.Name = name
			if name == "Body_Suit" or name == "Body_Armor" then
				local appearance = Instance.new("SurfaceAppearance")
				appearance.Color = Color3.new(1, 1, 1)
				appearance.Parent = mesh
			end
			mesh.Parent = model
		end
		model.Parent = characters
		return model
	end

	local function makeDummy()
		local model = Instance.new("Model")
		local root = Instance.new("Part")
		root.Name = "HumanoidRootPart"
		root.CanCollide = true
		root.CFrame = CFrame.new(5, 6, 7)
		root.Parent = model
		for name, ref in ReferenceRig do
			local part = Instance.new("Part")
			part.Name = name
			part.Size = ref.size
			part.CanCollide = false
			part.CanQuery = true
			part.Parent = model
		end
		local hitboxes = Instance.new("Folder")
		hitboxes.Name = "Hitboxes"
		hitboxes.Parent = model
		return model
	end

	-- Tests may run after this function returns, so each one imports and removes its own Kestrel.
	local function test(name, fn)
		t.test(name, function()
			local source = importKestrel()
			local ok, err = pcall(fn)
			source:Destroy()
			if not ok then
				error(err, 0)
			end
		end)
	end

	test("skinned frame: body parts, hitboxes and collisions are unchanged", function()
		local model = makeDummy()
		local before = {}
		for _, child in model:GetChildren() do
			if child:IsA("BasePart") then
				before[child.Name] = { child.Size, child.CFrame, child.CanCollide, child.CanQuery }
			end
		end
		TrainingFrame.dress(model, 3)
		for name, was in before do
			local part = model:FindFirstChild(name)
			t.eq(part.Size, was[1], name .. " size")
			t.eq(part.CFrame, was[2], name .. " cframe")
			t.eq(part.CanCollide, was[3], name .. " collide")
			t.eq(part.CanQuery, was[4], name .. " query")
		end
		t.eq(#model.Hitboxes:GetChildren(), 0)
	end)

	test("skinned frame: the Body_ meshes are in, cosmetic only", function()
		local model = makeDummy()
		TrainingFrame.dress(model, 2)
		for _, name in { "Body_Suit", "Body_Armor", "Body_Accent", "Body_Energy", "Body_Visor" } do
			local mesh = model:FindFirstChild(name)
			t.ok(mesh ~= nil, name .. " present")
			t.eq(mesh.CanCollide, false)
			t.eq(mesh.CanQuery, false)
			t.eq(mesh.Massless, true)
		end
	end)

	test("skinned frame: palette and setTier recolour only the tier parts", function()
		local model = makeDummy()
		TrainingFrame.dress(model, 1)
		local visor = model:FindFirstChild("Body_Visor")
		local armor = model:FindFirstChild("Body_Armor")
		t.eq(visor.Color, TrainingFrame.tierColor(1))
		local armorTint = armor:FindFirstChildOfClass("SurfaceAppearance").Color
		t.ok(armorTint ~= Color3.new(1, 1, 1), "armour tinted frame grey")
		TrainingFrame.setTier(model, 4)
		t.eq(visor.Color, TrainingFrame.tierColor(4))
		t.eq(model:FindFirstChild("Body_Energy").Color, TrainingFrame.tierColor(4))
		t.eq(armor:FindFirstChildOfClass("SurfaceAppearance").Color, armorTint)
		t.eq(model:GetAttribute(TrainingFrame.TierAttribute), 4)
	end)

	test("skinned frame: dressing twice keeps one set of meshes", function()
		local model = makeDummy()
		TrainingFrame.dress(model, 1)
		TrainingFrame.dress(model, 2)
		local count = 0
		for _, child in model:GetChildren() do
			if child.Name == "Body_Visor" then
				count += 1
			end
		end
		t.eq(count, 1)
	end)
end
