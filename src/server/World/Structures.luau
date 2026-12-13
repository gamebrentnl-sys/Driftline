--[[
	Structures

	Shared building blocks for the map locations (Cinder Yard and later ones), on top of
	WorldKit: a walled building with floors, doors, windows, ramps and a parapet, catwalk
	platforms, lamps and a few machines. Everything uses the location's local frame
	(+X east, +Z north, y 0 = ground) through the `at / pt / box` helpers.

	Wall sides: "S" is the wall at z0, "N" at z1, "W" at x0, "E" at x1. A wall's thickness
	grows inward. Openings are given by their world-along-the-wall coordinate (`at` = x for
	S/N, z for W/E).
]]

local WorldKit = require(script.Parent.WorldKit)
local SciFiKit = require(script.Parent.Parent.Interior.SciFiKit)

local C = WorldKit.Colors
local part = SciFiKit.part
local detail = SciFiKit.detail
local decor = SciFiKit.decor
local glow = SciFiKit.glow
local light = SciFiKit.light

local Structures = {}

export type Rect = { x0: number, x1: number, z0: number, z1: number, glass: boolean?, level: number? }

export type Env = {
	origin: CFrame,
	at: (number, number, number, string?) -> CFrame,
	pt: (number, number, number) -> Vector3,
	box: (...any) -> Part,
}

function Structures.env(origin: CFrame): Env
	local at, pt, box = WorldKit.helpers(origin)
	return { origin = origin, at = at, pt = pt, box = box :: any }
end

-- Rectangle minus holes, as a list of rectangles (holes must not overlap each other).
local function subtract(x0: number, x1: number, z0: number, z1: number, holes: { Rect }): { Rect }
	local xs = { x0, x1 }
	for _, h in holes do
		if h.x0 > x0 and h.x0 < x1 then
			table.insert(xs, h.x0)
		end
		if h.x1 > x0 and h.x1 < x1 then
			table.insert(xs, h.x1)
		end
	end
	table.sort(xs)
	local out = {}
	for i = 1, #xs - 1 do
		local xa, xb = xs[i], xs[i + 1]
		if xb - xa > 0.05 then
			local cuts = {}
			for _, h in holes do
				if h.x0 <= xa + 0.01 and h.x1 >= xb - 0.01 then
					table.insert(cuts, h)
				end
			end
			table.sort(cuts, function(a, b)
				return a.z0 < b.z0
			end)
			local cursor = z0
			for _, h in cuts do
				if h.z0 > cursor + 0.05 then
					table.insert(out, { x0 = xa, x1 = xb, z0 = cursor, z1 = math.min(h.z0, z1) })
				end
				cursor = math.max(cursor, h.z1)
			end
			if z1 - cursor > 0.05 then
				table.insert(out, { x0 = xa, x1 = xb, z0 = cursor, z1 = z1 })
			end
		end
	end
	return out
end
Structures.subtract = subtract

-- A flat slab (top at y) with rectangular holes; glass holes get a walkable glass pane.
function Structures.slab(
	env: Env,
	parent: Instance,
	name: string,
	rect: Rect,
	y: number,
	thickness: number,
	holes: { Rect }?,
	color: Color3?,
	material: Enum.Material?
)
	local list = holes or {}
	for _, piece in subtract(rect.x0, rect.x1, rect.z0, rect.z1, list) do
		env.box(
			parent,
			name,
			piece.x0,
			piece.x1,
			y - thickness,
			y,
			piece.z0,
			piece.z1,
			color or C.ConcreteDark,
			material
		)
	end
	for _, h in list do
		if h.glass then
			local pane =
				env.box(parent, "Skylight", h.x0, h.x1, y - 0.3, y, h.z0, h.z1, C.Glass, Enum.Material.Glass)
			pane.Transparency = 0.55
			pane.CastShadow = false
		end
	end
end

-- Small cube lamp with a point light (no shadows unless asked).
function Structures.lamp(
	env: Env,
	parent: Instance,
	x: number,
	y: number,
	z: number,
	color: Color3?,
	range: number?,
	shadows: boolean?
): Part
	local col = color or C.LampWarm
	local bulb = glow(parent, "Lamp", Vector3.new(2.2, 0.35, 0.9), env.at(x, y, z), col)
	local l = light(bulb, "PointLight", col, range or 38, 1.5)
	l.Shadows = shadows == true
	detail(
		parent,
		"LampHousing",
		Vector3.new(2.8, 0.3, 1.3),
		env.at(x, y + 0.3, z),
		C.SteelDark,
		Enum.Material.Metal
	)
	return bulb
