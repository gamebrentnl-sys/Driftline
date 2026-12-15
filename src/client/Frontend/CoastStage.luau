-- Client-only lobby deck. Camera and cast share the same offset from the hangar.
local layout = require(game:GetService("ReplicatedStorage").Shared.Frontend.HangarLayout)
local Stage = { offset = Vector3.zero }
function Stage.new(parent)
	local scene = Instance.new("Folder")
	scene.Name = "CoastDeck"
	local function part(name, size, cf, color, material)
		local p = Instance.new("Part")
		p.Name = name
		p.Anchored = true
		p.CanCollide = false
		p.CanTouch = false
		p.CanQuery = false
		p.CastShadow = false
		p.Size = size
		p.Color = color
		p.Material = material
		p.CFrame = layout.worldCFrame(cf) + Stage.offset
		p.Parent = scene
		return p
	end
	local dark = Color3.fromRGB(24, 33, 56)
	do
		local hangar = workspace:FindFirstChild(layout.FolderName)
		local restore = {}
		if hangar then
			for _, name in { "HeroStage", layout.LobbyRigName } do
				local group = hangar:FindFirstChild(name)
				if group then
					for _, obj in group:GetDescendants() do
						if obj:IsA("BasePart") then
							restore[obj] = obj.LocalTransparencyModifier
							obj.LocalTransparencyModifier = 1
						end
					end
				end
			end
		end
		scene.Destroying:Connect(function()
			for item, old in restore do
				if item.Parent then
					item.LocalTransparencyModifier = old
				end
			end
		end)
		local steel = Color3.fromRGB(76, 84, 93)
		local trim = Color3.fromRGB(154, 125, 75)
		part("Apron", Vector3.new(32, 1, 25), CFrame.new(0, -0.6, 2), dark, Enum.Material.Metal)
		for col = -3, 3 do
			for row = -2, 2 do
				part(
					"ServicePanel",
					Vector3.new(4.53, 0.1, 4.96),
					CFrame.new(col * 4.57, -0.05, 2 + row * 5),
					steel,
					Enum.Material.Metal
				)
			end
		end
		for _, side in { -1, 1 } do
			part(
				"Track",
				Vector3.new(0.42, 0.03, 25),
				CFrame.new(6.84 * side, 0.005, 2),
				dark,
				Enum.Material.DiamondPlate
			)
			part(
				"Edge",
				Vector3.new(0.052, 0.015, 25),
				CFrame.new(6.52 * side, 0.008, 2),
				trim,
				Enum.Material.Metal
			)
			for i = -2, 2 do
				part(
					"Guide",
					Vector3.new(0.043, 0.024, 1.1),
					CFrame.new(6.84 * side, 0.022, 2 + i * 5),
					Color3.fromRGB(190, 178, 142),
					Enum.Material.Neon
				)
			end
		end
		scene.Parent = parent
		return scene
	end
end
return Stage
