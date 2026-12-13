-- Client decoration follows the lifetime of the authoritative shelf slot.
local Storage = game:GetService("ReplicatedStorage")
local Run = game:GetService("RunService")
local Collection = game:GetService("CollectionService")
local Catalog = require(Storage.Shared.Loot.ItemCatalog)
local Config = require(Storage.Shared.Gunplay.GunplayConfig)
local Imported = require(script.Parent.Parent.Gunplay.ImportedViewmodel)
local Finishes = require(script.Parent.Parent.Gunplay.YardCollection)
local Art = require(script.Parent.Parent.Rendering.LocalArt)
local FieldStore = {}
local types = { Heal = "Medic", Shield = "Flux", Armor = "ShellVest", Backpack = "Porter" }
local scales = { Cell = 0.70, Patch = 0.71 }
local function passive(obj)
	obj.Anchored = true
	obj.CanCollide = false
	obj.CanQuery = false
	obj.CanTouch = false
	obj.CastShadow = true
end
local function display(id, finished)
	local built = Imported.build(id, Config.Weapons[id])
	if not built then
		return nil
	end
	local model = built.model
	if finished then
		built.pendingFinish = id
		if not Finishes.install(built) then
			model:Destroy()
			return nil
		end
	end
	for i, p in built.parts do
		local look = built.looks[i]
		if
			string.find(built.groups[i], "Arm")
			or (built.groups[i] == "Pump" and (look == "Armor" or look == "Sleeve" or look == "Glove"))
			or p.Transparency == 1
		then
			p:Destroy()
		else
			passive(p)
			p.CFrame = built.offsets[i]
		end
	end
	local box, size = model:GetBoundingBox()
	model.WorldPivot = box
	model:ScaleTo(math.min(1, 3.55 / size.Z))
	return model
end
local function bin()
	local m = Instance.new("Model")
	for i, v in
		{
			{ 1.55, 0.95, 0, Color3.fromRGB(66, 72, 65) },
			{ 1.63, 0.18, 0.49, Color3.fromRGB(32, 36, 33) },
			{ 0.28, 1.08, 0.04, Color3.fromRGB(178, 157, 107) },
		}
	do
		local p = Instance.new("Part")
		passive(p)
		p.Size = Vector3.new(v[1], v[2], if i == 3 then 1.15 else 1.1)
		p.CFrame = CFrame.new(0, v[3], 0)
		p.Material = Enum.Material.Metal
		p.Color = v[4]
		p.Parent = m
	end
	m.WorldPivot = CFrame.identity
	return m
end
function FieldStore.start(active)
	local templates = {}
	local function build()
		templates.Ammo = bin()
		for _, id in Catalog.idsOfKind("Weapon") do
			if Config.Weapons[id] then
				templates[id] = display(id)
			end
		end
		if not Run:IsStudio() then
			return
		end
		local yard = assert(workspace:WaitForChild("DriftlineProvingYard", 10), "Range missing")
		local source = assert(yard:WaitForChild("Art", 10), "No packaged range meshes")
		local benchmark = assert(workspace:WaitForChild("AAA_VisualBenchmark", 10), "No benchmark")
		local maps = assert(benchmark:WaitForChild("LockData", 10), "Missing trim maps")
		local appearance = Art(maps).material()
		local library = Art(source)
		for _, name in { "Medic", "Flux", "ShellVest", "Porter" } do
			local obj = library.template(name)
			appearance:Clone().Parent = obj
			templates[name] = obj
		end
	end
	local function attach(p)
		local id = p:GetAttribute("ItemId")
		local def = Catalog.Items[id]
		if not def then
			return
		end
		local template = templates[id] or templates[types[def.Kind] or def.Kind]
		if not template then
			return
		end
		local art = template:Clone()
		art.Name = "Display"
		local facing = CFrame.Angles(0, math.pi, 0)
		if art:IsA("Model") then
			local _, size = art:GetBoundingBox()
			art:PivotTo(p.CFrame * CFrame.new(0, size.Y / 2 - 0.88, 0) * CFrame.Angles(0, math.pi / 2, 0))
		else
			art.Size *= scales[id] or 1
			local offset = if def.UseTime then art.Size.Y / 2 - 0.88 else 0
			art.CFrame = p.CFrame * CFrame.new(0, offset, 0) * facing
		end
		art.Parent = p
		p.LocalTransparencyModifier = 1
	end
	task.spawn(function()
		repeat
			task.wait(0.25)
		until active()
		local ok, err = pcall(build)
		if not ok then
			warn("[FieldStore]", err)
		end
		local function refresh(obj)
			if
				obj:IsA("BasePart")
				and obj:GetAttribute("RangeDisplay")
				and not obj:FindFirstChild("Display")
			then
				attach(obj)
			end
		end
		Collection:GetInstanceAddedSignal("DriftlineLoot"):Connect(function(obj)
			task.defer(function()
				if not obj.Parent then
					return
				end
				if not obj:GetAttribute("RangeDisplay") then
					obj:GetAttributeChangedSignal("RangeDisplay"):Once(function()
						refresh(obj)
					end)
				end
				refresh(obj)
			end)
		end)
		for _, obj in Collection:GetTagged("DriftlineLoot") do
			refresh(obj)
		end
		for _, id in Catalog.idsOfKind("Weapon") do
			if not templates[id] then
				continue
			end
			Finishes.shelf(id, function()
				local upgraded = display(id, true)
				if not upgraded then
					return
				end
				templates[id]:Destroy()
				templates[id] = upgraded
				for _, obj in Collection:GetTagged("DriftlineLoot") do
					if
						obj:IsA("BasePart")
						and obj:GetAttribute("RangeDisplay")
						and obj:GetAttribute("ItemId") == id
					then
						local old = obj:FindFirstChild("Display")
						attach(obj)
						if old then
							old:Destroy()
						end
					end
				end
			end)
		end
	end)
end
return FieldStore
