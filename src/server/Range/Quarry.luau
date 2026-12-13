-- Dry river cut. Keep the central sight lines, target tracks and stock pads clear.
local kit = require(script.Parent.RangeKit)
local world = require(script.Parent.Parent.World.WorldKit)
local sci = require(script.Parent.Parent.Interior.SciFiKit)
local v, cf = Vector3.new, CFrame.new
local sand = Color3.fromRGB(160, 139, 112)
local dark = Color3.fromRGB(49, 50, 48)
local ochre = Color3.fromRGB(199, 141, 52)
local white = Color3.fromRGB(229, 219, 192)
local metal = Enum.Material.Metal
local concrete = Enum.Material.Concrete
local front = CFrame.Angles(0, math.pi, 0)
local quarry = {}
local function geology()
	local terrain = workspace.Terrain
	local rng = Random.new(4073)
	-- Columnar outcrops in the existing inaccessible berm footprint.
	for _, side in { -1, 1 } do
		for i = 0, 30 do
			local z = -276 - 28 * i + rng:NextNumber(-7, 7)
			local peak = math.max(0, math.sin(i * 0.55 + side * 2))
			local h = 28 + peak * 47 + rng:NextNumber(2, 23)
			local x = side * rng:NextNumber(149, 152)
			local radius = rng:NextNumber(12, 16)
			local skew = CFrame.Angles(0.06 * side, 0, side * 0.039)
			terrain:FillCylinder(cf(x, h * 0.5, z) * skew, h, radius, Enum.Material.Sandstone)
			if i % 3 == 0 then
				terrain:FillCylinder(cf(x, h * 0.68, z) * skew, 3, radius + 1, Enum.Material.Limestone)
			end
			terrain:FillBall(v(x, h - 5, z), radius * 0.69, Enum.Material.Sandstone)
			terrain:FillBall(
				v(side * 139, rng:NextNumber(5, 13), z - 8),
				rng:NextNumber(6, 10),
				Enum.Material.Sandstone
			)
		end
	end
	for i = -5, 5 do
		local h = 78 + math.cos(i * 1.6) * 23 + rng:NextNumber(3, 19)
		terrain:FillCylinder(cf(i * 29, h * 0.5, -1180), h, 17, Enum.Material.Sandstone)
		terrain:FillBall(v(i * 29, h - 8, -1180), 16, Enum.Material.Rock)
	end
end
local function arrival(yard)
	local room = yard:FindFirstChild("Armory")
	for _, x in { -46, -38, -30, 16.5, 25.5, 35, 45, 51 } do
		local bar = sci.detail(room, "ShelfLight", v(5.2, 0.12, 0.32), cf(x, 6.6, -203.38), white, metal)
		local light = Instance.new("SurfaceLight")
		light.Face = Enum.NormalId.Bottom
		light.Angle = 125
		light.Color = Color3.fromRGB(255, 235, 199)
		light.Brightness = 1.55
		light.Range = 7
		light.Parent = bar
	end
	for _, x in { -28, 0, 28 } do
		kit.hangingLamp(room, v(x, 12, -219), Color3.fromRGB(255, 236, 205), 26, 1.3, 4)
	end
	-- Suspended service bridge, edge rails and separate supply runs.
	for _, x in { -40, 40 } do
		for _, dx in { -3, 3 } do
			world.beam(room, v(x + dx, 11, -239), v(x + dx, 11, -202), 0.72, dark, false)
			for _, z in { -206, -222, -236 } do
				sci.detail(room, "Hanger", v(0.14, 5, 0.14), cf(x + dx, 13.4, z), dark, metal)
			end
		end
		for i = -1, 1 do
			local pipe = sci.detail(
				room,
				"Supply",
				v(37, 0.65, 0.65),
				cf(x + i * 1.5, 11.52, -220) * CFrame.Angles(0, math.pi / 2, 0),
				if i == 0 then ochre else sand,
				metal
			)
			pipe.Shape = Enum.PartType.Cylinder
		end
	end
	for _, side in { -1, 1 } do
		local x = side * 20
		for _, z in { -214, -230 } do
			world.beam(room, v(x, 14.4, z - 6), v(x, 11.8, z), 0.58, dark, false)
			world.beam(room, v(x, 11.8, z), v(x, 14.4, z + 6), 0.58, dark, false)
		end
		kit.strip(room, "WalkEdge", v(0.17, 0.022, 31), cf(side * 7, 0.075, -220), ochre, 0.07)
		for z = -231, -207, 4 do
			kit.strip(
				room,
				"Rib",
				v(1.8, 0.028, 0.37),
				cf(side * 8.15, 0.077, z) * CFrame.Angles(0, -side * 0.54, 0),
				sand,
				0.18
			)
		end
		local label = if side < 0 then "<   EQUIPMENT     /     LEGENDS" else "MEDICAL     /     ARMOUR   >"
		kit.signPlate(room, cf(side * 19, 10.7, -225) * front, Vector2.new(17, 1.9), label, dark, white)
		for _, span in { -8, 8 } do
			sci.detail(room, "SignDrop", v(0.09, 3, 0.09), cf(side * 19 + span, 12.6, -225), dark, metal)
		end
	end
	kit.signPlate(
		room,
		cf(0, 11.6, -237) * front,
		Vector2.new(24, 2.4),
		"DRIFTLINE    /    PROVING YARD     04",
		dark,
		white
	)
	for _, x in { -10, 10 } do
		sci.detail(room, "Bracket", v(0.18, 1.8, 0.18), cf(x, 13.3, -237), ochre, metal)
	end
	for _, data in
		{ { 16.5, "01    MEDICAL" }, { 25.5, "02    SHIELDS" }, { 42, "03     ARMOUR   /   PACKS" } }
	do
		kit.signPlate(
			room,
			cf(data[1], 7.9, -202.4),
			Vector2.new(if data[1] == 42 then 17 else 8.6, 1.5),
			data[2],
			dark,
			white
		)
	end
	for _, x in { -50, -30, -10, 10, 30, 50 } do
		sci.detail(room, "Grate", v(16, 0.05, 2), cf(x, 0.09, -235), dark, Enum.Material.DiamondPlate)
		for _, dx in { -8, 8 } do
			kit.strip(room, "Edge", v(0.18, 0.04, 2), cf(x + dx, 0.11, -235), ochre, 0.1)
		end
	end
	-- Recessed expansion joints on the concrete. No collision changes.
	for _, x in { -40, -20, 0, 20, 40 } do
		kit.strip(yard, "Joint", v(0.09, 0.012, 600), cf(x, 0.061, -544), dark, 0.38)
	end
	for z = -260, -840, -20 do
		kit.strip(yard, "Joint", v(119, 0.012, 0.09), cf(0, 0.062, z), dark, 0.48)
	end