end

-- Evenly spread lamp positions inside a rectangle.
function Structures.lampGrid(
	x0: number,
	x1: number,
	z0: number,
	z1: number,
	nx: number,
	nz: number
): { { number } }
	local out = {}
	for i = 1, nx do
		for j = 1, nz do
			table.insert(out, { x0 + (x1 - x0) * (i - 0.5) / nx, z0 + (z1 - z0) * (j - 0.5) / nz })
		end
	end
	return out
end

--[[
	Walkway platform (diamond plate) with optional rails. `rails` lists the edges that get a
	rail: "S", "N", "W", "E" (S = z0 edge). `y` is the walking surface.
]]
function Structures.catwalk(
	env: Env,
	parent: Instance,
	rect: Rect,
	y: number,
	rails: { any }?,
	color: Color3?
): Model
	local m = WorldKit.model(parent, "Catwalk")
	local t = 0.8
	env.box(
		m,
		"Deck",
		rect.x0,
		rect.x1,
		y - t,
		y,
		rect.z0,
		rect.z1,
		color or C.SteelDark,
		Enum.Material.DiamondPlate
	)
	-- Underside beams.
	local nBeams = math.max(2, math.floor((rect.x1 - rect.x0) / 12))
	for i = 0, nBeams do
		local x = rect.x0 + (rect.x1 - rect.x0) * i / nBeams
		detail(
			m,
			"Joist",
			Vector3.new(0.5, 1.2, rect.z1 - rect.z0),
			env.at(x, y - t - 0.6, (rect.z0 + rect.z1) / 2),
			C.Steel,
			Enum.Material.Metal
		)
	end
	-- A rail entry is an edge name or { edge, from, to } (from/to along the edge's axis, local studs).
	for _, entry in rails or {} do
		local edge = if type(entry) == "table" then entry[1] else entry
		local a, b
		if edge == "S" or edge == "N" then
			local z = if edge == "S" then rect.z0 + 0.2 else rect.z1 - 0.2
			local from = if type(entry) == "table" then entry[2] else rect.x0
			local to = if type(entry) == "table" then entry[3] else rect.x1
			a, b = env.pt(from, y, z), env.pt(to, y, z)
		else
			local x = if edge == "W" then rect.x0 + 0.2 else rect.x1 - 0.2
			local from = if type(entry) == "table" then entry[2] else rect.z0
			local to = if type(entry) == "table" then entry[3] else rect.z1
			a, b = env.pt(x, y, from), env.pt(x, y, to)
		end
		SciFiKit.railing(m, a, b, 3.5)
	end
	return m
end

-- Vertical support columns under a deck, every `spacing` studs along x.
function Structures.supports(
	env: Env,
	parent: Instance,
	x0: number,
	x1: number,
	z: number,
	yTop: number,
	spacing: number,
	yBottom: number?
)
	local count = math.max(1, math.floor((x1 - x0) / spacing))
	for i = 0, count do
		local x = x0 + (x1 - x0) * i / count
		local bottom = yBottom or 0
		part(
			parent,
			"Support",
			Vector3.new(1, yTop - bottom, 1),
			env.at(x, bottom + (yTop - bottom) / 2, z),
			C.SteelDark,
			Enum.Material.Metal
		)
	end
end

--[[
	A walled building. Options (all local studs):
	  parent, name, x0, x1, z0, z1, floors (storeys), floorHeight (12), baseY (0), thickness (1)
	  color, material, roofColor
	  openings = { { side, at, floor?, width?, bottom?, top? } }        doors default 6 x 8
	  windows  = { { side, floors = { 0, 1 }, spacing, width, from?, to? } }   ribbon windows
	  ramps    = { { a = {x, z}, b = {x, z}, width, level } }   climbs from floor `level` to `level + 1`
	  holes    = { Rect with level }                            extra holes in the slab of that level
	  slabLevels = { 1, 2, 3 }  levels that get a slab (default: all, the last one is the roof)
	  parapet  = studs (default 3, 0 = none)
	  lamps    = { { x, z, floor?, shadows? } }  ceiling lamps
	Returns the model and the list of slab tops.
]]
function Structures.building(env: Env, o: { [string]: any }): Model
	local fh = o.floorHeight or 12
	local t = o.thickness or 1
	local baseY = o.baseY or 0
	local floors: number = o.floors
	local x0, x1, z0, z1 = o.x0, o.x1, o.z0, o.z1
	local cx, cz = (x0 + x1) / 2, (z0 + z1) / 2
	local m = WorldKit.model(o.parent, o.name)
	local color = o.color or C.Concrete
	local material = o.material or Enum.Material.Concrete

	-- Openings grouped by side and floor, in wall coordinates.
	local grouped: { [string]: { WorldKit.Opening } } = {}
	local function add(side: string, floor: number, at: number, width: number, bottom: number, top: number)
		local center
		if side == "S" then
			center = at - cx
		elseif side == "N" then
			center = -(at - cx)
		elseif side == "W" then
			center = -(at - cz)
		else
			center = at - cz
		end
		local key = side .. floor
		grouped[key] = grouped[key] or {}
		table.insert(grouped[key], { center = center, width = width, bottom = bottom, top = top })
	end
	for _, op in o.openings or {} do
		add(op.side, op.floor or 0, op.at, op.width or 6, op.bottom or 0, op.top or 8)
	end
	for _, w in o.windows or {} do
		local from = w.from or ((w.side == "S" or w.side == "N") and x0 + 8 or z0 + 8)
		local to = w.to or ((w.side == "S" or w.side == "N") and x1 - 8 or z1 - 8)
		local pos = from
		while pos <= to + 0.01 do
			-- Skip windows that would overlap a door on this wall.
			for _, floor in w.floors do
				local clash = false
				for _, g in grouped[w.side .. floor] or {} do
					local gAt = if w.side == "S" or w.side == "E" then g.center else -g.center
					local gWorld = if w.side == "S" or w.side == "N" then cx + gAt else cz + gAt
					if math.abs(gWorld - pos) < (g.width + w.width) / 2 + 1.5 then
						clash = true
					end
				end
				if not clash then
					add(w.side, floor, pos, w.width, w.bottom or WorldKit.WINDOW_SILL, w.top or 9)
				end
			end
			pos += w.spacing
		end
	end

	for f = 0, floors - 1 do
		local y = baseY + f * fh
		local length = x1 - x0
		local depth = z1 - z0 - 2 * t
		local sides = {
			S = { base = env.at(cx, y, z0, "S"), length = length },
			N = { base = env.at(cx, y, z1, "N"), length = length },
			W = { base = env.at(x0, y, cz, "W"), length = depth },
			E = { base = env.at(x1, y, cz, "E"), length = depth },
		}
		for side, s in sides do
			if not (o.skipSides and o.skipSides[side]) then
				WorldKit.wall(m, s.base, s.length, fh, t, grouped[side .. f], {
					name = side .. "Wall" .. f,
					noCap = true,
					color = color,
					material = material,
					footHeight = if f == 0 then 2.5 else 0.8,
					jointSpacing = o.jointSpacing or 10,
					streaks = 0,
				})
			end
		end
	end

	-- Ramps and their holes.
	local ramps = o.ramps or {}
	local holesByLevel: { [number]: { Rect } } = {}
	local function addHole(level: number, h: Rect)
		holesByLevel[level] = holesByLevel[level] or {}
		table.insert(holesByLevel[level], h)
	end
	for i, r in ramps do
		local ya = baseY + r.level * fh
		WorldKit.ramp(m, env.pt(r.a[1], ya, r.a[2]), env.pt(r.b[1], ya + fh, r.b[2]), r.width, {
			name = "Ramp" .. i,
			color = C.SteelDark,
			noNosing = o.noNosing,
		})
		local half = r.width / 2 + 0.4
		local rx0, rx1 = math.min(r.a[1], r.b[1]), math.max(r.a[1], r.b[1])
		local rz0, rz1 = math.min(r.a[2], r.b[2]), math.max(r.a[2], r.b[2])
		if rx1 - rx0 < 0.1 then
			rx0, rx1 = rx0 - half, rx1 + half
		else
			rz0, rz1 = rz0 - half, rz1 + half
		end
		if not r.noHole then
			addHole(r.level + 1, { x0 = rx0, x1 = rx1, z0 = rz0, z1 = rz1 })
		end
	end
	for _, h in o.holes or {} do
		addHole(h.level, h)
	end

	-- Floors, roof and (optional) ground slab.
	local inX0, inX1, inZ0, inZ1 = x0 + t, x1 - t, z0 + t, z1 - t
	local levels = o.slabLevels or {}
	if not o.slabLevels then
		for k = 1, floors do
			table.insert(levels, k)
		end
	end
	for _, k in levels do
		local y = baseY + k * fh
		local isRoof = k == floors
		Structures.slab(
			env,
			m,
			if isRoof then "Roof" else "Floor" .. k,
			{ x0 = inX0, x1 = inX1, z0 = inZ0, z1 = inZ1 },
			y,
			1,
			holesByLevel[k],
			if isRoof then (o.roofColor or C.ConcreteDark) else C.ConcreteDark
		)
	end
	if o.groundSlab ~= false then
		env.box(
			m,
			"Ground",
			inX0,
			inX1,
			baseY - 1,
			baseY + 0.05,
			inZ0,
			inZ1,
			C.ConcreteDark,
			Enum.Material.Concrete
		)
	end

	-- Parapet.
	local parapet = if o.parapet == nil then WorldKit.PARAPET else o.parapet
	if parapet > 0 then
		local y = baseY + floors * fh
		local length = x1 - x0
		local depth = z1 - z0 - 2 * 0.8
		local specs = {
			S = { env.at(cx, y, z0, "S"), length },
			N = { env.at(cx, y, z1, "N"), length },
			W = { env.at(x0, y, cz, "W"), depth },
			E = { env.at(x1, y, cz, "E"), depth },
		}
		for side, s in specs do
			-- Gaps in the parapet where a ramp or zipline lands: o.parapetGaps = { side = { {center, width} } }.
			local gaps = o.parapetGaps and o.parapetGaps[side]
			local ops = nil
			if gaps then
				ops = {}
				for _, g in gaps do
					table.insert(ops, { center = g[1], width = g[2], bottom = 0, top = parapet })
				end
			end
			WorldKit.wall(m, s[1], s[2], parapet, 0.8, ops, {
				name = side .. "Parapet",
				plain = true,
				color = color,
				material = material,
			})
		end
	end

	-- Ceiling lamps.
	for _, lamp in o.lamps or {} do
		local f = lamp.floor or 0
		Structures.lamp(
			env,
			m,
			lamp.x,
			baseY + (f + 1) * fh - 1.8,
			lamp.z,
			lamp.color or o.lampColor,
			lamp.range,
			lamp.shadows
		)
	end
	return m
end

-- A tall hollow tapered tube of rectangular panels (chimney, cooling tower). `profile(y)` gives
-- the radius at height y; panels are 'sides' flat boxes per slice. `gaps` lists angles (radians)
-- where the lowest slice gets door openings of `gapWidth` x `gapHeight`.
function Structures.tower(
	env: Env,
	parent: Instance,
	cx: number,
	cz: number,
	height: number,
	slices: number,
	sides: number,
	profile: (number) -> number,
	thickness: number,
	color: Color3,
	material: Enum.Material?,
	gapAngles: { number }?,
	gapWidth: number?,
	gapHeight: number?
): Model
	local m = WorldKit.model(parent, "Shell")
	for s = 1, slices do
		local y0, y1 = height * (s - 1) / slices, height * s / slices
		local ym = (y0 + y1) / 2
		local r0, r1, rm = profile(y0), profile(y1), profile(ym)
		-- Lean of the surface (positive = radius grows with height).
		local lean = math.atan2(r1 - r0, y1 - y0)
		local panelHeight = (y1 - y0) / math.cos(lean) + 0.6
		for i = 0, sides - 1 do
			local theta = (i / sides) * math.pi * 2
			local arc = 2 * rm * math.tan(math.pi / sides) + 0.8
			local dir = Vector3.new(math.cos(theta), 0, math.sin(theta))
			local center = Vector3.new(cx, 0, cz) + dir * rm + Vector3.new(0, ym, 0)
			local normal = dir * math.cos(lean) - Vector3.yAxis * math.sin(lean)
			local frame = CFrame.lookAt(
				env.pt(center.X, center.Y, center.Z),
				env.pt(center.X, center.Y, center.Z) + env.origin:VectorToWorldSpace(normal)
			)
			local opening = false
			if s == 1 and gapAngles then
				for _, a in gapAngles do
					local diff = math.abs(math.atan2(math.sin(theta - a), math.cos(theta - a)))
					if diff < 0.01 then
						opening = true
					end
				end
			end
			if opening then
				local gw = gapWidth or 10
				local gh = gapHeight or 11
				local side = (arc - gw) / 2
				if side > 0.3 then
					for _, sign in { -1, 1 } do
						part(
							m,
							"Leg",
							Vector3.new(side, panelHeight, thickness),
							frame * CFrame.new(sign * (gw / 2 + side / 2), 0, 0),
							color,
							material
						)
					end
				end
				part(
					m,
					"Lintel",
					Vector3.new(gw, panelHeight - gh, thickness),
					frame * CFrame.new(0, (panelHeight - (panelHeight - gh)) / 2, 0),
					color,
					material
				)
			else
				part(m, "Panel", Vector3.new(arc, panelHeight, thickness), frame, color, material)
			end
		end
	end
	return m
end

-- Cylindrical tank or boiler drum on the ground (axis vertical or horizontal along x). Collides.
function Structures.tank(
	env: Env,
	parent: Instance,
	x: number,
	z: number,
	diameter: number,
	height: number,
	color: Color3?,
	y: number?
): Model
	local m = WorldKit.model(parent, "Tank")
	local base = y or 0
	part(
		m,
		"Drum",
		Vector3.new(height, diameter, diameter),
		env.at(x, base + height / 2, z) * CFrame.Angles(0, 0, math.pi / 2),
		color or C.Steel,
		Enum.Material.Metal,
		Enum.PartType.Cylinder
	)
	for i = 1, 2 do
		decor(
			m,
			"Band",
			Vector3.new(0.5, diameter + 0.3, diameter + 0.3),
			env.at(x, base + height * i / 3, z) * CFrame.Angles(0, 0, math.pi / 2),
			C.SteelDark,
			Enum.Material.Metal,
			Enum.PartType.Cylinder
		)
	end
	return m
end

-- Open-frame gantry: two legs and a cross beam (legs collide, beam does not). Spans along x.
function Structures.gantry(
	env: Env,
	parent: Instance,
	x: number,
	z: number,
	span: number,
	height: number
): Model
	local m = WorldKit.model(parent, "Gantry")
	for _, sign in { -1, 1 } do
		part(
			m,
			"Leg",
			Vector3.new(1.2, height, 1.2),
			env.at(x + sign * span / 2, height / 2, z),
			C.Steel,
			Enum.Material.Metal
		)
		detail(
			m,
			"Foot",
			Vector3.new(2.6, 0.8, 2.6),
			env.at(x + sign * span / 2, 0.4, z),
			C.ConcreteDark,
			Enum.Material.Concrete
		)
	end
	WorldKit.beam(m, env.pt(x - span / 2, height, z), env.pt(x + span / 2, height, z), 2.2, C.Steel, false)
	return m
end

-- High-voltage transformer (hard cover): body, radiator fins, three bushings.
function Structures.transformer(env: Env, parent: Instance, x: number, z: number, yaw: number?): Model
	local m = WorldKit.model(parent, "Transformer")
	local base = env.at(x, 0, z) * CFrame.Angles(0, yaw or 0, 0)
	part(m, "Body", Vector3.new(8, 7, 6), base * CFrame.new(0, 3.5, 0), C.Steel, Enum.Material.Metal)
	part(
		m,
		"Fins",
		Vector3.new(1.8, 5.6, 5),
		base * CFrame.new(4.9, 3.4, 0),
		C.SteelDark,
		Enum.Material.Metal
	)
	detail(
		m,
		"Lid",
		Vector3.new(8.4, 0.5, 6.4),
		base * CFrame.new(0, 7.2, 0),
		C.SteelDark,
		Enum.Material.Metal
	)
	for i = -1, 1 do
		detail(
			m,
			"Bushing",
			Vector3.new(0.9, 2.6, 0.9),
			base * CFrame.new(i * 2, 8.8, 0),
			Color3.fromRGB(196, 190, 176),
			Enum.Material.SmoothPlastic
		)
	end
	return m
end

--[[
	Ramp list for a two-lane switchback stack (same pattern as Cinder Yard's boiler house): even
	levels rise toward +x in `lane1`, odd levels rise toward -x in `lane2`. `x0` is the low end of the
	first ramp, `run` the horizontal length. Pass `flip = true` to start by rising toward -x from
	x0 + run (a stack that hugs the east wall).
]]
function Structures.switchback(
	x0: number,
	run: number,
	lane1: number,
	lane2: number,
	levels: number,
	flip: boolean?
)
	local out = {}
	for level = 0, levels - 1 do
		local first = level % 2 == 0
		local risesEast = first ~= (flip == true)
		local lane = if first then lane1 else lane2
		local lo, hi = x0, x0 + run
		table.insert(out, {
			a = { if risesEast then lo else hi, lane },
			b = { if risesEast then hi else lo, lane },
			width = 6,
			level = level,
		})
	end
	return out
end

-- Shipping container (12 x 8.6 x 8, or 24 long): one colliding body, two painted details.
function Structures.container(
	env: Env,
	parent: Instance,
	x: number,
	y: number,
	z: number,
	yaw: number,
	color: Color3,
	long: boolean?
): Part
	local length = if long then 24 else 12
	local base = env.at(x, y, z) * CFrame.Angles(0, yaw, 0)
	local body = part(
		parent,
		"Container",
		Vector3.new(length, 8.6, 8),
		base * CFrame.new(0, 4.3, 0),
		color,
		Enum.Material.Metal
	)
	decor(
		parent,
		"DoorEnd",
		Vector3.new(0.3, 7.4, 7.2),
		base * CFrame.new(length / 2 + 0.05, 4.3, 0),
		color:Lerp(Color3.new(0, 0, 0), 0.35),
		Enum.Material.Metal
	)
	decor(
		parent,
		"Stripe",
		Vector3.new(length - 1, 0.7, 8.1),
		base * CFrame.new(0, 7.4, 0),
		color:Lerp(Color3.new(1, 1, 1), 0.2),
		Enum.Material.Metal
	)
	return body
end

-- Keeps shadows on at most `max` lights under the given roots (first built wins).
function Structures.capShadows(roots: { Instance }, max: number)
	local used = 0
	for _, root in roots do
		for _, item in root:GetDescendants() do
			if item:IsA("Light") and item.Shadows then
				if used >= max then
					item.Shadows = false
				else
					used += 1
				end
			end
		end
	end
end

-- Pair of zipline anchors (P0-B reads Attachments named ZiplineAnchor with a shared ZiplinePair).
function Structures.zipAnchors(_env: Env, parent: Instance, id: string, bottom: Vector3, top: Vector3): Model
	local m = WorldKit.model(parent, "Zipline_" .. id)
	for i, point in { bottom, top } do
		local p = detail(
			m,
			if i == 1 then "AnchorBottom" else "AnchorTop",
			Vector3.new(0.8, 0.8, 0.8),
			CFrame.new(point),
			C.Signal,
			Enum.Material.Metal
		)
		local attachment = Instance.new("Attachment")
		attachment.Name = "ZiplineAnchor"
		attachment:SetAttribute("ZiplinePair", id)
		attachment.Parent = p
	end
	return m
end

-- Rail posts and mid rails are paint (no collision); the top rail stays solid so catwalks still stop people.
function Structures.softenRails(root: Instance)
	for _, item in root:GetDescendants() do
		if item:IsA("BasePart") and item.Name == "Post" and item.Parent and item.Parent.Name == "Railing" then
			item.CanCollide = false
			item.CanQuery = false
			item.CastShadow = false
		end
	end
end

-- Marks a static structure model for SLIM (full-map section 10.2) when this engine version has the
-- enum item; otherwise it does nothing (the PR notes that SLIM also needs a published place).
function Structures.slim(model: Instance)
	pcall(function()
		for _, item in Enum.ModelLevelOfDetail:GetEnumItems() do
			if string.upper(item.Name) == "SLIM" then
				(model :: any).LevelOfDetail = item
			end
		end
	end)
end

return Structures
