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

	Fights: close range around the coils and crates, mid range down the hall,
	height advantage from the catwalk (reachable by ramp or a mantle from the
	crates). Three ways in: front, back and through the control room.

	Lighting: cool blue-white from ceiling fixtures and wall strips, strong
	blue from the coils, and a few warm orange lights at the doors and in the
	control room for contrast.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local LightingZones = require(ReplicatedStorage.Shared.Graphics.LightingZones)
local SciFiKit = require(script.Parent.SciFiKit)

local C = SciFiKit.Colors
local part = SciFiKit.part

local CoilStation = {}

CoilStation.WIDTH = 64 -- X
CoilStation.DEPTH = 96 -- Z
CoilStation.HEIGHT = 24
CoilStation.DOOR_WIDTH = 10
CoilStation.DOOR_HEIGHT = 11
CoilStation.CATWALK_HEIGHT = 10

local function warmLight(parent: Instance, position: Vector3, range: number, brightness: number)
	local anchor = SciFiKit.detail(parent, "WarmLight", Vector3.one * 0.2, CFrame.new(position), C.Orange)
	anchor.Transparency = 1
	SciFiKit.light(anchor, "PointLight", Color3.fromRGB(255, 150, 70), range, brightness)
end

-- A wall with a centered door opening (or none if doorWidth is nil).
local function wallWithDoor(
	parent: Instance,
	base: CFrame,
	length: number,
	height: number,
	doorWidth: number?,
	doorOffset: number?
)
	if not doorWidth then
		SciFiKit.wall(parent, base, length, height)
		return
	end
	local offset = doorOffset or 0
	local doorHeight = CoilStation.DOOR_HEIGHT
	local leftLength = length / 2 + offset - doorWidth / 2 - 1.4
	local rightLength = length / 2 - offset - doorWidth / 2 - 1.4
	SciFiKit.wall(parent, base * CFrame.new(-length / 2 + leftLength / 2, 0, 0), leftLength, height)
	SciFiKit.wall(parent, base * CFrame.new(length / 2 - rightLength / 2, 0, 0), rightLength, height)
	-- Above the door.
	local above = height - doorHeight - 1.4
	part(
		parent,
		"OverDoor",
		Vector3.new(doorWidth + 2.8, above, 1),
		base * CFrame.new(offset, doorHeight + 1.4 + above / 2, 0.5),
		C.Steel
	)
	SciFiKit.detail(
		parent,
		"OverDoorPanel",
		Vector3.new(doorWidth + 2, above - 1, 0.3),
		base * CFrame.new(offset, doorHeight + 1.4 + above / 2, -0.15),
		C.PanelInset
	)
	SciFiKit.doorFrame(parent, base * CFrame.new(offset, 0, -0.5), doorWidth, doorHeight)
end