end
local function east(yard)
	local room = Instance.new("Model")
	room.Name = "TransitHall"
	room.Parent = yard
	local function solid(name, x, y, z, w, h, d, color, mat)
		return sci.part(room, name, v(w, h, d), cf(x, y, z), color, mat)
	end
	-- Return loop. The east walk remains open past the platforms.
	world.ramp(room, v(84, 0.04, -453), v(84, 8, -477), 10, { name = "Ascent", railing = false })
	for i, h in { 8, 9, 7, 5 } do
		local z = -482 - (i - 1) * 15
		solid("Step", 84, h / 2, z, 10, h, 10, sand, concrete)
		sci.detail(room, "Lip", v(10, 0.33, 0.15), cf(84, h - 0.22, z + 5), ochre, metal)
	end
	world.ramp(room, v(84, 5, -532), v(84, 0.04, -547), 10, { name = "Descent", railing = false })
	kit.signPlate(room, cf(84, 5, -477.2) * front, Vector2.new(8, 2), "TRANSIT", dark, white)
	solid("HallFloor", 97, -0.45, -582, 54, 1, 52, sand, concrete)
	-- Open two roof monitors for direct daylight above the return paths.
	for _, x in { 75, 119 } do
		solid("Fascia", x, 15, -582, 10, 1, 52, dark, metal)
	end
	solid("Canopy", 97, 15, -582, 22, 1, 52, dark, metal)
	for _, x in { 83, 111 } do
		for _, z in { -560, -604 } do
			solid("Sill", x, 15, z, 6, 1, 8, dark, metal)
		end
		for z = -564, -600, -6 do
			sci.detail(room, "Louvre", v(6, 0.28, 2.1), cf(x, 15, z) * CFrame.Angles(0.48, 0, 0), sand, metal)
		end
	end
	for _, x in { 71, 123 } do
		for _, z in { -565, -599 } do
			solid("Pier", x, 7.25, z, 2, 14.5, 18, sand, concrete)
			sci.detail(room, "Wainscot", v(2.1, 3.8, 18), cf(x, 2, z), dark, metal)
		end
	end
	for _, z in { -557, -607 } do
		for _, x in { 78, 116 } do
			solid("DoorReturn", x, 7.25, z, 14, 14.5, 2, sand, concrete)
		end
		solid("Header", 97, 12.75, z, 24, 3.5, 2, dark, metal)
		kit.signPlate(
			room,
			cf(97, 12.65, z + 1.14) * front,
			Vector2.new(16, 2),
			"04    /    TRANSIT HALL",
			dark,
			white,
			true
		)
	end
	for i, z in { -569, -582, -595 } do
		local x = if i == 2 then 104 else 90
		solid("Partition", x, 4, z, 15, 8, 2, sand, concrete)
		local signed = if i == 2 then -1 else 1
		for _, s in { -1, 1 } do
			sci.detail(room, "End channel", v(0.27, 8.05, 2.2), cf(x + s * 7.39, 4, z), dark, metal)
			sci.detail(room, "Skirting", v(14.5, 0.9, 0.13), cf(x, 0.52, z + 1.04 * s), dark, metal)
		end
		kit.signPlate(
			room,
			cf(x + signed * 4.4, 5.9, z + 1.15) * front,
			Vector2.new(4.5, 2.6),
			string.format("T  /  %02d", i),
			dark,
			white
		)
		local fixture = sci.detail(room, "TaskLight", v(10, 0.16, 0.35), cf(x, 8.16, z + 1.3), white, metal)
		local bounce = Instance.new("PointLight")
		bounce.Brightness = 1.6
		bounce.Color = Color3.fromRGB(255, 232, 196)
		bounce.Range = 15
		bounce.Parent = fixture
		sci.detail(room, "Stripe", v(15, 0.6, 2.05), cf(x, 5, z), ochre, metal)
		world.beam(room, v(72, 13.7, z), v(122, 13.7, z), 1, dark, false)
		kit.hangingLamp(room, v(194 - x, 12.4, z), Color3.fromRGB(255, 227, 187), 25, 1.45, 3)
	end
