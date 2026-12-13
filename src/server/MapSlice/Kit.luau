--[[
	Kit

	A modular greybox building kit. Every building made with it shares the
	same measurements, so the movement and gunplay feel consistent across the
	map (the research doc's "modular kits" rule):

	  Floor height     12 studs (~3.4 m), floor slab 1 stud
	  Door opening     6 wide x 8 high
	  Window opening   4 wide, sill at 3.5 studs (vaultable), top at 7.5
	  Roof parapet     3 studs (crouch-height cover, mantle-able)
	  Ramps            ~35° (walkable limit is ~45°)

	Buildings are hollow with real interiors: a ramp along the left wall
	connects every floor and the roof. All walls are 1 stud thick.
	The 12-stud roof of a one-storey building is inside the climb cap
	(~21 studs), so players can climb onto it from outside.

	Coordinates inside a building: origin at the ground-floor center, -Z is
	the front (where the main door is), +X is the right side.
]]

local Kit = {}

Kit.FLOOR_HEIGHT = 12
Kit.SLAB = 1
Kit.WALL = 1
Kit.DOOR_WIDTH = 6
Kit.DOOR_HEIGHT = 8
Kit.WINDOW_WIDTH = 4
Kit.WINDOW_SILL = 3.5
Kit.WINDOW_TOP = 7.5
Kit.PARAPET = 3
Kit.RAMP_WIDTH = 5

export type Side = "front" | "back" | "left" | "right"

export type BuildingSpec = {
	name: string,
	width: number, -- Along X.
	depth: number, -- Along Z. At least 22 for the ramp to fit.
	floors: number,
	wallColor: Color3,
	wallMaterial: Enum.Material?,
	trimColor: Color3?,
	roofColor: Color3?,
	doors: { Side }?, -- Ground-floor doors, centered on each listed side. Default: front.
	windows: boolean?, -- Window openings on every side, every floor. Default true.
	roofAccess: boolean?, -- Ramp up through the roof. Default true.
}

local function newPart(
	parent: Instance,
	name: string,
	size: Vector3,
	cframe: CFrame,
	color: Color3,
	material: Enum.Material?
): Part
	local part = Instance.new("Part")
	part.Name = name
	part.Anchored = true
	part.CanTouch = false
	part.Size = size
	part.CFrame = cframe
	part.Color = color
	part.Material = material or Enum.Material.SmoothPlastic
	part.TopSurface = Enum.SurfaceType.Smooth
	part.BottomSurface = Enum.SurfaceType.Smooth
	part.Parent = parent
	return part
end
Kit.newPart = newPart

-- A slab whose top surface runs from a to b (world points), width across.
function Kit.ramp(
	parent: Instance,
	name: string,
	a: Vector3,
	b: Vector3,
	width: number,
	color: Color3,
	material: Enum.Material?
)
	local thickness = 1
	local length = (b - a).Magnitude
	local mid = (a + b) / 2
	local cframe = CFrame.lookAt(mid, b) * CFrame.new(0, -thickness / 2, 0)
	return newPart(parent, name, Vector3.new(width, thickness, length + 0.4), cframe, color, material)
end

type Opening = { center: number, width: number, bottom: number, top: number }

--[[
	One flat wall of `length` x `height`, lying along its local X axis,
	with rectangular holes cut out. Built from solid strips: full-height
	pieces between openings, and pieces above/below each opening.
	`frame` is the wall's center at its base; local X runs along the wall.
]]
local function wallWithOpenings(
	parent: Instance,
	name: string,
	frame: CFrame,
	length: number,
	height: number,
	openings: { Opening },
	color: Color3,
	material: Enum.Material?
)
	table.sort(openings, function(a, b)
		return a.center < b.center
	end)
	local t = Kit.WALL
	local cursor = -length / 2
	local function solid(x0: number, x1: number, y0: number, y1: number)
		if x1 - x0 < 0.05 or y1 - y0 < 0.05 then
			return
		end
		local cx = (x0 + x1) / 2
		local cy = (y0 + y1) / 2
		newPart(
			parent,
			name,
			Vector3.new(x1 - x0, y1 - y0, t),
			frame * CFrame.new(cx, cy, 0),
			color,
			material
		)
	end
	for _, opening in openings do
		local left = opening.center - opening.width / 2
		local right = opening.center + opening.width / 2
		solid(cursor, left, 0, height)
		solid(left, right, 0, opening.bottom)
		solid(left, right, opening.top, height)
		cursor = right
	end
	solid(cursor, length / 2, 0, height)
end

-- Evenly spaced window centers along a wall, skipping a door in the middle.
local function windowCenters(length: number, hasDoor: boolean): { number }
	local centers = {}
	local spacing = 10
	local count = math.max(1, math.floor((length - 4) / spacing))
	for i = 1, count do
		local c = (i - (count + 1) / 2) * spacing
		if not (hasDoor and math.abs(c) < Kit.DOOR_WIDTH / 2 + Kit.WINDOW_WIDTH / 2 + 1) then
			table.insert(centers, c)
		end
	end
	return centers
end

--[[
	Builds a building at `base` (a CFrame at ground level, building center).
	Returns the Model.
]]
function Kit.building(parent: Instance, base: CFrame, spec: BuildingSpec): Model
	local model = Instance.new("Model")
	model.Name = spec.name

	local w, d = spec.width, spec.depth
	local fh = Kit.FLOOR_HEIGHT
	local wallMaterial = spec.wallMaterial or Enum.Material.Concrete
	local trimColor = spec.trimColor or Color3.fromRGB(236, 120, 40)
	local roofColor = spec.roofColor or Color3.fromRGB(64, 98, 132)
	local doors = spec.doors or { "front" }
	local windows = if spec.windows == nil then true else spec.windows
	local roofAccess = if spec.roofAccess == nil then true else spec.roofAccess
	local slabColor = Color3.fromRGB(120, 116, 110)

	local hasDoor: { [string]: boolean } = {}
	for _, side in doors do
		hasDoor[side] = true
	end

	-- Ground slab (sits slightly into the terrain to hide gaps).
	newPart(
		model,
		"Foundation",
		Vector3.new(w + 2, 2, d + 2),
		base * CFrame.new(0, -1, 0),
		slabColor,
		Enum.Material.Concrete
	)

	-- Ramp footprint along the left wall, running from front (-Z) to back.
	local rampLength = fh / math.tan(math.rad(35))
	local rampX = -w / 2 + Kit.WALL + Kit.RAMP_WIDTH / 2
	local rampZ0 = -d / 2 + Kit.WALL + 2
	local rampZ1 = rampZ0 + rampLength
	local holeX1 = -w / 2 + Kit.WALL + Kit.RAMP_WIDTH + 0.5

	-- Sides: frame at the wall's base center, local X along the wall.
	local sides: { { side: Side, frame: CFrame, length: number } } = {
		{ side = "front", frame = CFrame.new(0, 0, -d / 2 + Kit.WALL / 2), length = w },
		{ side = "back", frame = CFrame.new(0, 0, d / 2 - Kit.WALL / 2), length = w },
		{
			side = "left",
			frame = CFrame.new(-w / 2 + Kit.WALL / 2, 0, 0) * CFrame.Angles(0, math.rad(90), 0),
			length = d - 2 * Kit.WALL,
		},
		{
			side = "right",
			frame = CFrame.new(w / 2 - Kit.WALL / 2, 0, 0) * CFrame.Angles(0, math.rad(90), 0),
			length = d - 2 * Kit.WALL,
		},
	}

	for floor = 0, spec.floors - 1 do
		local y = floor * fh
		for _, info in sides do
			local openings: { Opening } = {}
			local door = floor == 0 and hasDoor[info.side]
			if door then
				table.insert(
					openings,
					{ center = 0, width = Kit.DOOR_WIDTH, bottom = 0, top = Kit.DOOR_HEIGHT }
				)
			end
			-- No windows on the left wall where the ramp runs.
			if windows and info.side ~= "left" then
				for _, c in windowCenters(info.length, door) do
					table.insert(openings, {
						center = c,
						width = Kit.WINDOW_WIDTH,
						bottom = Kit.WINDOW_SILL,
						top = Kit.WINDOW_TOP,
					})
				end
			end
			wallWithOpenings(
				model,
				"Wall",
				base * CFrame.new(0, y, 0) * info.frame,
				info.length,
				fh,
				openings,
				spec.wallColor,
				wallMaterial
			)
		end

		-- Ramp from this floor to the next (or to the roof).
		local isTop = floor == spec.floors - 1
		if not isTop or roofAccess then
			Kit.ramp(
				model,
				"Ramp",
				(base * CFrame.new(rampX, y + 0.05, rampZ0)).Position,
				(base * CFrame.new(rampX, y + fh, rampZ1)).Position,
				Kit.RAMP_WIDTH,
				slabColor,
				Enum.Material.DiamondPlate
			)
		end

		-- Ceiling slab above this floor, with a hole over the ramp.
		local slabY = y + fh - Kit.SLAB / 2
		local isRoof = isTop
		local hole = not isTop or roofAccess
		local slabColorHere = if isRoof then roofColor else slabColor
		local slabMaterial = if isRoof then Enum.Material.Metal else Enum.Material.Concrete
		if hole then
			-- Main slab right of the hole strip.
			local mainWidth = w / 2 - holeX1
			newPart(
				model,
				"Slab",
				Vector3.new(mainWidth, Kit.SLAB, d),
				base * CFrame.new(holeX1 + mainWidth / 2, slabY, 0),
				slabColorHere,
				slabMaterial
			)
			-- Strip over the ramp, behind and in front of the hole.
			local stripWidth = holeX1 + w / 2
			local stripX = -w / 2 + stripWidth / 2
			local backLength = d / 2 - rampZ1
			if backLength > 0.1 then
				newPart(
					model,
					"Slab",
					Vector3.new(stripWidth, Kit.SLAB, backLength),
					base * CFrame.new(stripX, slabY, rampZ1 + backLength / 2),
					slabColorHere,
					slabMaterial
				)
			end
			local frontLength = rampZ0 - 2 + d / 2
			if frontLength > 0.1 then
				newPart(
					model,
					"Slab",
					Vector3.new(stripWidth, Kit.SLAB, frontLength),
					base * CFrame.new(stripX, slabY, -d / 2 + frontLength / 2),
					slabColorHere,
					slabMaterial
				)
			end
		else
			newPart(
				model,
				"Slab",
				Vector3.new(w, Kit.SLAB, d),
				base * CFrame.new(0, slabY, 0),
				slabColorHere,
				slabMaterial
			)
		end
	end

	-- Trim band under the roof (accent color helps read buildings at a distance).
	local roofY = spec.floors * fh
	newPart(model, "Trim", Vector3.new(w + 0.4, 1, d + 0.4), base * CFrame.new(0, roofY - 1.5, 0), trimColor)

	-- Parapet around the roof: low cover.
	local p = Kit.PARAPET
	newPart(
		model,
		"Parapet",
		Vector3.new(w, p, 1),
		base * CFrame.new(0, roofY + p / 2, -d / 2 + 0.5),
		spec.wallColor,
		wallMaterial
	)
	newPart(
		model,
		"Parapet",
		Vector3.new(w, p, 1),
		base * CFrame.new(0, roofY + p / 2, d / 2 - 0.5),
		spec.wallColor,
		wallMaterial
	)
	newPart(
		model,
		"Parapet",
		Vector3.new(1, p, d - 2),
		base * CFrame.new(-w / 2 + 0.5, roofY + p / 2, 0),
		spec.wallColor,
		wallMaterial
	)
	newPart(
		model,
		"Parapet",
		Vector3.new(1, p, d - 2),
		base * CFrame.new(w / 2 - 0.5, roofY + p / 2, 0),
		spec.wallColor,
		wallMaterial
	)

	model.Parent = parent
	return model
end

-- Simple solid props.
function Kit.crate(parent: Instance, cframe: CFrame, size: number?)
	local s = size or 4
	return newPart(
		parent,
		"Crate",
		Vector3.new(s, s, s),
		cframe * CFrame.new(0, s / 2, 0),
		Color3.fromRGB(146, 104, 70),
		Enum.Material.WoodPlanks
	)
end

function Kit.container(parent: Instance, cframe: CFrame, color: Color3?)
	return newPart(
		parent,
		"Container",
		Vector3.new(20, 8.5, 8),
		cframe * CFrame.new(0, 4.25, 0),
		color or Color3.fromRGB(64, 98, 132),
		Enum.Material.CorrodedMetal
	)
end

function Kit.cylinder(
	parent: Instance,
	name: string,
	position: Vector3,
	radius: number,
	height: number,
	color: Color3,
	material: Enum.Material?
)
	-- Cylinders in Roblox run along X, so rotate to stand them up.
	local part = newPart(
		parent,
		name,
		Vector3.new(height, radius * 2, radius * 2),
		CFrame.new(position + Vector3.new(0, height / 2, 0)) * CFrame.Angles(0, 0, math.rad(90)),
		color,
		material
	)
	part.Shape = Enum.PartType.Cylinder
	return part
end

function Kit.lowWall(parent: Instance, cframe: CFrame, length: number, height: number?, color: Color3?)
	local h = height or 3.5
	return newPart(
		parent,
		"LowWall",
		Vector3.new(length, h, 1.5),
		cframe * CFrame.new(0, h / 2, 0),
		color or Color3.fromRGB(176, 168, 152),
		Enum.Material.Concrete
	)
end

return Kit
