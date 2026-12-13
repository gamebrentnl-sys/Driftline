--[[
	Hangar

	The main menu's operations hangar: a tall industrial hall with a hero
	platform in the middle, a weapon inspection plinth to the right, large
	status screens on the walls, a gantry crane overhead and a window wall that
	looks out over a research and defence facility on the coast below.

	Built once on the server from the sci-fi interior kit (Interior/SciFiKit),
	far from the playable world (see Shared.Frontend.HangarLayout). Nothing in
	here moves on the server: the client animates tagged parts only while the
	menu is open, so the hangar costs nothing during a match.

	Named parts the client looks for:
	  PlatformRing   neon ring around the hero platform (recoloured per legend)
	  KeyLight, FillLight, RimLight, RimLight2   hero presentation lights
	  WeaponKey, WeaponRim   weapon plinth lights
	  Screen_*       screen parts (tagged HangarLayout.ScreenTag)
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Brand = require(ReplicatedStorage.Shared.Brand.Brand)
local HangarLayout = require(ReplicatedStorage.Shared.Frontend.HangarLayout)
local LightingZones = require(ReplicatedStorage.Shared.Graphics.LightingZones)
local SciFiKit = require(script.Parent.Parent.Interior.SciFiKit)

local C = SciFiKit.Colors
local part = SciFiKit.part
local detail = SciFiKit.detail
local decor = SciFiKit.decor
local glow = SciFiKit.glow

local Hangar = {}

local W = HangarLayout.Width
local BACK = HangarLayout.Back
local FRONT = HangarLayout.Front
local H = HangarLayout.Height
local FLOOR = HangarLayout.Floor
local DEPTH = FRONT - BACK
local MID_Z = (FRONT + BACK) / 2

local function model(parent: Instance, name: string): Model
	local m = Instance.new("Model")
	m.Name = name
	m.Parent = parent
	return m
end

local function motion(instance: Instance, kind: string, attributes: { [string]: any })
	instance:SetAttribute("Motion", kind)
	for key, value in attributes do
		instance:SetAttribute(key, value)
	end
	instance:AddTag(HangarLayout.MotionTag)
end

local function lightRig(
	parent: Instance,
	name: string,
	origin: CFrame,
	at: Vector3,
	target: Vector3,
	color: Color3,
	brightness: number,
	range: number,
	angle: number,
	shadows: boolean
): SpotLight
	local holder =
		detail(parent, name, Vector3.new(0.4, 0.4, 0.4), origin * CFrame.lookAt(at, target), C.Dark)
	holder.Transparency = 1
	local light = Instance.new("SpotLight")
	light.Face = Enum.NormalId.Front
	light.Color = color
	light.Brightness = brightness
	light.Range = range
	light.Angle = angle
	light.Shadows = shadows
	light.Parent = holder
	return light
end

-- A visible lamp housing on a short arm, aimed at the target (purely decorative).
local function lampHousing(parent: Instance, origin: CFrame, at: Vector3, target: Vector3)
	local cf = origin * CFrame.lookAt(at, target)
	detail(
		parent,
		"LampBody",
		Vector3.new(1.4, 1.4, 1.8),
		cf * CFrame.new(0, 0, 0.9),
		C.Dark,
		Enum.Material.Metal
	)
	glow(parent, "LampLens", Vector3.new(1.1, 1.1, 0.1), cf * CFrame.new(0, 0, -0.02), C.LampWhite)
end

-- ─── Hall ───────────────────────────────────────────────────────────────────

local function buildShell(folder: Instance, o: CFrame)
	local shell = model(folder, "Shell")
	SciFiKit.floor(shell, o * CFrame.new(0, FLOOR, MID_Z), W, DEPTH, 8)
	SciFiKit.ceiling(shell, o * CFrame.new(0, H, MID_Z), W, DEPTH, 12)

	-- Side walls: a kit wall at the bottom, a ribbed steel upper wall above it.
	local lower = 16
	for _, side in { -1, 1 } do
		local base = o * CFrame.new(side * W / 2, FLOOR, MID_Z) * CFrame.Angles(0, side * math.pi / 2, 0)
		SciFiKit.wall(shell, base, DEPTH, lower, 8, { lightEvery = 4 })
		part(
			shell,
			"UpperWall",
			Vector3.new(DEPTH, H - lower, 1),
			base * CFrame.new(0, lower + (H - lower) / 2, 0.5),
			C.Steel,
			Enum.Material.Metal
		)
		-- Structural columns every 12 studs.
		for z = BACK + 6, FRONT - 4, 12 do
			local local_ = o * CFrame.new(side * (W / 2 - 1), FLOOR, z)
			part(
				shell,
				"Column",
				Vector3.new(2.2, H - FLOOR, 2.2),
				local_ * CFrame.new(0, (H - FLOOR) / 2, 0),
				C.Navy,
				Enum.Material.Metal
			)
			decor(
				shell,
				"ColumnPlate",
				Vector3.new(2.4, 1.2, 2.4),
				local_ * CFrame.new(0, lower, 0),
				C.Steel,
				Enum.Material.DiamondPlate
			)
		end
	end

	-- Front wall (behind the camera; mostly seen in reflections and wide shots).
	SciFiKit.wall(shell, o * CFrame.new(0, FLOOR, FRONT), W, lower, 8, { lightEvery = 4 })
	part(
		shell,
		"FrontUpper",
		Vector3.new(W, H - lower, 1),
		o * CFrame.new(0, FLOOR + lower + (H - lower) / 2, FRONT + 0.5),
		C.Steel,
		Enum.Material.Metal
	)

	-- Window wall: sill, mullions, transoms, glass.
	local sill = 3.5
	part(
		shell,
		"Sill",
		Vector3.new(W, sill, 2),
		o * CFrame.new(0, FLOOR + sill / 2, BACK),
		C.Navy,
		Enum.Material.Metal
	)
	glow(
		shell,
		"SillStrip",
		Vector3.new(W - 2, 0.15, 0.2),
		o * CFrame.new(0, FLOOR + sill - 0.3, BACK + 1.05),
		Brand.Colors.Cyan
	)
	local glassTop = H - 3
	for x = -W / 2, W / 2, 12 do
		part(
			shell,
			"Mullion",
			Vector3.new(1.4, glassTop - sill, 1.6),
			o * CFrame.new(x, FLOOR + sill + (glassTop - sill) / 2, BACK),
			C.Dark,
			Enum.Material.Metal
		)
	end
	for _, y in { 14, 26 } do
		detail(
			shell,
			"Transom",
			Vector3.new(W, 0.8, 1.4),
			o * CFrame.new(0, FLOOR + y, BACK),
			C.Dark,
			Enum.Material.Metal
		)
	end
	part(
		shell,
		"Header",
		Vector3.new(W, H - glassTop + 2, 2.4),
		o * CFrame.new(0, FLOOR + glassTop + (H - glassTop) / 2, BACK),
		C.Steel,
		Enum.Material.Metal
	)
	local glass = part(
		shell,
		"Glass",
		Vector3.new(W, glassTop - sill, 0.2),
		o * CFrame.new(0, FLOOR + sill + (glassTop - sill) / 2, BACK - 0.2),
		C.Glass,
		Enum.Material.Glass
	)
	glass.Transparency = 0.9
	glass.CastShadow = false

	-- Floor markings: guide lines from the platform toward the window and the plinth.
	local floorY = FLOOR + 0.02
	SciFiKit.floorLine(
		shell,
		(o * CFrame.new(0, floorY, -9)).Position,
		(o * CFrame.new(0, floorY, BACK + 3)).Position,
		0.4,
		C.Hazard
	)
	SciFiKit.floorLine(
		shell,
		(o * CFrame.new(8, floorY, 2)).Position,
		(o * CFrame.new(11.5, floorY, 4)).Position,
		0.3,
		Brand.Colors.Cyan
	)
	for _, x in { -18, 18 } do
		SciFiKit.floorLine(
			shell,
			(o * CFrame.new(x, floorY, BACK + 4)).Position,
			(o * CFrame.new(x, floorY, FRONT - 4)).Position,
			0.3,
			C.Steel
		)
	end
end

-- ─── Hero platform and its lights ───────────────────────────────────────────

local function cylinderY(
	parent: Instance,
	name: string,
	cf: CFrame,
	height: number,
	diameter: number,
	color: Color3,
	material: Enum.Material?,
	isDetail: boolean?
): Part
	local maker = if isDetail then detail else part
	local p = maker(
		parent,
		name,
		Vector3.new(height, diameter, diameter),
		cf * CFrame.Angles(0, 0, math.pi / 2),
		color,
		material,
		Enum.PartType.Cylinder
	)
	return p
end

local function buildPlatform(folder: Instance, o: CFrame)
	local stage = model(folder, "HeroStage")
	local top = 0
	-- Stepped base: wide dark step, then the platform.
	cylinderY(stage, "Step", o * CFrame.new(0, FLOOR + 0.3, 0), 0.6, 19, C.Navy, Enum.Material.Metal)
	cylinderY(stage, "Platform", o * CFrame.new(0, top - 0.45, 0), 0.9, 14, C.Dark, Enum.Material.Metal)
	cylinderY(
		stage,
		"Deck",
		o * CFrame.new(0, top - 0.02, 0),
		0.06,
		12.6,
		C.Floor,
		Enum.Material.DiamondPlate,
		true
	)
	local ring = cylinderY(
		stage,
		"PlatformRing",
		o * CFrame.new(0, top - 0.2, 0),
		0.12,
		14.3,
		Brand.Colors.Cyan,
		Enum.Material.Neon,
		true
	)
	ring.Name = "PlatformRing"
	-- Radial ribs on the step.
	for i = 0, 11 do
		local angle = i * math.pi / 6
		decor(
			stage,
			"Rib",
			Vector3.new(0.3, 0.12, 2.2),
			o * CFrame.new(0, FLOOR + 0.66, 0) * CFrame.Angles(0, angle, 0) * CFrame.new(0, 0, -8.3),
			C.Steel,
			Enum.Material.Metal
		)
	end

	-- Presentation lights: key (warm-white, front right, casts shadows),
	-- fill (soft, front left), two rims behind. Colours are set per legend by the client.
	local focus = HangarLayout.Points.HeroFocus
	lightRig(
		stage,
		"KeyLight",
		o,
		Vector3.new(7, 9.5, 10),
		focus,
		Color3.fromRGB(255, 240, 222),
		3.2,
		24,
		38,
		true
	)
	lightRig(
		stage,
		"FillLight",
		o,
		Vector3.new(-9, 4.5, 9),
		focus,
		Color3.fromRGB(190, 215, 255),
		0.9,
		22,
		70,
		false
	)
	lightRig(
		stage,
		"RimLight",
		o,
		Vector3.new(-4.5, 9, -7.5),
		focus + Vector3.new(0, 0.6, 0),
		Brand.Colors.Cyan,
		4,
		18,
		40,
		false
	)
	lightRig(stage, "RimLight2", o, Vector3.new(5, 6.5, -7), focus, Brand.Colors.Cyan, 2.2, 16, 45, false)

	-- Visible light stands, so the light on the hero has a source in frame.
	for _, spec in
		{
			{ Vector3.new(7.6, FLOOR, 11), Vector3.new(7, 9.5, 10) },
			{ Vector3.new(-5, FLOOR, -8.4), Vector3.new(-4.5, 9, -7.5) },
		}
	do
		local feet, head = spec[1], spec[2]
		SciFiKit.cylinderBetween(
			stage,
			"Stand",
			(o * CFrame.new(feet)).Position,
			(o * CFrame.new(head - Vector3.new(0, 0.8, 0))).Position,
			0.35,
			C.Dark,
			Enum.Material.Metal,
			true
		)
		detail(
			stage,
			"StandFoot",
			Vector3.new(2, 0.3, 2),
			o * CFrame.new(feet + Vector3.new(0, 0.15, 0)),
			C.Navy,
			Enum.Material.Metal
		)
		lampHousing(stage, o, head, focus)
	end
end

-- ─── Lobby lineup (lights and pedestals, spec 11) ──────────────────────────
-- Lights start disabled; the client switches them on only while the Lobby shot is up (the way
-- the hangar machinery only moves while a menu is open). 1 shadowed light only: the hangar
-- already has the hero key light, and ~16 shadowed lights is where flicker starts.

local function buildLobbyRig(folder: Instance, o: CFrame)
	local rig = model(folder, HangarLayout.LobbyRigName)
	local slots = HangarLayout.Points.LobbySlots
	local focus = HangarLayout.Points.LobbyFocus
	local centreBack = slots.Centre + Vector3.new(0, 3.2, 0)
	local specs = {
		{ "LobbyKey", Vector3.new(-6, 9, 9), focus, Color3.fromRGB(255, 222, 190), 3.5, 26, 70, true },
		{ "LobbyFill", Vector3.new(7, 4, 10), focus, Color3.fromRGB(170, 200, 235), 0.8, 22, 90, false },
		{ "LobbyRim_C", Vector3.new(0, 7, -5), centreBack, Color3.fromRGB(120, 210, 255), 4, 16, 45, false },
		{
			"LobbyRim_L",
			Vector3.new(-7, 6, -6),
			slots.Left + Vector3.new(0, 3, 0),
			Color3.fromRGB(255, 170, 110),
			3,
			16,
			45,
			false,
		},
		{
			"LobbyRim_R",
			Vector3.new(7, 6, -6),
			slots.Right + Vector3.new(0, 3, 0),
			Color3.fromRGB(120, 210, 255),
			3,
			16,
			45,
			false,
		},
	}
	for _, spec in specs do
		local light = lightRig(rig, spec[1], o, spec[2], spec[3], spec[4], spec[5], spec[6], spec[7], spec[8])
		light.Enabled = false
	end
	-- Empty-slot pedestals: a low disc with an emissive edge. The client shows them in the lobby only.
	for _, key in { "Left", "Right" } do
		local at = slots[key]
		local base = cylinderY(
			rig,
			"LobbyPedestal_" .. key,
			o * CFrame.new(at + Vector3.new(0, 0.1, 0)),
			0.2,
			3,
			C.Floor,
			Enum.Material.Metal,
			true
		)
		local edge = cylinderY(
			rig,
			"LobbyPedestalEdge_" .. key,
			o * CFrame.new(at + Vector3.new(0, 0.21, 0)),
			0.04,
			3.1,
			Brand.Colors.Cyan,
			Enum.Material.Neon,
			true
		)
		edge.Transparency = 0.6
		base:SetAttribute("LobbyOnly", true)
		edge:SetAttribute("LobbyOnly", true)
	end
end

-- ─── Weapon plinth ──────────────────────────────────────────────────────────

local function buildPlinth(folder: Instance, o: CFrame)
	local plinth = model(folder, "WeaponPlinth")
	local point = HangarLayout.Points.Weapon
	local base = o * CFrame.new(point.X, FLOOR, point.Z)
	part(plinth, "Base", Vector3.new(5, 1, 5), base * CFrame.new(0, 0.5, 0), C.Navy, Enum.Material.Metal)
	part(
		plinth,
		"Column",
		Vector3.new(2.6, 1.6, 2.6),
		base * CFrame.new(0, 1.8, 0),
		C.Steel,
		Enum.Material.Metal
	)
	cylinderY(plinth, "Cap", base * CFrame.new(0, 2.75, 0), 0.3, 3.6, C.Dark, Enum.Material.Metal)
	local ring = cylinderY(
		plinth,
		"PlinthRing",
		base * CFrame.new(0, 2.92, 0),
		0.06,
		3.7,
		Brand.Colors.Cyan,
		Enum.Material.Neon,
		true
	)
	ring.Name = "PlinthRing"
	-- Holo frame: thin uprights around the display volume.
	for _, x in { -2.8, 2.8 } do
		detail(
			plinth,
			"Upright",
			Vector3.new(0.2, 4.4, 0.2),
			base * CFrame.new(x, 3.2, -1.4),
			C.Steel,
			Enum.Material.Metal
		)
		glow(
			plinth,
			"UprightGlow",
			Vector3.new(0.08, 3.6, 0.08),
			base * CFrame.new(x, 3.4, -1.28),
			Brand.Colors.Cyan
		)
	end
	lightRig(
		plinth,
		"WeaponKey",
		o,
		point + Vector3.new(-3, 5, 5),
		point,
		Color3.fromRGB(255, 244, 230),
		2.6,
		14,
		40,
		true
	)
	lightRig(
		plinth,
		"WeaponRim",
		o,
		point + Vector3.new(2.5, 3.5, -4),
		point,
		Brand.Colors.Cyan,
		2.4,
		12,
		45,
		false
	)

	-- Inspection arm next to the plinth: a two-joint arm that sweeps slowly.
	local arm = model(plinth, "InspectionArm")
	local armBase = base * CFrame.new(4.2, 0, -2.6)
	cylinderY(arm, "ArmBase", armBase * CFrame.new(0, 0.5, 0), 1, 2.6, C.Navy, Enum.Material.Metal)
	local upper = Vector3.new(0, 5.6, 0)
	local elbow = Vector3.new(-1.6, 7.4, 1.2)
	SciFiKit.cylinderBetween(
		arm,
		"ArmUpper",
		(armBase * CFrame.new(0, 1, 0)).Position,
		(armBase * CFrame.new(upper)).Position,
		0.8,
		C.Panel,
		Enum.Material.SmoothPlastic,
		true
	)
	SciFiKit.cylinderBetween(
		arm,
		"ArmLower",
		(armBase * CFrame.new(upper)).Position,
		(armBase * CFrame.new(elbow)).Position,
		0.6,
		C.Panel,
		Enum.Material.SmoothPlastic,
		true
	)
	detail(arm, "Joint", Vector3.new(1.2, 1.2, 1.2), armBase * CFrame.new(upper), C.Dark, Enum.Material.Metal)
	glow(
		arm,
		"Scanner",
		Vector3.new(0.6, 0.2, 0.6),
		armBase * CFrame.new(elbow - Vector3.new(0, 0.2, 0)),
		Brand.Colors.Cyan
	)
	arm.PrimaryPart = arm:FindFirstChild("ArmBase") :: BasePart
	-- ArmBase is a cylinder turned upright, so its local X axis points up.
	motion(arm, "Swing", { Axis = Vector3.xAxis, Range = 35, Period = 14 })
end

-- ─── Screens, catwalk, crane, props ─────────────────────────────────────────

local function screen(parent: Instance, name: string, cf: CFrame, size: Vector2, kind: string)
	local frame = part(
		parent,
		name .. "Frame",
		Vector3.new(size.X + 1, size.Y + 1, 0.6),
		cf * CFrame.new(0, 0, 0.35),
		C.Dark,
		Enum.Material.Metal
	)
	frame.CastShadow = false
	local panel = detail(
		parent,
		name,
		Vector3.new(size.X, size.Y, 0.2),
		cf,
		Color3.fromRGB(6, 10, 16),
		Enum.Material.SmoothPlastic
	)
	panel:SetAttribute("Screen", kind)
	panel:AddTag(HangarLayout.ScreenTag)
	return panel
end

local function buildScreens(folder: Instance, o: CFrame)
	local screens = model(folder, "Screens")
	-- Left wall: big status board. Faces +X.
	screen(
		screens,
		"Screen_Status",
		o * CFrame.new(-W / 2 + 1.6, 20, -8) * CFrame.Angles(0, -math.pi / 2, 0),
		Vector2.new(30, 13),
		"Status"
	)
	-- Right wall, above the plinth: roster board. Faces -X.
	screen(
		screens,
		"Screen_Roster",
		o * CFrame.new(W / 2 - 1.6, 21, -6) * CFrame.Angles(0, math.pi / 2, 0),
		Vector2.new(26, 11),
		"Roster"
	)
	-- Hanging brand banner above the window, facing the camera.
	screen(screens, "Screen_Brand", o * CFrame.new(0, 31, BACK + 3), Vector2.new(34, 5.5), "Brand")
	-- Hanging cables for the banner.
	for _, x in { -15, 15 } do
		SciFiKit.cylinderBetween(
			screens,
			"Hanger",
			(o * CFrame.new(x, 33.8, BACK + 3.3)).Position,
			(o * CFrame.new(x, H, BACK + 3.3)).Position,
			0.15,
			C.Dark,
			Enum.Material.Metal,
			true
		)
	end
end

local function buildCatwalk(folder: Instance, o: CFrame)
	local walk = model(folder, "Catwalk")
	local x = W / 2 - 4
	local y = 12
	part(
		walk,
		"Deck",
		Vector3.new(6, 0.5, DEPTH - 6),
		o * CFrame.new(x, y, MID_Z),
		C.Navy,
		Enum.Material.DiamondPlate
	)
	SciFiKit.railing(
		walk,
		(o * CFrame.new(x - 3, y + 0.25, BACK + 3)).Position,
		(o * CFrame.new(x - 3, y + 0.25, FRONT - 3)).Position,
		3.5
	)
	for z = BACK + 6, FRONT - 6, 12 do
		detail(
			walk,
			"Strut",
			Vector3.new(4.5, 0.5, 0.5),
			o * CFrame.new(x + 0.5, y - 1.6, z) * CFrame.Angles(0, 0, math.rad(-35)),
			C.Steel,
			Enum.Material.Metal
		)
		glow(walk, "UnderLight", Vector3.new(0.2, 0.1, 3), o * CFrame.new(x - 2.6, y - 0.3, z), C.LampWhite)
	end
	-- Left side: a lower mezzanine with consoles (operators' deck).
	local mx = -W / 2 + 9
	part(
		walk,
		"Mezzanine",
		Vector3.new(14, 4, 26),
		o * CFrame.new(mx, FLOOR + 2, BACK + 16),
		C.Navy,
		Enum.Material.Metal
	)
	glow(
		walk,
		"MezzEdge",
		Vector3.new(0.15, 0.15, 26),
		o * CFrame.new(mx + 7.05, FLOOR + 3.6, BACK + 16),
		Brand.Colors.Cyan
	)
	for i = 0, 2 do
		SciFiKit.console(
			walk,
			o * CFrame.new(mx + 1, FLOOR + 4, BACK + 8 + i * 8) * CFrame.Angles(0, -math.pi / 2, 0),
			5
		)
	end
	SciFiKit.railing(
		walk,
		(o * CFrame.new(mx + 7, FLOOR + 4, BACK + 3)).Position,
		(o * CFrame.new(mx + 7, FLOOR + 4, BACK + 29)).Position,
		3.2
	)
end

local function buildCrane(folder: Instance, o: CFrame)
	local crane = model(folder, "Crane")
	local y = H - 4
	for _, x in { -W / 2 + 2.5, W / 2 - 2.5 } do
		part(
			crane,
			"Runway",
			Vector3.new(1.6, 1.6, DEPTH - 2),
			o * CFrame.new(x, y, MID_Z),
			C.Hazard,
			Enum.Material.Metal
		)
	end
	local bridge = model(crane, "Bridge")
	part(
		bridge,
		"Girder",
		Vector3.new(W - 4, 2.2, 2.4),
		o * CFrame.new(0, y - 1.6, -14),
		C.Hazard,
		Enum.Material.Metal
	)
	for i = -4, 4 do
		decor(
			bridge,
			"Web",
			Vector3.new(0.25, 2, 2.5),
			o * CFrame.new(i * 10, y - 1.6, -14),
			C.Dark,
			Enum.Material.Metal
		)
	end
	part(
		bridge,
		"Trolley",
		Vector3.new(4, 2, 3.4),
		o * CFrame.new(-12, y - 3.6, -14),
		C.Steel,
		Enum.Material.Metal
	)
	SciFiKit.cylinderBetween(
		bridge,
		"Cable",
		(o * CFrame.new(-12, y - 4.6, -14)).Position,
		(o * CFrame.new(-12, y - 15, -14)).Position,
		0.2,
		C.Dark,
		Enum.Material.Metal,
		true
	)
	part(
		bridge,
		"Hook",
		Vector3.new(1.8, 1.4, 1.8),
		o * CFrame.new(-12, y - 15.6, -14),
		C.Hazard,
		Enum.Material.Metal
	)
	glow(bridge, "Beacon", Vector3.new(0.5, 0.3, 0.5), o * CFrame.new(-12, y - 2.4, -14), C.Orange)
	bridge.PrimaryPart = bridge:FindFirstChild("Girder") :: BasePart
	motion(bridge, "Slide", { Axis = Vector3.zAxis, Range = 9, Period = 46 })
end

local function buildProps(folder: Instance, o: CFrame)
	local props = model(folder, "Props")
	-- Energy coils in the back corners, by the window.
	SciFiKit.coil(props, o * CFrame.new(-36, FLOOR, BACK + 7), 15, 2.6)
	SciFiKit.coil(props, o * CFrame.new(36, FLOOR, BACK + 7), 15, 2.6)
	-- Crate stacks.
	for _, spec in
		{
			{ Vector3.new(-30, FLOOR, 16), 0 },
			{ Vector3.new(-25, FLOOR, 18), 12 },
			{ Vector3.new(-30, FLOOR + 4, 16.5), 4 },
			{ Vector3.new(30, FLOOR, 20), -8 },
			{ Vector3.new(34, FLOOR, 14), 20 },
		}
	do
		SciFiKit.crate(props, o * CFrame.new(spec[1]) * CFrame.Angles(0, math.rad(spec[2]), 0))
	end
	SciFiKit.hazardPlate(
		props,
		o * CFrame.new(0, FLOOR + 1.8, FRONT - 0.2) * CFrame.Angles(0, math.pi, 0),
		12,
		3
	)
	-- Pipes along the side walls and ducts across the ceiling.
	for _, side in { -1, 1 } do
		SciFiKit.pipe(props, {
			(o * CFrame.new(side * (W / 2 - 2.2), 17.5, BACK + 2)).Position,
			(o * CFrame.new(side * (W / 2 - 2.2), 17.5, FRONT - 2)).Position,
		}, 1.1)
		SciFiKit.cables(
			props,
			(o * CFrame.new(side * (W / 2 - 2), 15, BACK + 4)).Position,
			(o * CFrame.new(side * (W / 2 - 2), 15, FRONT - 4)).Position,
			2.5,
			3
		)
	end
	SciFiKit.duct(props, {
		(o * CFrame.new(-W / 2 + 2, H - 7, 20)).Position,
		(o * CFrame.new(W / 2 - 2, H - 7, 20)).Position,
	}, 2.6)
	-- Ceiling fans (vents facing down) that turn slowly.
	for _, x in { -24, 24 } do
		local fan = SciFiKit.vent(props, o * CFrame.new(x, H - 0.6, 8) * CFrame.Angles(-math.pi / 2, 0, 0), 6)
		fan.PrimaryPart = fan:FindFirstChildWhichIsA("BasePart")
		motion(fan, "Spin", { Axis = Vector3.zAxis, Speed = 40 }) -- the frame's Z is the fan axis
	end
end

-- ─── Outside: the facility below the window ─────────────────────────────────

local function buildVista(folder: Instance, o: CFrame)
	local vista = model(folder, "Vista")
	local rng = Random.new(2611)
	local ground = -110 -- the hangar sits on a cliff above the facility

	-- Cliff face under the window and the ground plain.
	part(
		vista,
		"Cliff",
		Vector3.new(700, 140, 40),
		o * CFrame.new(0, ground + 60, BACK - 22),
		Color3.fromRGB(58, 60, 64),
		Enum.Material.Slate
	)
	part(
		vista,
		"Plain",
		Vector3.new(2048, 4, 1400),
		o * CFrame.new(0, ground - 2, BACK - 720),
		Color3.fromRGB(70, 72, 70),
		Enum.Material.Concrete
	)
	local sea = part(
		vista,
		"Sea",
		Vector3.new(2048, 2, 1600),
		o * CFrame.new(0, ground - 3, BACK - 2100),
		Color3.fromRGB(34, 62, 78),
		Enum.Material.Glass
	)
	sea.Transparency = 0.15
	sea.Reflectance = 0.15

	-- Facility blocks: a grid of buildings with lit window bands, shrinking with distance.
	local blocks = model(vista, "Facility")
	for row = 0, 5 do
		for col = -6, 6 do
			if rng:NextNumber() < 0.72 then
				local z = BACK - 160 - row * 120 + rng:NextNumber(-30, 30)
				local x = col * 90 + rng:NextNumber(-25, 25)
				local w = rng:NextNumber(30, 70)
				local d = rng:NextNumber(30, 70)
				local h = rng:NextNumber(18, 70) * (if math.abs(col) < 2 then 1.4 else 1)
				local cf = o
					* CFrame.new(x, ground + h / 2, z)
					* CFrame.Angles(0, math.rad(rng:NextNumber(-8, 8)), 0)
				local color = if rng:NextNumber() < 0.5 then C.Panel else C.Steel
				part(blocks, "Block", Vector3.new(w, h, d), cf, color, Enum.Material.Concrete).CastShadow =
					false
				-- Lit window band on the side that faces the hangar.
				local bands = math.max(1, math.floor(h / 22))
				for b = 1, bands do
					local band = glow(
						blocks,
						"Windows",
						Vector3.new(w * 0.8, 1.2, 0.3),
						cf * CFrame.new(0, -h / 2 + b * (h / (bands + 1)), d / 2 + 0.2),
						C.LampWhite
					)
					band.Transparency = 0.15
				end
				if rng:NextNumber() < 0.35 then
					decor(
						blocks,
						"RoofUnit",
						Vector3.new(w * 0.3, 4, d * 0.3),
						cf * CFrame.new(0, h / 2 + 2, 0),
						C.Dark,
						Enum.Material.Metal
					)
				end
			end
		end
	end

	-- Defence towers with blinking warning lights.
	for i, x in { -300, -120, 140, 320 } do
		local z = BACK - 260 - (i % 2) * 180
		local h = 150 + (i % 2) * 40
		local base = o * CFrame.new(x, ground, z)
		part(
			vista,
			"Tower",
			Vector3.new(10, h, 10),
			base * CFrame.new(0, h / 2, 0),
			C.Steel,
			Enum.Material.Metal
		).CastShadow =
			false
		part(
			vista,
			"TowerHead",
			Vector3.new(22, 8, 22),
			base * CFrame.new(0, h + 4, 0),
			C.Dark,
			Enum.Material.Metal
		).CastShadow =
			false
		local beacon =
			glow(vista, "Beacon", Vector3.new(3, 3, 3), base * CFrame.new(0, h + 10, 0), Brand.Colors.Red)
		motion(beacon, "Pulse", { Period = 1.6 + i * 0.2 })
	end

	-- A radar dish on a pylon that turns.
	local radar = model(vista, "Radar")
	local radarBase = o * CFrame.new(-220, ground, BACK - 140)
	part(
		radar,
		"Pylon",
		Vector3.new(8, 70, 8),
		radarBase * CFrame.new(0, 35, 0),
		C.Steel,
		Enum.Material.Metal
	).CastShadow =
		false
	local head = model(radar, "Head")
	local hub =
		part(head, "Hub", Vector3.new(6, 6, 6), radarBase * CFrame.new(0, 73, 0), C.Dark, Enum.Material.Metal)
	part(
		head,
		"Dish",
		Vector3.new(2, 34, 34),
		radarBase * CFrame.new(0, 80, -4) * CFrame.Angles(math.rad(25), math.pi / 2, 0),
		C.Panel,
		Enum.Material.Metal
	).Shape =
		Enum.PartType.Cylinder
	head.PrimaryPart = hub
	motion(head, "Spin", { Axis = Vector3.yAxis, Speed = 18 })

	-- Launch gantry: tall lattice tower with a lit rocket body.
	local gantry = o * CFrame.new(260, ground, BACK - 420)
	part(
		vista,
		"Gantry",
		Vector3.new(14, 240, 14),
		gantry * CFrame.new(0, 120, 0),
		C.Hazard,
		Enum.Material.Metal
	).CastShadow =
		false
	local vehicle = part(
		vista,
		"Vehicle",
		Vector3.new(190, 20, 20),
		gantry * CFrame.new(-22, 95, 0) * CFrame.Angles(0, 0, math.pi / 2),
		C.Panel,
		Enum.Material.SmoothPlastic,
		Enum.PartType.Cylinder
	)
	vehicle.CastShadow = false
	for y = 30, 210, 45 do
		part(vista, "Arm", Vector3.new(16, 3, 4), gantry * CFrame.new(-9, y, 0), C.Dark, Enum.Material.Metal).CastShadow =
			false
	end

	-- Cranes along the harbour.
	for i = 0, 3 do
		local base = o * CFrame.new(-420 + i * 90, ground, BACK - 900)
		part(
			vista,
			"CraneLeg",
			Vector3.new(8, 90, 8),
			base * CFrame.new(0, 45, 0),
			C.Orange,
			Enum.Material.Metal
		).CastShadow =
			false
		part(
			vista,
			"CraneBoom",
			Vector3.new(8, 6, 110),
			base * CFrame.new(0, 92, -30),
			C.Orange,
			Enum.Material.Metal
		).CastShadow =
			false
	end

	-- The storm front on the horizon: a faint coloured wall far away.
	local storm = part(
		vista,
		"StormFront",
		Vector3.new(2048, 900, 4),
		o * CFrame.new(-300, ground + 300, BACK - 2600) * CFrame.Angles(0, math.rad(12), 0),
		Color3.fromRGB(120, 90, 200),
		Enum.Material.Glass
	)
	storm.Transparency = 0.82
	storm.CastShadow = false
	storm.CanCollide = false
	storm.CanQuery = false

	-- Distant headlands to break the horizon line.
	for i = 0, 4 do
		local x = -800 + i * 400 + rng:NextNumber(-60, 60)
		local h = rng:NextNumber(80, 180)
		part(
			vista,
			"Headland",
			Vector3.new(rng:NextNumber(300, 500), h, 220),
			o * CFrame.new(x, ground + h / 2 - 20, BACK - 1500 - rng:NextNumber(0, 300)),
			Color3.fromRGB(64, 70, 72),
			Enum.Material.Rock
		).CastShadow =
			false
	end
end

-- ─── Entry point ────────────────────────────────────────────────────────────

function Hangar.build(): Model
	local existing = Workspace:FindFirstChild(HangarLayout.FolderName)
	if existing then
		existing:Destroy()
	end
	-- A Persistent model: with StreamingEnabled on, everything in it is sent when a
	-- player joins and never streamed out, even though the hangar is thousands of
	-- studs from the character. (As a plain Folder it streamed out about a second
	-- after the menu opened, and the menu stood in open sky.)
	local folder = Instance.new("Model")
	folder.Name = HangarLayout.FolderName
	folder.ModelStreamingMode = Enum.ModelStreamingMode.Persistent
	folder:SetAttribute("LobbyOrigin", HangarLayout.Origin) -- PhotoCams "Lobby" set
	local o = HangarLayout.Origin

	buildShell(folder, o)
	buildPlatform(folder, o)
	buildLobbyRig(folder, o)
	buildPlinth(folder, o)
	buildScreens(folder, o)
	buildCatwalk(folder, o)
	buildCrane(folder, o)
	buildProps(folder, o)
	buildVista(folder, o)

	LightingZones.makeZone(
		folder,
		"PresentationZone",
		o * CFrame.new(0, H / 2, MID_Z),
		Vector3.new(W, H + 4, DEPTH),
		"Presentation"
	)
	folder.Parent = Workspace
	return folder
end

return Hangar
