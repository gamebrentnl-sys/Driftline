--[[
	CalibrationRoom (server)

	A neutral grey room for calibrating the renderer before any more art is
	judged (docs/benchmark/CALIBRATION.md). It holds:

	- the material board CalibrationBoard (assets/models/calibration, import
	  step K2): seven PBR families on spheres + chamfered panels, each on an
	  18 % grey pedestal;
	- reference cards: white (sRGB 243), 18 % grey (118) and black (52),
	  matte, so exposure can be read straight from a screenshot;
	- a Glass sphere and three Neon spheres at three emissive levels;
	- three WallHero modules on the +X wall (hero asset 1, import step K3);
	- one shadowed key light and one soft fill, both neutral white.

	The "Calibration" lighting zone turns bloom, colour correction and haze
	off, so this room shows the renderer itself. If the board is not imported
	yet, the pedestals and cards still build (and a warning says so).
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local LightingZones = require(ReplicatedStorage.Shared.Graphics.LightingZones)
local KitLibrary = require(script.Parent.KitLibrary)

local CalibrationRoom = {}

CalibrationRoom.ModelName = "AAA_Calibration"
CalibrationRoom.Origin = CFrame.new(-4000, 300, -1300)
-- Where a player arrives (room space): in front of the board, eye level.
CalibrationRoom.Arrival = Vector3.new(0, 3, -16)

local W, H, D = 44, 18, 40 -- inner room size (x, y, z), board along x at z = 0
local SPACING = 4.5
local FAMILIES = 7

local function part(
	parent: Instance,
	name: string,
	size: Vector3,
	cframe: CFrame,
	color: Color3,
	material: Enum.Material?
): Part
	local p = Instance.new("Part")
	p.Name = name
	p.Anchored = true
	p.Size = size
	p.CFrame = cframe
	p.Color = color
	p.Material = material or Enum.Material.SmoothPlastic
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	p.Parent = parent
	return p
end

local function grey(v: number): Color3
	return Color3.fromRGB(v, v, v)
end

function CalibrationRoom.build(parent: Instance, origin: CFrame?): Model
	local at = origin or CalibrationRoom.Origin
	local model = Instance.new("Model")
	model.Name = CalibrationRoom.ModelName
	model.ModelStreamingMode = Enum.ModelStreamingMode.Persistent
	model:SetAttribute("CalibrationOrigin", at)

	-- Shell: thick opaque slabs so Future lighting treats the room as indoors.
	local shell = Instance.new("Folder")
	shell.Name = "Shell"
	shell.Parent = model
	local wallGrey, floorGrey = grey(96), grey(70)
	part(shell, "Floor", Vector3.new(W + 4, 2, D + 4), at * CFrame.new(0, -1, 0), floorGrey)
	part(shell, "Ceiling", Vector3.new(W + 4, 2, D + 4), at * CFrame.new(0, H + 1, 0), grey(40))
	part(shell, "WallBack", Vector3.new(W + 4, H, 2), at * CFrame.new(0, H / 2, D / 2 + 1), wallGrey)
	part(shell, "WallFront", Vector3.new(W + 4, H, 2), at * CFrame.new(0, H / 2, -D / 2 - 1), wallGrey)
	part(shell, "WallLeft", Vector3.new(2, H, D + 4), at * CFrame.new(-W / 2 - 1, H / 2, 0), wallGrey)
	part(shell, "WallRight", Vector3.new(2, H, D + 4), at * CFrame.new(W / 2 + 1, H / 2, 0), wallGrey)

	-- Pedestals (18 % grey) under the board's spheres.
	local props = Instance.new("Folder")
	props.Name = "Props"
	props.Parent = model
	for i = 1, FAMILIES do
		local x = -((i - 1) - (FAMILIES - 1) / 2) * SPACING
		part(props, "Pedestal", Vector3.new(2, 3, 2), at * CFrame.new(x, 1.5, 0), grey(118))
	end

	-- Reference cards, standing on the floor in front-left of the board.
	local cards = { { "CardWhite", 243 }, { "CardGrey18", 118 }, { "CardBlack", 52 } }
	for i, c in cards do
		part(props, c[1], Vector3.new(2.4, 3.2, 0.2), at * CFrame.new(-15 + (i - 1) * 3, 1.6, -7), grey(c[2]))
	end

	-- Glass and emissive controls, front-right.
	local glass = part(
		props,
		"GlassSphere",
		Vector3.new(2.4, 2.4, 2.4),
		at * CFrame.new(8, 1.2, -7),
		Color3.fromRGB(200, 215, 225),
		Enum.Material.Glass
	)
	glass.Shape = Enum.PartType.Ball
	glass.Transparency = 0.5
	for i, v in { 60, 120, 200 } do
		local neon = part(
			props,
			`Emissive_{v}`,
			Vector3.new(1.6, 1.6, 1.6),
			at * CFrame.new(11 + (i - 1) * 2.4, 0.8, -7),
			Color3.fromRGB(math.floor(v * 0.5), math.floor(v * 0.85), v),
			Enum.Material.Neon
		)
		neon.Shape = Enum.PartType.Ball
		neon.CastShadow = false
	end

	-- Material board (imported FBX). Its origin is the floor under the middle family.
	local board = KitLibrary.place("CalibrationBoard", model, at, nil)
	if not board then
		warn(
			"[Benchmark] CalibrationBoard is not imported (ASSET_IMPORT step K2): the room has cards and pedestals only."
		)
	end

	-- Hero asset 1 (docs/benchmark/HERO_ASSETS.md): three WallHero modules
	-- (8 studs wide each) on the +X wall (left of the board as seen from
	-- the arrival point), facing into the room, so the
	-- wall can be judged under the same neutral light as the material board.
	for _, z in { -8, 0, 8 } do
		local wall = KitLibrary.place(
			"WallHero",
			model,
			at * CFrame.lookAt(Vector3.new(W / 2, 0, z), Vector3.new(0, 0, z)),
			nil
		)
		if not wall then
			warn("[Benchmark] WallHero is not imported (ASSET_IMPORT step K3).")
			break
		end
	end

	-- Lights: a neutral key (shadowed spot, high front-left) and a soft fill.
	local lights = Instance.new("Folder")
	lights.Name = "Lights"
	lights.Parent = model
	local function anchorAt(name: string, cf: CFrame): Part
		local a = part(lights, name, Vector3.new(0.4, 0.4, 0.4), cf, grey(0))
		a.Transparency = 1
		a.CanCollide = false
		a.CanQuery = false
		a.CanTouch = false
		a.CastShadow = false
		return a
	end
	local keyPos = at * Vector3.new(-12, 15, -16)
	local key = Instance.new("SpotLight")
	key.Face = Enum.NormalId.Front
	key.Angle = 70
	key.Range = 40
	key.Brightness = 3
	key.Color = Color3.fromRGB(255, 250, 244)
	key.Shadows = true
	key.Parent = anchorAt("Key", CFrame.lookAt(keyPos, at * Vector3.new(0, 3, 0)))
	local fill = Instance.new("PointLight")
	fill.Range = 40
	fill.Brightness = 0.35
	fill.Color = Color3.fromRGB(240, 244, 255)
	fill.Shadows = false
	fill.Parent = anchorAt("Fill", at * CFrame.new(14, 8, -14))

	LightingZones.makeZone(
		model,
		"CalibrationZone",
		at * CFrame.new(0, H / 2, 0),
		Vector3.new(W, H, D),
		"Calibration"
	)
	model.Parent = parent
	return model
end

return CalibrationRoom