end
-- A freight crossing above the quarry. Entire structure is outside traversal.
local function crossing(yard)
	local group = Instance.new("Model")
	group.Name = "EastLine"
	group.Parent = yard
	group.ModelStreamingMode = Enum.ModelStreamingMode.Atomic
	local function link(a, b, t, c)
		local beam =
			sci.detail(group, "Truss", v(t, t, (a - b).Magnitude), CFrame.lookAt((a + b) * 0.5, b), c, metal)
		beam.CastShadow = t > 0.8
	end
	local ends = {}
	for _, s in { -1, 1 } do
		local root = v(s * 146, 0, -410 + s * 42)
		local top = root + v(0, 104 + s * 7, 0)
		table.insert(ends, top)
		for _, z in { -6, 6 } do
			local a = root + v(0, 17, z)
			local b = top + v(0, 0, z * 0.46)
			link(a, b, 2.4, dark)
			for j = 0, 5 do
				local c = top + v(0, 0, -z * 0.46)
				link(a:Lerp(b, j / 6), (root + v(0, 17, -z)):Lerp(c, (j + 1) / 6), 0.66, sand)
			end
		end
		sci.detail(group, "Saddle", v(12, 5, 21), cf(top), dark, metal)
		sci.detail(group, "Cap", v(12.4, 1, 21.4), cf(top + v(0, 3, 0)), ochre, metal)
		local cabinet = top + v(-s * 14, -8, 0)
		sci.detail(group, "Hoist", v(17, 14, 12), cf(cabinet), Color3.fromRGB(125, 52, 36), metal)
		kit.signPlate(
			group,
			cf(cabinet + v(0, 0, 6.12)) * front,
			Vector2.new(14, 10),
			if s < 0 then "W  /  04" else "E  /  04",
			dark,
			white
		)
		link(cabinet - v(0, 7, 0), top - v(0, 30, 0), 1.6, dark)
	end
	for _, offset in { -8, 8 } do
		local function point(t)
			return ends[1]:Lerp(ends[2], t) + v(0, 4 - 66 * t * (1 - t), offset)
		end
		for j = 1, 16 do
			link(point((j - 1) / 16), point(j / 16), 0.32, dark)
		end
	end
	local dock = ends[1]:Lerp(ends[2], 0.66) - v(0, 11, 0)
	for _, z in { -8, 8 } do
		link(dock + v(0, 0, z), dock - v(0, 7, 0), 0.55, ochre)
	end
	sci.detail(group, "SurveyCab", v(14, 7, 9), cf(dock - v(0, 10, 0)), Color3.fromRGB(128, 58, 43), metal)
	sci.detail(
		group,
		"Windows",
		v(14.2, 3, 9.2),
		cf(dock - v(0, 9, 0)),
		Color3.fromRGB(42, 53, 55),
		Enum.Material.Glass
	)
	sci.detail(group, "Rainshield", v(15, 0.6, 10), cf(dock - v(0, 6.6, 0)), dark, metal)
end
function quarry.build(yard)
	crossing(yard)
	arrival(yard)
	east(yard)
	geology()
end
return quarry
