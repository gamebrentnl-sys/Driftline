--[[
	KitModels

	Builds the greybox models for ability objects. The server builds the real
	ones; the casting client builds the same shape as a see-through predicted
	copy, so what you see the instant you press the key matches what appears a
	moment later. Real art replaces these later; keep the part names.
]]

local KitModels = {}

local function part(parent: Instance, name: string, size: Vector3, cframe: CFrame, color: Color3): Part
	local p = Instance.new("Part")
	p.Name = name
	p.Anchored = true
	p.Size = size
	p.CFrame = cframe
	p.Color = color
	p.Material = Enum.Material.SmoothPlastic
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	p.Parent = parent
	return p
end

-- Turns a model into a predicted "ghost": see-through and not solid.
function KitModels.ghostify(model: Model, transparency: number?)
	for _, descendant in model:GetDescendants() do
		if descendant:IsA("BasePart") then
			descendant.CanCollide = false
			descendant.CanQuery = false
			descendant.CanTouch = false
			descendant.Transparency = math.max(descendant.Transparency, transparency or 0.55)
		end
	end
end

-- Crosswind Gate: two pylons, a top bar, and an invisible trigger slab you pass through.
function KitModels.gate(cframe: CFrame, width: number, height: number, color: Color3): Model
	local model = Instance.new("Model")
	model.Name = "CrosswindGate"
	local base = cframe
	for _, side in { -1, 1 } do
		part(
			model,
			"Pylon",
			Vector3.new(1.2, height, 1.2),
			base * CFrame.new(side * width / 2, height / 2, 0),
			Color3.fromRGB(60, 62, 70)
		)
	end
	local bar = part(
		model,
		"Bar",
		Vector3.new(width + 1.2, 0.8, 1.2),
		base * CFrame.new(0, height, 0),
		Color3.fromRGB(60, 62, 70)
	)
	model.PrimaryPart = bar
	local field =
		part(model, "Field", Vector3.new(width, height, 0.3), base * CFrame.new(0, height / 2, 0), color)
	field.Material = Enum.Material.Neon
	field.Transparency = 0.8
	field.CanCollide = false
	field.CanQuery = true -- bullets can hit it, so it can be shot down
	field.CanTouch = false
	return model
end

-- A small thrown object (Sonar Dart / Anchor Post) sitting on a surface.
function KitModels.stake(
	name: string,
	position: Vector3,
	normal: Vector3,
	length: number,
	color: Color3
): Model
	local model = Instance.new("Model")
	model.Name = name
	local up = if normal.Magnitude > 0.5 then normal.Unit else Vector3.yAxis
	-- Rotate the part's Y axis onto the surface normal.
	local axis = Vector3.new(0, 1, 0):Cross(up)
	local rotation = if axis.Magnitude > 1e-4
		then CFrame.fromAxisAngle(axis.Unit, math.acos(math.clamp(up.Y, -1, 1)))
		elseif up.Y < 0 then CFrame.Angles(math.pi, 0, 0)
		else CFrame.identity
	local cframe = CFrame.new(position) * rotation
	local body = part(
		model,
		"Body",
		Vector3.new(0.6, length, 0.6),
		cframe * CFrame.new(0, length / 2, 0),
		Color3.fromRGB(50, 52, 58)
	)
	body.CanCollide = false
	model.PrimaryPart = body
	local light = part(model, "Light", Vector3.new(0.9, 0.5, 0.9), cframe * CFrame.new(0, length, 0), color)
	light.Material = Enum.Material.Neon
	light.CanCollide = false
	return model
end

-- Breakwall: one solid slab standing on the ground.
function KitModels.wall(
	cframe: CFrame,
	width: number,
	height: number,
	thickness: number,
	color: Color3
): Model
	local model = Instance.new("Model")
	model.Name = "Breakwall"
	local slab = part(
		model,
		"Slab",
		Vector3.new(width, height, thickness),
		cframe * CFrame.new(0, height / 2, 0),
		Color3.fromRGB(80, 84, 96)
	)
	slab.Material = Enum.Material.DiamondPlate
	model.PrimaryPart = slab
	local trim = part(
		model,
		"Trim",
		Vector3.new(width, 0.4, thickness + 0.1),
		cframe * CFrame.new(0, height - 0.2, 0),
		color
	)
	trim.Material = Enum.Material.Neon
	trim.CanCollide = false
	return model
end

-- A flat, see-through disc showing an area (Anchor Post field).
function KitModels.areaDisc(position: Vector3, radius: number, color: Color3): Part
	local disc = Instance.new("Part")
	disc.Name = "Area"
	disc.Shape = Enum.PartType.Cylinder
	disc.Anchored = true
	disc.CanCollide = false
	disc.CanQuery = false
	disc.CanTouch = false
	disc.Size = Vector3.new(0.2, radius * 2, radius * 2)
	disc.CFrame = CFrame.new(position + Vector3.new(0, 0.15, 0)) * CFrame.Angles(0, 0, math.rad(90))
	disc.Color = color
	disc.Material = Enum.Material.ForceField
	disc.Transparency = 0.2
	return disc
end

return KitModels