local function hall(folder: Instance, origin: CFrame)
	local W, D, H = CoilStation.WIDTH, CoilStation.DEPTH, CoilStation.HEIGHT
	local doorW = CoilStation.DOOR_WIDTH

	SciFiKit.floor(folder, origin, W, D, 8)
	SciFiKit.ceiling(folder, origin * CFrame.new(0, H, 0), W, D, 12)

	-- Walls face into the room (-Z of each wall's base points inward).
	wallWithDoor(folder, origin * CFrame.new(0, 0, -D / 2) * CFrame.Angles(0, math.pi, 0), W, H, doorW)
	wallWithDoor(folder, origin * CFrame.new(0, 0, D / 2), W, H, doorW, -8)
	wallWithDoor(
		folder,
		origin * CFrame.new(-W / 2, 0, 0) * CFrame.Angles(0, -math.pi / 2, 0),
		D,
		H,
		doorW,
		0
	)
	SciFiKit.wall(folder, origin * CFrame.new(W / 2, 0, 0) * CFrame.Angles(0, math.pi / 2, 0), D, H)

	-- Warm light over the front and back doors.
	warmLight(folder, (origin * CFrame.new(0, CoilStation.DOOR_HEIGHT + 3, -D / 2 + 3)).Position, 18, 1.6)
	warmLight(folder, (origin * CFrame.new(-8, CoilStation.DOOR_HEIGHT + 3, D / 2 - 3)).Position, 18, 1.6)

	-- Coils: one big one near the front, two behind it.
	SciFiKit.coil(folder, origin * CFrame.new(0, 0, -16), 20, 3.4)
	SciFiKit.coil(folder, origin * CFrame.new(-14, 0, 14), 17, 2.8)
	SciFiKit.coil(folder, origin * CFrame.new(10, 0, 22), 17, 2.8)
	-- Keep-clear lines around the coils.
	for _, c in { { 0, -16, 7 }, { -14, 14, 6 }, { 10, 22, 6 } } do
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
		0.35,
		C.LampWhite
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
		Vector3.new(0.15, 0.2, walkEnd - walkStart),
		origin * CFrame.new(cwX - cwWidth / 2 - 0.05, ch - 0.7, (walkStart + walkEnd) / 2)
	)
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
		2.6
	)
	SciFiKit.duct(folder, { at(18, H - 3.5, -D / 2 + 2), at(18, H - 3.5, -10), at(0, H - 3.5, -10) }, 2)
	for k, y in { 15, 16.2, 17.4 } do
		SciFiKit.pipe(folder, {
			at(-W / 2 + 1.6, y, -D / 2 + 1),
			at(-W / 2 + 1.6, y, -8),
			at(-W / 2 + 1.6 + k * 0.1, y, D / 2 - 1),
		}, 0.9, if k == 2 then C.Band else C.Steel)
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
	SciFiKit.ceiling(folder, center * CFrame.new(0, H, 0), W, D, 10)
	SciFiKit.wall(folder, center * CFrame.new(0, 0, -D / 2) * CFrame.Angles(0, math.pi, 0), W, H, 6)
	SciFiKit.wall(folder, center * CFrame.new(-W / 2, 0, 0) * CFrame.Angles(0, -math.pi / 2, 0), D, H, 6)
	-- Back wall gets an outside door so the room is a second way in.
	wallWithDoor(folder, center * CFrame.new(0, 0, D / 2), W, H, 6)
	for i, z in { -9, 0, 9 } do
		SciFiKit.console(folder, center * CFrame.new(-W / 2 + 3, 0, z) * CFrame.Angles(0, -math.pi / 2, 0), 6)
		if i == 2 then
			warmLight(folder, (center * CFrame.new(-2, H - 2, z)).Position, 20, 1.8)
		end
	end
	SciFiKit.crate(folder, center * CFrame.new(5, 0, -10), Vector3.new(4, 3, 4))
	-- Big status screen on the end wall.
	local screen = SciFiKit.glow(
		folder,
		"StatusScreen",
		Vector3.new(10, 4, 0.15),
		center * CFrame.new(0, 8, -D / 2 + 0.7),
		Color3.fromRGB(255, 140, 50)
	)
	SciFiKit.light(screen, "SurfaceLight", screen.Color, 14, 0.9, Enum.NormalId.Back)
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
		Vector3.new(CoilStation.WIDTH + 80, 2, CoilStation.DEPTH + 80),
		origin * CFrame.new(-10, -2, 0),
		Color3.fromRGB(70, 74, 82),
		Enum.Material.Concrete
	)
	hall(folder, origin)
	controlRoom(folder, origin)

	-- Interior light profile while the camera is inside.
	local W, D, H = CoilStation.WIDTH, CoilStation.DEPTH, CoilStation.HEIGHT
	LightingZones.makeZone(
		folder,
		"HallZone",
		origin * CFrame.new(0, H / 2, 0),
		Vector3.new(W - 1, H, D - 1),
		"Interior"
	)
	LightingZones.makeZone(
		folder,
		"ControlZone",
		origin * CFrame.new(-W / 2 - 11, 6.5, 0),
		Vector3.new(20, 13, 30),
		"Interior"
	)

	folder.Parent = parent
	local arrival = (origin * CFrame.new(0, 4, -CoilStation.DEPTH / 2 - 14)).Position
	return folder, arrival
end

return CoilStation
