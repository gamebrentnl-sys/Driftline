-- Local presentation only. The existing surface maps remain the source of detail.
local materials = game:GetService("MaterialService")
local Finish = {}
local rgb = Color3.fromRGB
local suit = {
	Glove = { rgb(94, 88, 82), Enum.Material.Fabric, "TechFabric" },
	Sleeve = { rgb(71, 87, 105), Enum.Material.Fabric, "TechFabric" },
	Armor = { rgb(147, 153, 152), Enum.Material.Metal, "BrushedAluminum" },
	Rubber = { rgb(54, 53, 55), Enum.Material.Plastic, "Rubber" },
	Accent = { rgb(233, 137, 52), Enum.Material.Plastic, "TacticalPolymer" },
	Trim = { rgb(56, 61, 68), Enum.Material.Metal, "RawSteel" },
	Energy = { rgb(104, 207, 220), Enum.Material.Neon },
}
local liveries = {
	Kestrel = { rgb(222, 230, 238), rgb(255, 166, 112), rgb(116, 214, 230) },
	Wisp = { rgb(194, 238, 230), rgb(186, 233, 222), rgb(138, 243, 211) },
	Breaker = { rgb(241, 203, 169), rgb(255, 187, 127), rgb(255, 173, 99) },
}

function Finish.apply(built, id)
	local paint = liveries[id]
	if not paint or not built.imported then
		return
	end
	built.yard = true
	built.glowBase = paint[3]
	for i, part in built.parts do
		local look = built.looks[i]
		local map = part:FindFirstChildOfClass("SurfaceAppearance")
		if part:GetAttribute("HeroArm") then
			local layer = suit[look]
			if layer and not map and built.heroArms == "Kestrel" then
				part.Color = layer[1]
				part.Material = layer[2]
				local variant = layer[3] and materials:FindFirstChild("Driftline_" .. layer[3])
				if variant and variant:IsA("MaterialVariant") and variant.BaseMaterial == layer[2] then
					part.MaterialVariant = variant.Name
				end
			end
		elseif map and (look == "Body" or look == "Accent") then
			map.Color = if look == "Body" then paint[1] else paint[2]
		end
		if part.Name == "Gun_Body" then
			-- Short, shadowless bounce for the dark indoor bays. It inherits visibility.
			local socket = Instance.new("Attachment")
			socket.Name = "YardBounce"
			socket.Parent = part
			local lamp = Instance.new("PointLight")
			lamp.Shadows = false
			lamp.Color = rgb(255, 239, 218)
			lamp.Parent = socket
			built.bounce = { socket = socket, lamp = lamp, index = i }
		end
	end
end

function Finish.scale(built, scale, mapped, pivot)
	local bounce = built.bounce
	if bounce then
		local position = pivot + (Vector3.new(-0.74, 0.48, -0.46) - pivot) * scale
		bounce.socket.Position = mapped[bounce.index]:PointToObjectSpace(position)
		bounce.lamp.Range = 2.45 * scale
		bounce.lamp.Brightness = 0.72
	end
end

function Finish.display(built, gui, label)
	gui.SizingMode = Enum.SurfaceGuiSizingMode.FixedSize
	gui.CanvasSize = Vector2.new(192, 84)
	gui.Brightness = 1.12
	label.Font = Enum.Font.RobotoMono
	label.Size = UDim2.fromOffset(118, 72)
	label.Position = UDim2.fromOffset(3, 0)
	local bars = {}
	for i = 1, 8 do
		local segment = Instance.new("Frame")
		segment.BorderSizePixel = 0
		segment.Size = UDim2.fromOffset(19, 6)
		segment.Position = UDim2.fromOffset(8 + (i - 1) * 22, 74)
		segment.Parent = gui
		bars[i] = segment
	end
	local code = label:Clone()
	code.Text = "DL"
	code.TextColor3 = built.glowBase
	code.Size = UDim2.fromOffset(51, 32)
	code.Position = UDim2.fromOffset(128, 5)
	code.Parent = gui
	local total = code:Clone()
	total.Position = UDim2.fromOffset(128, 36)
	total.Parent = gui
	built.dial = { bars = bars, total = total }
end

function Finish.refresh(dial, fraction, size, tint)
	dial.total.Text = if size then string.format("%02d", size) else "--"
	dial.total.TextColor3 = rgb(167, 180, 193)
	for i, bar in dial.bars do
		bar.BackgroundColor3 = if i <= math.ceil(fraction * 8) then tint else rgb(40, 54, 65)
	end
end
return Finish
