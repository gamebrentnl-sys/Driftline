--[[
	CoilStation

	An interior point of interest in the clean sci-fi industrial style: a
	power hall with three glowing energy coils, a raised catwalk, ceiling
	ducts and pipe runs, and a small control room on the side. Built from
	SciFiKit on every Play.

	Layout (top view, origin at the hall floor center, -Z = front door):

	                 back door
	   +-----------------------------------+
	   |                        catwalk ## |
	   |    (coil)        (coil)        ## |
	   |                                ## |
	 C |          crates               ## |  ramp up at the back right
	 T |=door                          ## |
	 R |               (big coil)      ## |
	 L |                                ## |
	   |  crates                        ## |
	   +-----------------------------------+
	                 front door

	An entry corridor (36 studs, ceiling 10) leads to the front door, so
	the hall's 24-stud height opens up as you enter, with the reactor as
	the first thing in view. The control room looks into the hall through
	observation windows. Doors slide open as players approach; their leaves
	never collide, so they cannot block movement or fights.

	Fights: close range around the coils and crates, mid range down the hall,
	height advantage from the catwalk (reachable by ramp or a mantle from the
	crates). Three ways in: front, back and through the control room.

	Lighting: pools of light, not a lamp grid (docs/specs/visual-art-pass.md 6.5). Three
	corridor spots, six hall ceiling fixtures where the fights are (entry, crate
	clusters, mid lane, doors), the energy glow of the reactor and two coils, warm
	practicals at the doors and under the catwalk, and a desk lamp plus a work light
	in the control room. About 22 placed lights, 7 casting shadows. Between the pools
	it stays dark.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local LightingZones = require(ReplicatedStorage.Shared.Graphics.LightingZones)
local SciFiKit = require(script.Parent.SciFiKit)

local C = SciFiKit.Colors
local LC = SciFiKit.LightColors
local part = SciFiKit.part

-- Wall options for the whole station: no SurfaceLights on neon strips, only every
-- third panel gets a (thinner) neon strip. Light comes from the rig below, not the walls.
-- Brightness multiplier for the whole rig. The first Studio test (palette T3 + dark zones)
-- measured median L* 0-5 against a target of 24-38, so every light is boosted; tune here.
local GAIN = 2.2
-- Per-room gains, tuned live in Studio (DL_Gain_<Room>, Interior/Tuning.luau) and baked:
-- corridor 0.8, hall 0.9, control room 0.7, energy 1.0 (= ENERGY_GAIN as built).
local GAIN_CORRIDOR = GAIN * 0.7 -- was 0.8: corridor p50 40.7 against a 24-38 target
local GAIN_HALL = GAIN * 0.9
local GAIN_CONTROL = GAIN * 0.7
-- The energy-blue lights (reactor, coils) stay close to their original strength: scaled
-- like the fill they tinted the whole hall blue (chroma 27 against a target of 14).
local ENERGY_GAIN = 0.9
-- Light colour for the energy sources: the saturated cyan tinted every nearby surface
-- (reactor shot chroma 18.5 against <= 14), so the light itself is a pale cyan.
local ENERGY_LIGHT = Color3.fromRGB(170, 215, 255)

local WALL_OPTIONS = { stripLights = false, stripEvery = 3, stripHeight = 0.18 }

local CoilStation = {}

CoilStation.WIDTH = 64 -- X
CoilStation.DEPTH = 96 -- Z
CoilStation.HEIGHT = 24
CoilStation.DOOR_WIDTH = 10
CoilStation.DOOR_HEIGHT = 11
CoilStation.CATWALK_HEIGHT = 10
CoilStation.CORRIDOR_LENGTH = 36
CoilStation.CORRIDOR_WIDTH = 14
CoilStation.CORRIDOR_HEIGHT = 10

local function warmLight(parent: Instance, position: Vector3, range: number, brightness: number, gain: number)
	local anchor = SciFiKit.detail(parent, "WarmLight", Vector3.one * 0.2, CFrame.new(position), C.Orange)
	anchor.Transparency = 1
	SciFiKit.light(anchor, "PointLight", LC.WarmPractical, range, brightness * gain).Shadows = false
end

-- A wall with a centered door opening (or none if doorWidth is nil).
local function wallWithDoor(
	parent: Instance,
	base: CFrame,
	length: number,
	height: number,
	doorWidth: number?,
	doorOffset: number?,
	banded: boolean? -- true on a room's door wall: the one wall that gets the loud base band
)
	local wallOptions = WALL_OPTIONS
	if banded then
		wallOptions = table.clone(WALL_OPTIONS)
		wallOptions.bandColor = C.Band
	end
	if not doorWidth then
		SciFiKit.wall(parent, base, length, height, nil, wallOptions)
		return
	end
	local offset = doorOffset or 0
	local doorHeight = CoilStation.DOOR_HEIGHT
	local leftLength = length / 2 + offset - doorWidth / 2 - 1.4
	local rightLength = length / 2 - offset - doorWidth / 2 - 1.4
	SciFiKit.wall(
		parent,
		base * CFrame.new(-length / 2 + leftLength / 2, 0, 0),
		leftLength,
		height,
		nil,
		wallOptions
	)
	SciFiKit.wall(
		parent,
		base * CFrame.new(length / 2 - rightLength / 2, 0, 0),
		rightLength,
		height,
		nil,
		wallOptions
	)
	-- Above the door.
	local above = height - doorHeight - 1.4
	part(
		parent,
		"OverDoor",
		Vector3.new(doorWidth + 2.8, above, 1),
		base * CFrame.new(offset, doorHeight + 1.4 + above / 2, 0.5),
		C.Steel
	)
	if above > 1.5 then -- low rooms (control room) have no room for an inset panel
		SciFiKit.detail(
			parent,
			"OverDoorPanel",
			Vector3.new(doorWidth + 2, above - 1, 0.3),
			base * CFrame.new(offset, doorHeight + 1.4 + above / 2, -0.15),
			C.PanelInset
		)
	end
	-- Animated sliding door (leaves never collide; see SciFiKit.slidingDoor).
	SciFiKit.slidingDoor(parent, base * CFrame.new(offset, 0, -0.5), doorWidth, doorHeight)
end

--[[
	The hall's left wall: the control room door in the middle with
	observation windows on both sides of it (only where the control room is
	behind, local x -15..15), solid panels further out.
]]
local function windowWall(parent: Instance, base: CFrame, length: number, height: number, doorWidth: number)
	local doorHeight = CoilStation.DOOR_HEIGHT
	local jamb = doorWidth / 2 + 1.4
	local windowEnd = 15
	local solid = length / 2 - windowEnd
	SciFiKit.wall(parent, base * CFrame.new(-length / 2 + solid / 2, 0, 0), solid, height, nil, WALL_OPTIONS)
	SciFiKit.wall(parent, base * CFrame.new(length / 2 - solid / 2, 0, 0), solid, height, nil, WALL_OPTIONS)
	local windowWidth = windowEnd - jamb
	for _, side in { -1, 1 } do
		SciFiKit.windowPanel(
			parent,
			base * CFrame.new(side * (jamb + windowWidth / 2), 0, 0),
			windowWidth,
			height
		)
	end
	local above = height - doorHeight - 1.4
	part(
		parent,
		"OverDoor",
		Vector3.new(doorWidth + 2.8, above, 1),
		base * CFrame.new(0, doorHeight + 1.4 + above / 2, 0.5),
		C.Steel
	)
	SciFiKit.detail(
		parent,
		"OverDoorPanel",
		Vector3.new(doorWidth + 2, above - 1, 0.3),
		base * CFrame.new(0, doorHeight + 1.4 + above / 2, -0.15),
		C.PanelInset
	)
	SciFiKit.slidingDoor(parent, base * CFrame.new(0, 0, -0.5), doorWidth, doorHeight)
end

--[[
	Entry corridor in front of the hall's front door: lower ceiling, a
	recessed light channel, guide strips and pipe runs, and a smaller
	sliding door to the outside at its far end. Height contrast with the
	24-stud hall is the point: you walk in low and the hall opens up.
]]
local function corridor(folder: Instance, origin: CFrame)
	local L, Wc, Hc = CoilStation.CORRIDOR_LENGTH, CoilStation.CORRIDOR_WIDTH, CoilStation.CORRIDOR_HEIGHT
	local start = origin * CFrame.new(0, 0, -CoilStation.DEPTH / 2 - 1)
	SciFiKit.corridor(folder, start, L, Wc, Hc, {
		lights = false,
		stripLights = false,
		stripEvery = 2,
		stripHeight = 0.18,
		channelColor = Color3.fromRGB(165, 170, 178), -- not pure white: it clipped in the shot
	})
	-- Three overhead pools (hall-local z -56, -67, -78); only the middle one casts shadows.
	for i, z in { -56, -67, -78 } do
		SciFiKit.lamp(folder, "CorridorLamp", (origin * CFrame.new(0, 9.6, z)).Position, {
			kind = "Spot",
			color = LC.WorkCool,
			range = 24,
			brightness = (if i == 2 then 4.8 else 4.4) * GAIN_CORRIDOR,
			angle = 120,
			shadows = i == 2,
		})
	end
	-- Soft point fills at mid height so the walls are lit too, not just the floor.
	for _, z in { -61.5, -72.5, -83 } do
		SciFiKit.lamp(folder, "CorridorFill", (origin * CFrame.new(0, 6, z)).Position, {
			color = LC.WorkCool,
			range = 18,
			brightness = 2.2 * GAIN_CORRIDOR,
		})
	end
	-- End wall with the outer door (8 x 8), facing into the corridor.
	local endBase = start * CFrame.new(0, 0, -L) * CFrame.Angles(0, math.pi, 0)
	local doorW, doorH = 8, 8
	local sideLength = (Wc - doorW) / 2 - 1.4
	-- Too narrow for kit panels: plain steel fillers with a base band.
	for _, side in { -1, 1 } do
		local filler = endBase * CFrame.new(side * (Wc / 2 - sideLength / 2), 0, 0)
		part(folder, "EndWall", Vector3.new(sideLength, Hc, 1), filler * CFrame.new(0, Hc / 2, 0.5), C.Steel)
		SciFiKit.detail(
			folder,
			"EndBand",
			Vector3.new(sideLength, 2.2, 0.3),
			filler * CFrame.new(0, 1.1, -0.15),
			C.Band
		)
	end
	part(
		folder,
		"OverOuterDoor",
		Vector3.new(doorW + 2.8, Hc - doorH - 1.4 + 1.5, 1),
		endBase * CFrame.new(0, (doorH + 1.4 + Hc + 1.5) / 2, 0.5),
		C.Steel
	)
	SciFiKit.slidingDoor(folder, endBase * CFrame.new(0, 0, -0.5), doorW, doorH)
	-- Outside: a warm light and a sign over the door.
	warmLight(folder, (start * CFrame.new(0, doorH + 2, -L - 3)).Position, 16, 1.4, GAIN_CORRIDOR)
	SciFiKit.warningSign(folder, start * CFrame.new(0, doorH + 2.6, -L - 1.1) * CFrame.Angles(0, math.pi, 0))
	LightingZones.makeZone(
		folder,
		"CorridorZone",
		start * CFrame.new(0, Hc / 2, -L / 2),
		Vector3.new(Wc - 1, Hc, L - 1),
		"Corridor"
	)
end

local function hall(folder: Instance, origin: CFrame)
	local W, D, H = CoilStation.WIDTH, CoilStation.DEPTH, CoilStation.HEIGHT
	local doorW = CoilStation.DOOR_WIDTH

	SciFiKit.floor(folder, origin, W, D, 8)
	-- No lamp grid: six fixtures where the fights are (entry, crate clusters, mid lane,
	-- back door, control door). Everything between the pools stays dark.
	local function spot(
		x: number,
		z: number,
		color: Color3,
		range: number,
		brightness: number,
		angle: number,
		shadows: boolean
	)
		return {
			position = Vector2.new(x, z),
			kind = "Spot",
			color = color,
			range = range,
			brightness = brightness * GAIN_HALL,
			angle = angle,
			shadows = shadows,
		}
	end
	SciFiKit.ceiling(folder, origin * CFrame.new(0, H, 0), W, D, 12, {
		fixtures = {
			spot(-4, -36, LC.WorkCool, 36, 2.4, 80, true), -- H1 entry pool
			spot(-18, -28, LC.Neutral, 33, 1.8, 75, true), -- H2 crate cluster, left
			spot(-4, 6, LC.WorkCool, 36, 2.4, 80, false), -- H3 mid lane
			spot(14, 2, LC.Neutral, 33, 2.1, 75, true), -- H4 crates, right
			spot(-8, 40, LC.WorkCool, 34, 2.4, 80, false), -- H5 back door
			spot(-26, 0, LC.Neutral, 26, 1.9, 75, false), -- H6 control door (short: it must not light the control room through the glass)
			-- Two soft fills for the long gaps; most of the hall keeps its dark pockets.
			spot(4, 24, LC.WorkCool, 32, 0.9, 90, false),
			spot(18, 40, LC.Neutral, 30, 0.8, 90, false),
		},
	})

	-- Walls face into the room (-Z of each wall's base points inward).
	wallWithDoor(
		folder,
		origin * CFrame.new(0, 0, -D / 2) * CFrame.Angles(0, math.pi, 0),
		W,
		H,
		doorW,
		nil,
		true
	)
	wallWithDoor(folder, origin * CFrame.new(0, 0, D / 2), W, H, doorW, -8)
	windowWall(folder, origin * CFrame.new(-W / 2, 0, 0) * CFrame.Angles(0, -math.pi / 2, 0), D, H, doorW)
	SciFiKit.wall(
		folder,
		origin * CFrame.new(W / 2, 0, 0) * CFrame.Angles(0, math.pi / 2, 0),
		D,
		H,
		nil,
		WALL_OPTIONS
	)

	-- Warm light over the front and back doors.
	warmLight(
		folder,
		(origin * CFrame.new(0, CoilStation.DOOR_HEIGHT + 3, -D / 2 + 3)).Position,
		18,
		1.6,
		GAIN_HALL
	)
	warmLight(
		folder,
		(origin * CFrame.new(-8, CoilStation.DOOR_HEIGHT + 3, D / 2 - 3)).Position,
		18,
		1.6,
		GAIN_HALL
	)

	-- Hero reactor near the front (first thing you see from the corridor),
	-- two coils behind it.
	SciFiKit.reactor(
		folder,
		origin * CFrame.new(0, 0, -16),
		20,
		3,
		{ color = ENERGY_LIGHT, range = 28, brightness = 2.1 * ENERGY_GAIN, crownShadows = false }
	)
	SciFiKit.coil(
		folder,
		origin * CFrame.new(-14, 0, 14),
		17,
		2.8,
		{ color = ENERGY_LIGHT, range = 18, brightness = 1.6 * ENERGY_GAIN, shadows = true }
	)
	SciFiKit.coil(
		folder,
		origin * CFrame.new(10, 0, 22),
		17,
		2.8,
		{ color = ENERGY_LIGHT, range = 18, brightness = 1.6 * ENERGY_GAIN, shadows = false }
	)
	-- Keep-clear box around the reactor only (the coils lose theirs).
	for _, c in { { 0, -16, 9 } } do
		local center = (origin * CFrame.new(c[1], 0, c[2])).Position
		local r = c[3]
		local corners = {
			center + Vector3.new(-r, 0, -r),
			center + Vector3.new(r, 0, -r),
			center + Vector3.new(r, 0, r),
			center + Vector3.new(-r, 0, r),
		}
		for i = 1, 4 do
			SciFiKit.floorLine(folder, corners[i], corners[i % 4 + 1], 0.5)
		end
	end
	-- Walk lane down the middle-left.
	SciFiKit.floorLine(
		folder,
		(origin * CFrame.new(-4, 0, -D / 2 + 2)).Position,
		(origin * CFrame.new(-4, 0, D / 2 - 2)).Position,
		0.21, -- 60 % width
		C.OffWhite
	)

	-- Catwalk along the right wall with a ramp at the back.
	local ch = CoilStation.CATWALK_HEIGHT
	local cwWidth = 7
	local cwX = W / 2 - cwWidth / 2
	local walkStart, walkEnd = -D / 2 + 2, D / 2 - 22
	local deck = part(
		folder,
		"Catwalk",
		Vector3.new(cwWidth, 0.8, walkEnd - walkStart),
		origin * CFrame.new(cwX, ch - 0.4, (walkStart + walkEnd) / 2),
		C.Navy,
		Enum.Material.DiamondPlate
	)
	deck.CastShadow = true
	SciFiKit.railing(
		folder,
		(origin * CFrame.new(cwX - cwWidth / 2 + 0.2, ch, walkStart)).Position,
		(origin * CFrame.new(cwX - cwWidth / 2 + 0.2, ch, walkEnd)).Position
	)
	-- Support legs and a glow strip under the deck edge.
	for z = walkStart + 6, walkEnd - 2, 12 do
		part(
			folder,
			"Leg",
			Vector3.new(0.8, ch - 0.8, 0.8),
			origin * CFrame.new(cwX - cwWidth / 2 + 0.6, (ch - 0.8) / 2, z),
			C.Steel
		)
	end
	SciFiKit.glow(
		folder,
		"CatwalkEdge",
		Vector3.new(0.075, 0.1, walkEnd - walkStart), -- half size: it only marks the edge
		origin * CFrame.new(cwX - cwWidth / 2 - 0.05, ch - 0.7, (walkStart + walkEnd) / 2),
		C.Hazard
	)
	-- Warm practicals under the catwalk.
	for _, z in { -30, -6, 18 } do
		SciFiKit.lamp(folder, "CatwalkLamp", (origin * CFrame.new(cwX - 1.5, 9, z)).Position, {
			color = LC.WarmPractical,
			range = 14,
			brightness = 1.0 * GAIN_HALL,
		})
	end
	-- Ramp: from the floor at the back up to the catwalk's end.
	local rampLength = 18
	local rampStart = (origin * CFrame.new(cwX, 0, walkEnd + rampLength)).Position
	local rampEnd = (origin * CFrame.new(cwX, ch, walkEnd)).Position
	local mid = (rampStart + rampEnd) / 2
	local length = (rampEnd - rampStart).Magnitude
	part(
		folder,
		"Ramp",
		Vector3.new(cwWidth, 0.8, length + 0.6),
		CFrame.lookAt(mid, rampEnd) * CFrame.new(0, -0.4, 0),
		C.Navy,
		Enum.Material.DiamondPlate
	)

	-- Ducts under the ceiling and pipe runs on the left wall.
	local function at(x: number, y: number, z: number): Vector3
		return (origin * CFrame.new(x, y, z)).Position
	end
	SciFiKit.duct(
		folder,
		{ at(-24, H - 4, -D / 2 + 2), at(-24, H - 4, 20), at(6, H - 4, 20), at(6, H - 4, D / 2 - 2) },
		2.6,
		C.DuctAccent -- the one muted-teal duct run of the hall
	)
	SciFiKit.duct(folder, { at(18, H - 3.5, -D / 2 + 2), at(18, H - 3.5, -10), at(0, H - 3.5, -10) }, 2)
	for k, y in { 15, 16.2, 17.4 } do
		SciFiKit.pipe(folder, {
			at(-W / 2 + 1.6, y, -D / 2 + 1),
			at(-W / 2 + 1.6, y, -8),
			at(-W / 2 + 1.6 + k * 0.1, y, D / 2 - 1),
		}, 0.9, if k == 2 then C.Rust else C.Steel)
	end
	SciFiKit.cables(folder, at(-W / 2 + 2, 19, -30), at(-W / 2 + 2, 19, -6), 2.5, 3)
	SciFiKit.cables(folder, at(W / 2 - 2, 20, 0), at(W / 2 - 2, 20, 26), 3, 4)

	-- Vents and warning signs on the walls.
	for _, z in { -30, -6, 18 } do
		SciFiKit.vent(folder, CFrame.new(at(W / 2 - 1.1, 18, z)) * CFrame.Angles(0, math.pi / 2, 0), 4)
	end
	SciFiKit.warningSign(folder, CFrame.new(at(-7.5, 6, -D / 2 + 0.6)))
	SciFiKit.warningSign(folder, CFrame.new(at(7.5, 6, -D / 2 + 0.6)))
	SciFiKit.warningSign(folder, CFrame.new(at(-W / 2 + 0.6, 6, 10)) * CFrame.Angles(0, -math.pi / 2, 0))

	-- Cover.
	SciFiKit.crate(folder, origin * CFrame.new(-20, 0, -30))
	SciFiKit.crate(folder, origin * CFrame.new(-15, 0, -33), Vector3.new(4, 3, 4), C.Band)
	SciFiKit.crate(folder, origin * CFrame.new(-20, 4, -30), Vector3.new(4, 3, 4))
	SciFiKit.crate(folder, origin * CFrame.new(8, 0, 2), Vector3.new(6, 4, 4))
	SciFiKit.crate(folder, origin * CFrame.new(14, 0, 4), Vector3.new(4, 3, 4), C.Band)
	SciFiKit.crate(folder, origin * CFrame.new(21, 0, -20), Vector3.new(5, 5, 5))
	SciFiKit.crate(folder, origin * CFrame.new(21, 5, -20), Vector3.new(4, 4, 4), C.Band) -- mantle up to the catwalk
	SciFiKit.crate(folder, origin * CFrame.new(-22, 0, 36), Vector3.new(6, 4, 5))
	SciFiKit.crate(folder, origin * CFrame.new(-4, 0, 38), Vector3.new(4, 3, 4))
	SciFiKit.console(folder, origin * CFrame.new(-6, 0, -26) * CFrame.Angles(0, math.pi, 0), 6)
	SciFiKit.console(folder, origin * CFrame.new(-24, 0, 22) * CFrame.Angles(0, -math.pi / 2, 0), 5)
end

local function controlRoom(folder: Instance, origin: CFrame)
	-- Annex on the left side, door shared with the hall's left wall.
	local W, D, H = 20, 30, 13
	local center = origin * CFrame.new(-CoilStation.WIDTH / 2 - W / 2 - 1, 0, 0)
	SciFiKit.floor(folder, center, W, D, 5)
	-- Four fixtures. The ceiling is 13 studs up, so ranges must clear that (the first
	-- version used 14/18 and left the room black): a warm desk practical over the middle
	-- console (shadows on), a cool work light by the back door, and two neutral fills
	-- over the other consoles.
	local function roomSpot(
		x: number,
		z: number,
		color: Color3,
		range: number,
		brightness: number,
		shadows: boolean
	)
		return {
			position = Vector2.new(x, z),
			kind = "Spot",
			color = color,
			range = range,
			brightness = brightness * GAIN_CONTROL,
			angle = 100,
			shadows = shadows,
		}
	end
	SciFiKit.ceiling(folder, center * CFrame.new(0, H, 0), W, D, 10, {
		fixtures = {
			roomSpot(-5, 0, LC.WarmPractical, 28, 1.6, true),
			roomSpot(0, 11, LC.WorkCool, 30, 1.7, false),
			roomSpot(-5, -9, LC.Neutral, 26, 1.3, false),
			roomSpot(2, -3, LC.WorkCool, 26, 1.2, false),
		},
	})
	SciFiKit.wall(
		folder,
		center * CFrame.new(0, 0, -D / 2) * CFrame.Angles(0, math.pi, 0),
		W,
		H,
		6,
		WALL_OPTIONS
	)
	SciFiKit.wall(
		folder,
		center * CFrame.new(-W / 2, 0, 0) * CFrame.Angles(0, -math.pi / 2, 0),
		D,
		H,
		6,
		WALL_OPTIONS
	)
	-- Back wall gets an outside door so the room is a second way in.
	wallWithDoor(folder, center * CFrame.new(0, 0, D / 2), W, H, 6, nil, true)
	for _, z in { -9, 0, 9 } do
		SciFiKit.console(folder, center * CFrame.new(-W / 2 + 3, 0, z) * CFrame.Angles(0, -math.pi / 2, 0), 6)
	end
	SciFiKit.crate(folder, center * CFrame.new(5, 0, -10), Vector3.new(4, 3, 4))
	-- Big status screen on the end wall.
	local screen = SciFiKit.glow(
		folder,
		"StatusScreen",
		Vector3.new(7, 3, 0.15), -- smaller and calmer: it was most of the 'loud' share of the shot
		center * CFrame.new(0, 8, -D / 2 + 0.7),
		Color3.fromRGB(200, 120, 52)
	)
	SciFiKit.light(screen, "SurfaceLight", screen.Color, 14, 0.9, Enum.NormalId.Back).Shadows = false
end

--[[
	Builds the station with its hall floor center at `origin` (world CFrame).
	Returns the folder and a spawn point near the front door (outside).
]]
function CoilStation.build(parent: Instance, origin: CFrame): (Folder, Vector3)
	local folder = Instance.new("Folder")
	folder.Name = "CoilStation"

	-- Ground apron around the building.
	part(
		folder,
		"Apron",
		Vector3.new(CoilStation.WIDTH + 80, 2, CoilStation.DEPTH + 80 + CoilStation.CORRIDOR_LENGTH * 2),
		origin * CFrame.new(-10, -2, 0),
		C.Concrete,
		Enum.Material.Concrete
	)
	hall(folder, origin)
	controlRoom(folder, origin)
	corridor(folder, origin)

	-- Interior light profile while the camera is inside.
	local W, D, H = CoilStation.WIDTH, CoilStation.DEPTH, CoilStation.HEIGHT
	LightingZones.makeZone(
		folder,
		"HallZone",
		origin * CFrame.new(0, H / 2, 0),
		Vector3.new(W - 1, H, D - 1),
		"ReactorHall"
	)
	LightingZones.makeZone(
		folder,
		"ControlZone",
		origin * CFrame.new(-W / 2 - 11, 6.5, 0),
		Vector3.new(20, 13, 30),
		"ControlRoom"
	)

	folder.Parent = parent
	local arrival = (origin * CFrame.new(0, 4, -CoilStation.DEPTH / 2 - CoilStation.CORRIDOR_LENGTH - 14)).Position
	return folder, arrival
end

return CoilStation
