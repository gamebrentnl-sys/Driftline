-- Client-only lobby deck. Camera and cast share the same offset from the hangar.
local layout = require(game:GetService("ReplicatedStorage").Shared.Frontend.HangarLayout)
local Art = require(script.Parent.Parent.Lobby.LobbyArt)
local review = require(game:GetService("ReplicatedStorage").Shared.Characters.KestrelStudy).enabled()
local Stage = { offset = if review then Vector3.zero else Vector3.new(0, 90, 0) }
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
	if review then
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
	local dawn = Color3.fromRGB(255, 154, 85)
	local cyan = Color3.fromRGB(82, 226, 223)
	part(
		"Surround",
		Vector3.new(140, 72, 0.1),
		CFrame.new(0, 2.4, -7.12),
		Color3.fromRGB(9, 17, 31),
		Enum.Material.SmoothPlastic
	)
	local wall =
		part("Horizon", Vector3.new(32, 16, 0.1), CFrame.new(0, 2.4, -7), dark, Enum.Material.SmoothPlastic)
	local panel = Instance.new("SurfaceGui")
	panel.Face = Enum.NormalId.Back
	panel.LightInfluence = 0
	panel.SizingMode = Enum.SurfaceGuiSizingMode.FixedSize
	panel.CanvasSize = Vector2.new(1024, 512)
	panel.Parent = wall
	local background = Instance.new("Frame")
	background.Size = UDim2.fromScale(1, 1)
	background.BorderSizePixel = 0
	background.BackgroundColor3 = Color3.fromRGB(10, 17, 31)
	background.Parent = panel
	local sky = Art.paint(background, false, 1)
	sky.AnchorPoint = Vector2.new(0.5, 0.5)
	sky.Position = UDim2.fromScale(0.5, 0.5)
	sky.Size = UDim2.fromOffset(1024, 512)
	local function disk(x, z, y, r, t, color, mat)
		local p = part(
			"Landing",
			Vector3.new(t, r * 2, r * 2),
			CFrame.new(x, y - t * 0.5, z) * CFrame.Angles(0, 0, math.pi / 2),
			color,
			mat
		)
		p.Shape = Enum.PartType.Cylinder
	end
	for key, p in layout.Points.LobbySlots do
		local center = key == "Centre"
		local r = if center then 2.45 else 1.48
		disk(p.X, p.Z, -0.13, r + 0.08, 0.45, dark, Enum.Material.Metal)
		disk(p.X, p.Z, -0.085, r, 0.05, if center then dawn else cyan, Enum.Material.Neon)
		disk(p.X, p.Z, -0.01, r - 0.055, 0.08, Color3.fromRGB(55, 69, 92), Enum.Material.Metal)
		disk(p.X, p.Z, -0.005, r * 0.83, 0.012, Color3.fromRGB(34, 45, 68), Enum.Material.Slate)
	end
	for _, config in
		{
			{ -4, 6, 5, Color3.fromRGB(255, 220, 181), 2.6 },
			{ 4, 5, 3, Color3.fromRGB(171, 219, 255), 1.75 },
			{
				1,
				4,
				-3,
				dawn,
				3,
			},
		}
	do
		local holder = part(
			"StudioLight",
			Vector3.one * 0.1,
			CFrame.new(config[1], config[2], config[3]),
			dark,
			Enum.Material.SmoothPlastic
		)
		holder.Transparency = 1
		local light = Instance.new("PointLight")
		light.Range = 13
		light.Brightness = config[5]
		light.Color = config[4]
		light.Parent = holder
	end
	scene.Parent = parent
	return scene
end
-- Keep the illustrated horizon outside the frustum edges during the entrance and on wide displays.
function Stage.fit(scene, camera)
	if review then
		return
	end
	local wall = scene.Horizon
	local pos = wall.CFrame:PointToObjectSpace(camera.CFrame.Position)
	local viewport = camera.ViewportSize
	local aspect = viewport.X / math.max(1, viewport.Y)
	local half = math.abs(pos.Z) * math.tan(math.rad(camera.FieldOfView) * 0.5)
	local width = math.max(32, math.ceil(half * 4.4), math.ceil(2.12 * (half * aspect + math.abs(pos.X))))
	if wall.Size.X ~= width then
		wall.Size = Vector3.new(width, width / 2, 0.1)
	end
end
return Stage
