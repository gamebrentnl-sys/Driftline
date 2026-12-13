--[[
	WeaponModels

	Placeholder first-person guns and arms built from blocks, so the prototype
	runs without any imported meshes. Each weapon describes its parts relative to
	the gun's root (at the trigger, -Z is forward, +Y is up) plus three points:
	  Aim     where your eye looks through the sights (lined up with the screen
	          center when aiming down sights)
	  Muzzle  where tracers and the muzzle flash start
	Parts named "Mag" and "Pump" are moved by reload and pump animations.

	If a Blender-made model has been imported into
	ReplicatedStorage.DriftlineAssets.Viewmodels (see ImportedViewmodel and
	docs/ASSET_IMPORT.md), that one is used instead of these blocks.

	Every part gets a group that decides how the animations move it:
	  Gun      moves with the gun
	  Mag      also follows the magazine during reloads
	  Pump     also follows the shotgun pump
	  LeftArm  the support hand; reaches for the mag during reloads
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local GunplayNet = require(ReplicatedStorage.Shared.Gunplay.GunplayNet)
local ImportedViewmodel = require(script.Parent.ImportedViewmodel)

local WeaponModels = {}

local SLEEVE = Color3.fromRGB(46, 52, 62)
local GLOVE = Color3.fromRGB(28, 30, 34)

type PartSpec = {
	name: string,
	size: Vector3,
	cframe: CFrame,
	color: string | Color3, -- "Body", "Accent", "Dark" or a color
	material: Enum.Material?,
}

local function p(
	name: string,
	size: Vector3,
	position: Vector3,
	color,
	rotation: Vector3?,
	material: Enum.Material?
): PartSpec
	local cf = CFrame.new(position)
	if rotation then
		cf *= CFrame.Angles(math.rad(rotation.X), math.rad(rotation.Y), math.rad(rotation.Z))
	end
	return { name = name, size = size, cframe = cf, color = color, material = material }
end

-- Arms: right hand on the grip, left hand at `leftHand`. Sleeves run back toward the camera.
local function arms(rightHand: Vector3, leftHand: Vector3, leftName: string?): { PartSpec }
	return {
		p("RightHand", Vector3.new(0.24, 0.3, 0.28), rightHand, GLOVE),
		p(
			"RightSleeve",
			Vector3.new(0.34, 0.34, 1.6),
			rightHand + Vector3.new(0.22, -0.28, 0.75),
			SLEEVE,
			Vector3.new(18, 12, 0)
		),
		p(leftName or "LeftHand", Vector3.new(0.26, 0.26, 0.3), leftHand, GLOVE),
		p(
			"LeftSleeve",
			Vector3.new(0.34, 0.34, 1.8),
			leftHand + Vector3.new(-0.42, -0.4, 0.75),
			SLEEVE,
			Vector3.new(22, -28, 0)
		),
	}
end

local SPECS = {}

-- Kestrel AR: long receiver, handguard, fixed stock, angled mag, aperture sights.
SPECS.Kestrel = {
	aim = Vector3.new(0, 0.39, 0),
	muzzle = Vector3.new(0, 0.05, -2.15),
	eject = Vector3.new(0.16, 0.08, -0.3),
	parts = {
		p("Receiver", Vector3.new(0.3, 0.38, 1.5), Vector3.new(0, 0, -0.3), "Body"),
		p("Handguard", Vector3.new(0.28, 0.3, 0.8), Vector3.new(0, 0.02, -1.35), "Dark"),
		p(
			"Barrel",
			Vector3.new(0.1, 0.1, 0.6),
			Vector3.new(0, 0.05, -1.85),
			"Dark",
			nil,
			Enum.Material.Metal
		),
		p("Stock", Vector3.new(0.22, 0.34, 0.75), Vector3.new(0, -0.05, 0.8), "Dark"),
		p("Grip", Vector3.new(0.18, 0.45, 0.22), Vector3.new(0, -0.36, 0.12), "Dark", Vector3.new(-15, 0, 0)),
		p("Mag", Vector3.new(0.2, 0.6, 0.3), Vector3.new(0, -0.46, -0.48), "Body", Vector3.new(12, 0, 0)),
		p("Rail", Vector3.new(0.12, 0.06, 1.0), Vector3.new(0, 0.22, -0.5), "Dark"),
		p("RearSight", Vector3.new(0.2, 0.13, 0.06), Vector3.new(0, 0.3, -0.05), "Accent"),
		p(
			"FrontPost",
			Vector3.new(0.035, 0.15, 0.04),
			Vector3.new(0, 0.315, -1.05),
			"Accent",
			nil,
			Enum.Material.Neon
		),
		p("Stripe", Vector3.new(0.31, 0.06, 0.5), Vector3.new(0, 0.08, -0.55), "Accent"),
	},
	leftHand = Vector3.new(0, -0.18, -1.25),
}

-- Wisp SMG: compact body, vertical mag, thin folding stock, small reflex sight.
SPECS.Wisp = {
	aim = Vector3.new(0, 0.33, -0.2),
	muzzle = Vector3.new(0, 0.04, -1.25),
	eject = Vector3.new(0.15, 0.08, -0.2),
	parts = {
		p("Receiver", Vector3.new(0.28, 0.34, 1.0), Vector3.new(0, 0, -0.25), "Body"),
		p(
			"Barrel",
			Vector3.new(0.09, 0.09, 0.45),
			Vector3.new(0, 0.04, -0.98),
			"Dark",
			nil,
			Enum.Material.Metal
		),
		p("Stock", Vector3.new(0.07, 0.07, 0.7), Vector3.new(0, 0.05, 0.55), "Dark"),
		p("StockPad", Vector3.new(0.16, 0.3, 0.06), Vector3.new(0, -0.02, 0.9), "Dark"),
		p("Grip", Vector3.new(0.17, 0.42, 0.2), Vector3.new(0, -0.34, 0.1), "Dark", Vector3.new(-12, 0, 0)),
		p("Mag", Vector3.new(0.15, 0.62, 0.22), Vector3.new(0, -0.47, -0.4), "Dark"),
		p("SightBase", Vector3.new(0.2, 0.06, 0.3), Vector3.new(0, 0.2, -0.2), "Dark"),
		p("SightFrameL", Vector3.new(0.03, 0.2, 0.05), Vector3.new(-0.12, 0.31, -0.32), "Dark"),
		p("SightFrameR", Vector3.new(0.03, 0.2, 0.05), Vector3.new(0.12, 0.31, -0.32), "Dark"),
		p("SightFrameTop", Vector3.new(0.27, 0.03, 0.05), Vector3.new(0, 0.42, -0.32), "Dark"),
		p(
			"SightDot",
			Vector3.new(0.025, 0.025, 0.01),
			Vector3.new(0, 0.33, -0.33),
			"Accent",
			nil,
			Enum.Material.Neon
		),
		p("Stripe", Vector3.new(0.29, 0.05, 0.4), Vector3.new(0, 0.1, -0.5), "Accent"),
	},
	leftHand = Vector3.new(0, -0.28, -0.75),
}

-- Breaker SG: heavy receiver, thick barrel, pump under the barrel, bead sight.
SPECS.Breaker = {
	aim = Vector3.new(0, 0.27, 0),
	muzzle = Vector3.new(0, 0.08, -2.1),
	eject = Vector3.new(0.17, 0.05, -0.25),
	parts = {
		p("Receiver", Vector3.new(0.32, 0.4, 1.2), Vector3.new(0, 0, -0.2), "Body"),
		p(
			"Barrel",
			Vector3.new(0.15, 0.15, 1.3),
			Vector3.new(0, 0.08, -1.42),
			"Dark",
			nil,
			Enum.Material.Metal
		),
		p("Tube", Vector3.new(0.13, 0.13, 1.1), Vector3.new(0, -0.1, -1.3), "Dark", nil, Enum.Material.Metal),
		p("Pump", Vector3.new(0.22, 0.22, 0.6), Vector3.new(0, -0.1, -1.15), "Accent"),
		p("Stock", Vector3.new(0.26, 0.42, 0.85), Vector3.new(0, -0.08, 0.8), "Body"),
		p("Grip", Vector3.new(0.18, 0.42, 0.22), Vector3.new(0, -0.36, 0.15), "Dark", Vector3.new(-18, 0, 0)),
		p("Mag", Vector3.new(0.18, 0.12, 0.4), Vector3.new(0, -0.24, -0.35), "Dark"),
		p("RearNotch", Vector3.new(0.18, 0.08, 0.06), Vector3.new(0, 0.22, -0.05), "Dark"),
		p(
			"Bead",
			Vector3.new(0.05, 0.05, 0.05),
			Vector3.new(0, 0.255, -2.0),
			"Accent",
			nil,
			Enum.Material.Neon
		),
	},
	leftHand = Vector3.new(0, -0.24, -1.15),
	leftHandName = "PumpHand", -- the left hand rides the pump
}

export type BuiltModel = {
	model: Model,
	parts: { BasePart },
	offsets: { CFrame },
	groups: { string },
	byName: { [string]: number },
	aim: Vector3,
	muzzle: Vector3,
	eject: Vector3?, -- where spent casings come out
	magGrab: Vector3?, -- where the left hand grabs the mag
	leftHand: Vector3?, -- left hand's rest point
	imported: boolean?,
}

local GROUP_BY_NAME = {
	Mag = "Mag",
	Pump = "Pump",
	PumpHand = "Pump",
	LeftHand = "LeftArm",
	LeftSleeve = "LeftArm",
}

-- Builds the viewmodel for a weapon. Parts are anchored and moved every frame.
function WeaponModels.build(weaponId: string, weapon): BuiltModel
	local imported = ImportedViewmodel.build(weaponId, weapon)
	if imported then
		return imported
	end

	local spec = SPECS[weaponId] or SPECS.Kestrel
	local model = Instance.new("Model")
	model.Name = "Viewmodel_" .. weaponId

	local specs = table.clone(spec.parts)
	local rightHand = Vector3.new(0, -0.34, 0.16)
	for _, armSpec in arms(rightHand, spec.leftHand, spec.leftHandName) do
		table.insert(specs, armSpec)
	end

	local built: BuiltModel = {
		model = model,
		parts = {},
		offsets = {},
		groups = {},
		byName = {},
		aim = spec.aim,
		muzzle = spec.muzzle,
		eject = spec.eject,
		magGrab = nil,
		leftHand = if spec.leftHandName then nil else spec.leftHand,
	}
	for _, partSpec in specs do
		local part = Instance.new("Part")
		part.Name = partSpec.name
		part.Size = partSpec.size
		part.Anchored = true
		part.CanCollide = false
		part.CanQuery = false
		part.CanTouch = false
		part.CastShadow = false
		part.CollisionGroup = GunplayNet.CollisionGroups.Effects
		part.Material = partSpec.material or Enum.Material.SmoothPlastic
		part.TopSurface = Enum.SurfaceType.Smooth
		part.BottomSurface = Enum.SurfaceType.Smooth
		local color = partSpec.color
		if color == "Body" then
			part.Color = weapon.Color
		elseif color == "Accent" then
			part.Color = weapon.AccentColor
		elseif color == "Dark" then
			part.Color = Color3.fromRGB(32, 34, 38)
		else
			part.Color = color :: Color3
		end
		part.Parent = model
		table.insert(built.parts, part)
		table.insert(built.offsets, partSpec.cframe)
		local group = GROUP_BY_NAME[partSpec.name] or "Gun"
		if spec.leftHandName and partSpec.name == "LeftSleeve" then
			group = "Gun" -- shotgun: the left hand rides the pump, the sleeve stays put
		end
		table.insert(built.groups, group)
		built.byName[partSpec.name] = #built.parts
		if partSpec.name == "Mag" then
			-- Grab the mag a little below its center.
			built.magGrab = (partSpec.cframe * CFrame.new(0, -0.12, 0)).Position
		end
	end
	return built
end

return WeaponModels
