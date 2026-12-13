--[[
	KitModels

	Builds the greybox models for ability objects. The server builds the real
	ones; the casting client builds the same shape as a see-through predicted
	copy, so what you see the instant you press the key matches what appears a
	moment later. Real art replaces these later; keep the part names.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local MaterialLibrary = require(ReplicatedStorage.Shared.Graphics.MaterialLibrary)

local KitModels = {}

-- Finished-look palette (the legend color is the accent on top).
local SHELL = Color3.fromRGB(46, 50, 62)
local SHELL_LIGHT = Color3.fromRGB(150, 158, 174)
local HAZARD = Color3.fromRGB(255, 196, 30)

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

--[[
	Visual-only detail: no collision, no queries (bullets and the
	deployable hit check never see it), no touch, no shadow. Every detail
	stays inside the bounding box of the functional parts, because the
	server's deployable hit check uses the model's bounding box.
]]
local function detail(
	parent: Instance,
	name: string,
	size: Vector3,
	cframe: CFrame,
	color: Color3,
	material: Enum.Material?
): Part
	local p = part(parent, name, size, cframe, color)
	p.CanCollide = false
	p.CanQuery = false
	p.CanTouch = false
	p.CastShadow = false
	if material then
		p.Material = material
	end
	return p
end

local function glowLight(parent: BasePart, color: Color3, range: number, brightness: number)
	local light = Instance.new("PointLight")
	light.Color = color
	light.Range = range
	light.Brightness = brightness
	light.Shadows = false
	light.Parent = parent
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

	-- Finished look (visual only, inside the pylons' and bar's box).
	for _, p in model:GetChildren() do
		if p:IsA("BasePart") and (p.Name == "Pylon" or p.Name == "Bar") then
			p.Color = SHELL
			MaterialLibrary.apply(p, "PaintedPanelDark", Enum.Material.Metal)
		end
	end
	for _, side in { -1, 1 } do
		local x = side * width / 2
		-- Emitter strip and hazard plate on the inner face (the outer faces
		-- are the bounding box, so nothing may stick out there), cap light.
		detail(
			model,
			"Emitter",
			Vector3.new(0.05, height - 2.5, 0.5),
			base * CFrame.new(x - side * 0.625, height / 2 + 0.5, 0),
			color,
			Enum.Material.Neon
		)
		detail(
			model,
			"Hazard",
			Vector3.new(0.05, 1.2, 1.0),
			base * CFrame.new(x - side * 0.625, 0.9, 0),
			HAZARD
		)
		local cap = detail(
			model,
			"Cap",
			Vector3.new(0.6, 0.3, 0.6),
			base * CFrame.new(x, height + 0.25, 0),
			color,
			Enum.Material.Neon
		)
		glowLight(cap, color, 10, 0.8)
	end
	-- Thin bright frame around the field.
	detail(
		model,
		"FieldEdge",
		Vector3.new(width - 1.2, 0.12, 0.34),
		base * CFrame.new(0, height - 0.5, 0),
		color,
		Enum.Material.Neon
	)
	detail(
		model,
		"FieldEdge",
		Vector3.new(width - 1.2, 0.12, 0.34),
		base * CFrame.new(0, 0.3, 0),
		color,
		Enum.Material.Neon
	)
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

	-- Finished look (visual only, inside the light cap's 0.9 footprint).
	body.Color = SHELL
	MaterialLibrary.apply(body, "PaintedPanelDark", Enum.Material.Metal)
	for k = 0, 2 do
		local angle = k * math.pi * 2 / 3
		detail(
			model,
			"Fin",
			Vector3.new(0.08, math.min(0.9, length * 0.4), 0.38),
			cframe * CFrame.Angles(0, angle, 0) * CFrame.new(0, math.min(0.9, length * 0.4) / 2, 0.24),
			SHELL_LIGHT,
			Enum.Material.Metal
		)
	end
	detail(
		model,
		"Collar",
		Vector3.new(0.74, 0.2, 0.74),
		cframe * CFrame.new(0, length * 0.55, 0),
		SHELL_LIGHT,
		Enum.Material.Metal
	)
	detail(
		model,
		"Band",
		Vector3.new(0.66, 0.12, 0.66),
		cframe * CFrame.new(0, length * 0.75, 0),
		color,
		Enum.Material.Neon
	)
	detail(model, "Hazard", Vector3.new(0.64, 0.16, 0.64), cframe * CFrame.new(0, length * 0.3, 0), HAZARD)
	glowLight(light, color, 8, 0.7)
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

	-- Finished look (visual only, within the trim's thickness + 0.1).
	slab.Color = SHELL_LIGHT
	MaterialLibrary.apply(slab, "FloorPlate", Enum.Material.DiamondPlate)
	local face = thickness / 2 + 0.025
	for _, side in { -1, 1 } do
		-- Vertical ribs, a base emitter bar and hazard stripes on both faces.
		local ribs = math.max(2, math.floor(width / 2.5))
		for i = 1, ribs - 1 do
			local x = -width / 2 + i * width / ribs
			detail(
				model,
				"Rib",
				Vector3.new(0.25, height - 1.4, 0.05),
				cframe * CFrame.new(x, height / 2 + 0.1, side * face),
				SHELL,
				Enum.Material.Metal
			)
		end
		detail(
			model,
			"Emitter",
			Vector3.new(width - 0.4, 0.25, 0.05),
			cframe * CFrame.new(0, 0.45, side * face),
			color,
			Enum.Material.Neon
		)
		detail(
			model,
			"Hazard",
			Vector3.new(width - 0.4, 0.3, 0.05),
			cframe * CFrame.new(0, 0.9, side * face),
			HAZARD
		)
	end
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
