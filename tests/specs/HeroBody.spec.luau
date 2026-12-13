-- HeroBody: the skinned third-person body path (spec 10, C2) and its fallback.
-- Runs on data-only instances: no skinning is simulated, so these tests prove
-- what is cloned where, how it is welded and tinted, and that the rigid path
-- and body sizes stay untouched.
local roblox = require("@lune/roblox")
local Instance, Vector3, CFrame, Color3 = roblox.Instance, roblox.Vector3, roblox.CFrame, roblox.Color3

return function(t, place)
	local HeroBody = place.require(place.find("ReplicatedStorage.Shared.Characters.HeroBody"))
	local HeroArmor = place.require(place.find("ReplicatedStorage.Shared.Characters.HeroArmor"))
	local ReferenceRig = place.require(place.find("ReplicatedStorage.Shared.Characters.ReferenceRig"))
	local HeroVisuals = place.require(place.find("ReplicatedStorage.Shared.Characters.HeroVisuals"))
	local replicated = place.game:GetService("ReplicatedStorage")

	local function charactersFolder()
		local assets = replicated:FindFirstChild("DriftlineAssets")
		if not assets then
			assets = Instance.new("Folder")
			assets.Name = "DriftlineAssets"
			assets.Parent = replicated
		end
		local folder = assets:FindFirstChild("Characters")
		if not folder then
			folder = Instance.new("Folder")
			folder.Name = "Characters"
			folder.Parent = assets
		end
		return folder
	end

	-- Imported hero model with skinned meshes. `boneOn`: names of meshes that get a Bone.
	local function importHero(name: string, meshNames: { string }, boneOn: { [string]: boolean })
		local model = Instance.new("Model")
		model.Name = name
		for _, meshName in meshNames do
			local mesh = Instance.new("MeshPart")
			mesh.Name = meshName
			mesh.Size = Vector3.new(2, 6, 1)
			if boneOn[meshName] then
				local bone = Instance.new("Bone")
				bone.Name = "UpperTorso"
				bone.Parent = mesh
			end
			mesh.Parent = model
		end
		model.Parent = charactersFolder()
		return model
	end

	local function makeCharacter()
		local character = Instance.new("Model")
		local root = Instance.new("Part")
		root.Name = "HumanoidRootPart"
		root.Size = Vector3.new(2, 2, 1)
		root.CFrame = CFrame.new(10, 20, 30)
		root.Parent = character
		for name, ref in ReferenceRig do
			local part = Instance.new("Part")
			part.Name = name
			part.Size = ref.size
			part.Parent = character
		end
		return character
	end

	local function bonesIn(mesh)
		local count = 0
		for _, child in mesh:GetChildren() do
			if child:IsA("Bone") then
				count += 1
			end
		end
		return count
	end

	local names = { "Body_Suit", "Body_Armor", "Body_Accent", "Body_Energy", "Body_Visor" }

	t.test("lookOf reads the look from Body_ names only", function()
		t.eq(HeroBody.lookOf("Body_Suit"), "Suit")
		t.eq(HeroBody.lookOf("Body_Visor"), "Visor")
		t.eq(HeroBody.lookOf("UpperTorso_Armor"), nil)
		t.eq(HeroBody.lookOf("Body_"), nil)
	end)

	t.test("no imported body: apply changes nothing", function()
		local character = makeCharacter()
		local before = #character:GetChildren()
		t.eq(HeroBody.isAvailable("NoSuchHero"), false)
		t.eq(HeroBody.apply(character, "NoSuchHero"), false)
		t.eq(#character:GetChildren(), before)
	end)

	t.test("apply clones every Body_ mesh into the character and welds it to the root", function()
		importHero(
			"BodyTestA",
			names,
			{ Body_Suit = true, Body_Armor = true, Body_Accent = true, Body_Energy = true, Body_Visor = true }
		)
		local character = makeCharacter()
		t.eq(HeroBody.isAvailable("BodyTestA"), true)
		t.eq(HeroBody.apply(character, "BodyTestA"), true)
		local root = character:FindFirstChild("HumanoidRootPart")
		for _, name in names do
			local mesh = character:FindFirstChild(name)
			t.ok(mesh ~= nil, `{name} is a direct child of the character`)
			t.eq(mesh.Parent, character)
			t.eq(mesh.Massless, true)
			t.eq(mesh.CanCollide, false)
			t.eq(mesh.CanQuery, false)
			t.eq(mesh.CanTouch, false)
			t.eq(mesh.Anchored, false)
			t.near(mesh.CFrame.Position.X, 10, 1e-4)
			t.near(mesh.CFrame.Position.Y, 20, 1e-4)
			t.near(mesh.CFrame.Position.Z, 30, 1e-4)
			local weld = mesh:FindFirstChildOfClass("WeldConstraint")
			t.ok(weld ~= nil, `{name} has a weld`)
			t.eq(weld.Part0, root)
			t.eq(weld.Part1, mesh)
			t.eq(bonesIn(mesh), 1, `{name} keeps its Bone`)
		end
		t.eq(character:FindFirstChild("Model"), nil, "no sub-Model")
		t.eq(HeroBody.isWorn(character, "BodyTestA"), true)
	end)

	t.test("the source model in DriftlineAssets is not modified", function()
		local source = charactersFolder():FindFirstChild("BodyTestA")
		t.eq(#source:GetChildren(), #names)
		t.eq(source:FindFirstChild("Body_Suit").Parent, source)
	end)

	t.test("Bones present in one mesh only are copied into the others", function()
		importHero("BodyTestB", names, { Body_Suit = true })
		local character = makeCharacter()
		t.eq(HeroBody.apply(character, "BodyTestB"), true)
		for _, name in names do
			t.eq(bonesIn(character:FindFirstChild(name)), 1, `{name} got a Bone`)
		end
	end)

	t.test("a body without any Bone warns and still applies", function()
		importHero("BodyTestC", { "Body_Suit" }, {})
		local character = makeCharacter()
		t.eq(HeroBody.apply(character, "BodyTestC"), true)
	end)

	t.test("remove deletes only the body meshes", function()
		local character = makeCharacter()
		local count = #character:GetChildren()
		HeroBody.apply(character, "BodyTestA")
		t.eq(#character:GetChildren(), count + #names)
		HeroBody.remove(character)
		t.eq(#character:GetChildren(), count)
		t.eq(HeroBody.isWorn(character), false)
		HeroBody.remove(character) -- twice is fine
	end)

	t.test("apply twice does not duplicate meshes", function()
		local character = makeCharacter()
		local count = #character:GetChildren()
		HeroBody.apply(character, "BodyTestA")
		HeroBody.apply(character, "BodyTestA")
		t.eq(#character:GetChildren(), count + #names)
	end)

	t.test("meshes without a SurfaceAppearance get the hero look colour", function()
		local character = makeCharacter()
		HeroBody.apply(character, "Kestrel")
		t.eq(HeroBody.isWorn(character), false, "Kestrel is not imported in tests")
		importHero("Kestrel", { "Body_Accent", "Body_Visor" }, { Body_Accent = true })
		HeroBody.apply(character, "Kestrel")
		local gold = HeroVisuals.byId.Kestrel.looks.Accent.Color
		local accent = character:FindFirstChild("Body_Accent")
		t.near(accent.Color.R, gold.R, 1e-3)
		t.near(accent.Color.G, gold.G, 1e-3)
		charactersFolder():FindFirstChild("Kestrel"):Destroy()
	end)

	t.test("HeroArmor uses the skinned body, hides the blocks, leaves sizes alone", function()
		importHero("BodyTestD", names, { Body_Suit = true })
		local character = makeCharacter()
		local sizes = {}
		for _, child in character:GetChildren() do
			sizes[child.Name] = child.Size
		end
		t.eq(HeroArmor.apply(character, "BodyTestD"), true)
		local folder = character:FindFirstChild(HeroArmor.FolderName)
		t.ok(folder ~= nil, "armor marker exists")
		t.eq(folder:GetAttribute("Hero"), "BodyTestD")
		t.eq(folder:GetAttribute("Skinned"), true)
		t.eq(character:FindFirstChild("Body_Suit").Parent, character)
		t.eq(character:FindFirstChild("UpperTorso").Transparency, 1)
		for name, size in sizes do
			t.eq(character:FindFirstChild(name).Size, size, `{name} size unchanged`)
		end
		HeroArmor.remove(character)
		t.eq(character:FindFirstChild("Body_Suit"), nil)
		t.eq(character:FindFirstChild(HeroArmor.FolderName), nil)
		t.eq(character:FindFirstChild("UpperTorso").Transparency, 0)
	end)

	t.test("HeroArmor falls back to the rigid meshes when no Body_ mesh exists", function()
		local character = makeCharacter()
		t.eq(HeroArmor.apply(character, "NoSuchHero"), false)
		t.eq(HeroBody.isWorn(character), false)
	end)

	for _, name in { "BodyTestA", "BodyTestB", "BodyTestC", "BodyTestD" } do
		local model = charactersFolder():FindFirstChild(name)
		if model then
			model:Destroy()
		end
	end
end
