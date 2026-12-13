--[[
	Minimap

	A top-down map in the top-left corner, drawn from the real match map: every
	part inside the map model becomes a flat footprint, shaded by its height
	(ground dark, hills mid, buildings light). It is built once when the map
	arrives (and rebuilt if the map changes), then only moved and turned each
	frame, so it costs almost nothing per frame and copies nothing from the 3D
	scene in real time.

	On top: the ring and the next ring, the drop ship path, area names, your
	squadmates and you. It only shows what the old minimap showed (you, your
	squad, the ring, the ship); enemies are never drawn.

	Parts with the attribute DriftlineMinimapIgnore or the CollectionService tag
	DriftlineDecor are left out.
]]

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local HudConfig = require(ReplicatedStorage.Shared.Hud.HudConfig)
local HudStyle = require(script.Parent.HudStyle)
local UiTheme = require(game:GetService("ReplicatedStorage").Shared.Ui.UiTheme)
local MapImage = require(script.Parent.MapImage)
local MapLayout = require(ReplicatedStorage.Shared.Map.MapLayout)

local CONFIG = HudConfig.Minimap
local SIZE = CONFIG.SizePx
local COLORS = HudStyle.Colors
local RING_SEGMENTS = 72
local RING_COLOR = Color3.fromRGB(165, 95, 255)
local LOW_COLOR = Color3.fromRGB(36, 46, 58)
local HIGH_COLOR = Color3.fromRGB(196, 208, 224)
local HEIGHT_FOR_WHITE = 75 -- studs above the map base that draw lightest

export type Circle = { center: Vector2, radius: number }
export type Poi = { name: string, position: Vector3 }
export type Mate = { position: Vector3, color: Color3 }
export type PingDot = { position: Vector3, color: Color3, icon: string? }
export type Data = {
	position: Vector3,
	heading: number, -- degrees, 0 = north (+Z), 90 = east (+X)
	ring: Circle?,
	nextRing: Circle?,
	shipFrom: Vector2?,
	shipTo: Vector2?,
	ship: Vector2?,
	mates: { Mate },
	pois: { Poi },
	pings: { PingDot }?, -- optional: small marks for squad pings
}

local Minimap = {}
Minimap.__index = Minimap

local function rotate(v: Vector2, degrees: number): Vector2
	local a = math.rad(degrees)
	local c, s = math.cos(a), math.sin(a)
	return Vector2.new(v.X * c - v.Y * s, v.X * s + v.Y * c)
end

function Minimap.new(gui: Instance)
	local self = setmetatable({}, Minimap)
	self._scale = SIZE / CONFIG.RangeStuds -- pixels per stud
	self._rotate = CONFIG.Rotate and HudStyle.RotatedClipping

	local holder = HudStyle.frame(gui, {
		Name = "MinimapHolder",
		BackgroundTransparency = 1,
		Position = UDim2.fromOffset(HudStyle.Margin, HudStyle.Margin),
		Size = UDim2.fromOffset(SIZE, SIZE),
		Visible = false,
	})
	self.frame = holder

	local root = HudStyle.frame(holder, {
		Name = "Minimap",
		Size = UDim2.fromScale(1, 1),
		BackgroundColor3 = COLORS.Empty,
		BackgroundTransparency = 0.2,
		ClipsDescendants = true,
	})
	local stroke = Instance.new("UIStroke")
	stroke.Color = UiTheme.Color.Stroke
	stroke.Transparency = 0.8
	stroke.Parent = root
	self._root = root
	local bracket = HudStyle.brackets(holder, UiTheme.Color.TextSecondary, 18, 2, 8)
	bracket.Position = UDim2.fromOffset(-4, -4)
	bracket.Size = UDim2.new(1, 8, 1, 8)

	-- Map layers turn around the pivot (the minimap centre, where you are).
	local pivot = HudStyle.frame(root, {
		Name = "Pivot",
		BackgroundTransparency = 1,
		Position = UDim2.fromOffset(SIZE / 2, SIZE / 2),
		Size = UDim2.fromOffset(0, 0),
	})
	self._pivot = pivot
	local canvas = HudStyle.frame(pivot, { Name = "Canvas", BackgroundTransparency = 1, Size = UDim2.new() })
	self._canvas = canvas
	-- Terrain picture (height shading, water, roads): under the part footprints.
	self._base =
		HudStyle.frame(canvas, { Name = "Base", BackgroundTransparency = 1, Size = UDim2.new(), ZIndex = 0 })
	self._baseJob = nil :: any
	self._baseKey = ""
	self._geometry =
		HudStyle.frame(canvas, { Name = "Geometry", BackgroundTransparency = 1, Size = UDim2.new() })
	self._rings = HudStyle.frame(canvas, {
		Name = "Rings",
		BackgroundTransparency = 1,
		Size = UDim2.new(),
		ZIndex = 20,
	})
	self._ringSegments = { current = {} :: { Frame }, nextRing = {} :: { Frame } }
	self._ringState = { current = nil :: Circle?, nextRing = nil :: Circle? }
	self._shipLine = nil :: Frame?
	self._shipKey = ""

	-- Markers stay upright, on top of the turning map.
	local overlay = HudStyle.frame(root, {
		Name = "Overlay",
		BackgroundTransparency = 1,
		Size = UDim2.fromScale(1, 1),
		ZIndex = 30,
	})
	self._overlay = overlay

	local me = HudStyle.frame(overlay, {
		Name = "Me",
		BackgroundTransparency = 1,
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromOffset(SIZE / 2, SIZE / 2),
		Size = UDim2.fromOffset(16, 16),
		ZIndex = 40,
	})
	-- An arrow head: two sides and a short base notch.
	HudStyle.line(me, Vector2.new(8, 1), Vector2.new(2, 15), 3, UiTheme.Color.Accent, 40)
	HudStyle.line(me, Vector2.new(8, 1), Vector2.new(14, 15), 3, UiTheme.Color.Accent, 40)
	HudStyle.line(me, Vector2.new(3, 14), Vector2.new(8, 10), 2, UiTheme.Color.Accent, 40)
	HudStyle.line(me, Vector2.new(13, 14), Vector2.new(8, 10), 2, UiTheme.Color.Accent, 40)
	self._me = me

	self._north = HudStyle.text(overlay, {
		Name = "North",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Size = UDim2.fromOffset(16, 16),
		TextSize = 13,
		Text = "N",
		TextColor3 = UiTheme.Color.Accent,
		TextStrokeTransparency = 0.4,
		ZIndex = 41,
		Visible = self._rotate,
	})

	self._ship = HudStyle.frame(overlay, {
		Name = "Ship",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Size = UDim2.fromOffset(8, 8),
		Rotation = 45,
		BackgroundColor3 = COLORS.Orange,
		ZIndex = 35,
		Visible = false,
	})
	self._mates = {} :: { Frame }
	self._poiLabels = {} :: { [string]: TextLabel }

	self._model = nil :: Instance?
	self._detail = 1
	self._ceiling = nil :: number?
	self._heightForWhite = HEIGHT_FOR_WHITE
	self._mapMin = Vector2.zero
	self._mapMaxZ = 0
	self._baseY = 0
	self._rebuildQueued = false
	self._connections = {} :: { RBXScriptConnection }
	return self
end

-- ─── Map geometry ───────────────────────────────────────────────────────────

local function skip(part: BasePart): boolean
	return part.Transparency >= 0.95
		or part:GetAttribute("DriftlineMinimapIgnore") == true
		or CollectionService:HasTag(part, "DriftlineDecor")
end

-- The part's flat footprint: centre, size and turn (degrees) on the map.
local function footprint(part: BasePart): (Vector2, Vector2, number, number, number)
	local cf = part.CFrame
	local size = part.Size
	local up = cf.UpVector
	local right = cf.RightVector
	local look = cf.LookVector
	-- Half the vertical extent (for the top height).
	local halfY = (math.abs(right.Y) * size.X + math.abs(up.Y) * size.Y + math.abs(look.Y) * size.Z) / 2
	local center = Vector2.new(cf.Position.X, cf.Position.Z)
	if math.abs(up.Y) > 0.95 then
		-- Upright (only turned around the vertical): exact turned rectangle.
		-- The map is drawn with +Z (north) up, so the turn is mirrored.
		local rotation = -math.deg(math.atan2(right.Z, right.X))
		return center, Vector2.new(size.X, size.Z), rotation, cf.Position.Y + halfY, cf.Position.Y - halfY
	end
	-- Tilted: use its axis-aligned box.
	local extentX = math.abs(right.X) * size.X + math.abs(up.X) * size.Y + math.abs(look.X) * size.Z
	local extentZ = math.abs(right.Z) * size.X + math.abs(up.Z) * size.Y + math.abs(look.Z) * size.Z
	return center, Vector2.new(extentX, extentZ), 0, cf.Position.Y + halfY, cf.Position.Y - halfY
end

-- World (x, z) to canvas pixels. North (+Z) is up, so canvas Y counts down from the north edge.
function Minimap:_toCanvas(world: Vector2): Vector2
	return Vector2.new(world.X - self._mapMin.X, self._mapMaxZ - world.Y) * self._scale
end

function Minimap:_build()
	self._rebuildQueued = false
	self._geometry:ClearAllChildren()
	local model = self._model
	if not model then
		return
	end
	local pieces = {}
	for _, descendant in model:GetDescendants() do
		if descendant:IsA("BasePart") and not skip(descendant) then
			local center, size, rotation, top, bottom = footprint(descendant)
			local belowCeiling = self._ceiling == nil or bottom < self._baseY + self._ceiling
			if belowCeiling and math.max(size.X, size.Y) >= CONFIG.MinPartFootprint * self._detail then
				table.insert(pieces, { center = center, size = size, rotation = rotation, top = top })
			end
		end
	end
	-- Biggest first, so the cap drops the smallest details.
	table.sort(pieces, function(a, b)
		return a.size.X * a.size.Y > b.size.X * b.size.Y
	end)
	for i = 1, math.min(#pieces, CONFIG.MaxParts) do
		local piece = pieces[i]
		local height = math.clamp((piece.top - self._baseY) / self._heightForWhite, 0, 1)
		local position = self:_toCanvas(piece.center)
		local f = HudStyle.frame(self._geometry, {
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromOffset(position.X, position.Y),
			Size = UDim2.fromOffset(
				math.max(piece.size.X * self._scale, 1),
				math.max(piece.size.Y * self._scale, 1)
			),
			Rotation = piece.rotation,
			BackgroundColor3 = LOW_COLOR:Lerp(HIGH_COLOR, height ^ 0.8),
			ZIndex = 1 + math.floor(height * 10),
		})
		if height > 0.22 and piece.size.X * self._scale > 3 then
			-- Buildings get a darker outline so they read as blocks.
			local outline = Instance.new("UIStroke")
			outline.Color = Color3.fromRGB(12, 16, 22)
			outline.Transparency = 0.35
			outline.Thickness = 1
			outline.Parent = f
		end
	end
end

export type SourceOptions = {
	range: number?, -- studs across the minimap (zoom)
	ceiling: number?, -- leave out parts that start this far above the base (roofs of interiors)
	heightForWhite: number?, -- height above the base that draws lightest
}

--[[
	Point the minimap at a map model (or folder). center/size describe the
	playable square; center.Y is the base height for shading. Rebuilds when
	the source changes or when parts are added to it later.
]]
function Minimap:setSource(model: Instance?, center: Vector3, size: number, options: SourceOptions?)
	local min = Vector2.new(center.X - size / 2, center.Z - size / 2)
	if model == self._model and min == self._mapMin then
		return
	end
	self._mapMaxZ = center.Z + size / 2
	self:_resetBase(model, center, size)
	local opts = options or {}
	local range = opts.range or CONFIG.RangeStuds
	self._scale = SIZE / range
	self._detail = range / CONFIG.RangeStuds
	self._ceiling = opts.ceiling
	self._heightForWhite = opts.heightForWhite or HEIGHT_FOR_WHITE
	-- Rings and ship path are in map coordinates: redraw them for the new source.
	for key, segments in self._ringSegments do
		for _, segment in segments do
			segment.Visible = false
		end
		self._ringState[key] = nil
	end
	self._shipKey = "?"
	for _, connection in self._connections do
		connection:Disconnect()
	end
	table.clear(self._connections)
	self._model = model
	self._mapMin = min
	self._baseY = center.Y
	self:_build()
	if model then
		local function queue()
			if not self._rebuildQueued then
				self._rebuildQueued = true
				task.delay(2, function()
					if self._rebuildQueued then
						self:_build()
					end
				end)
			end
		end
		table.insert(self._connections, model.DescendantAdded:Connect(queue))
		table.insert(self._connections, model.DescendantRemoving:Connect(queue))
	end
end

-- ─── Rings and ship ─────────────────────────────────────────────────────────

function Minimap:_drawRing(key: string, circle: Circle?, color: Color3, thickness: number)
	local segments = self._ringSegments[key]
	local previous = self._ringState[key]
	if
		previous
		and circle
		and previous.center == circle.center
		and previous.radius == circle.radius
		and #segments > 0
	then
		return
	end
	self._ringState[key] = if circle then { center = circle.center, radius = circle.radius } else nil
	if #segments == 0 then
		for i = 1, RING_SEGMENTS do
			segments[i] = HudStyle.frame(self._rings, {
				AnchorPoint = Vector2.new(0.5, 0.5),
				BackgroundColor3 = color,
				ZIndex = 20,
			})
		end
	end
	if not circle then
		for _, segment in segments do
			segment.Visible = false
		end
		return
	end
	local center = self:_toCanvas(circle.center)
	local radius = circle.radius * self._scale
	local step = math.pi * 2 / RING_SEGMENTS
	local length = 2 * radius * math.sin(step / 2) + thickness
	for i, segment in segments do
		local a = (i - 0.5) * step
		segment.Visible = true
		segment.Position = UDim2.fromOffset(center.X + math.cos(a) * radius, center.Y + math.sin(a) * radius)
		segment.Size = UDim2.fromOffset(length, thickness)
		segment.Rotation = math.deg(a) + 90
	end
end

function Minimap:_drawShip(from: Vector2?, to: Vector2?)
	local key = if from and to then tostring(from) .. tostring(to) else ""
	if key == self._shipKey then
		return
	end
	self._shipKey = key
	if self._shipLine then
		self._shipLine:Destroy()
		self._shipLine = nil
	end
	if from and to then
		local line =
			HudStyle.line(self._rings, self:_toCanvas(from), self:_toCanvas(to), 2, COLORS.Orange, 19)
		line.BackgroundTransparency = 0.25
		self._shipLine = line
	end
end

-- ─── Per frame ──────────────────────────────────────────────────────────────

function Minimap:setVisible(visible: boolean)
	self.frame.Visible = visible
end

-- (Re)starts the terrain picture when the source is the terrain arena (the map slice and interiors
-- have no MapLayout). Drawn once per session; it fills a few milliseconds per frame.
function Minimap:_resetBase(model: Instance?, center: Vector3, size: number)
	local isArena = model ~= nil
		and model.Name == "DriftlineArena"
		and math.abs(center.Z - MapLayout.Center.z) < 1
	local key = if isArena then "arena" else ""
	if key == self._baseKey then
		return
	end
	self._baseKey = key
	self._base:ClearAllChildren()
	self._baseJob = nil
	if isArena then
		self._baseJob = MapImage.new(self._base, size * self._scale)
		self._base.Position = UDim2.fromOffset(0, 0)
	end
end

function Minimap:update(data: Data)
	if self._baseJob and not self._baseJob.done then
		self._baseJob:step()
	end
	local scale = self._scale
	local setting = Players.LocalPlayer:GetAttribute("DL_MinimapRotate")
	local rotating = self._rotate and setting ~= false
	if setting == true then
		rotating = HudStyle.RotatedClipping
	end
	self._north.Visible = rotating
	local turn = if rotating then -data.heading else 0
	local here = Vector2.new(data.position.X, data.position.Z)
	local offset = self:_toCanvas(here)
	self._pivot.Rotation = turn
	self._canvas.Position = UDim2.fromOffset(-offset.X, -offset.Y)

	self:_drawRing("current", data.ring, RING_COLOR, 2)
	self:_drawRing("nextRing", data.nextRing, Color3.new(1, 1, 1), 1)
	self:_drawShip(data.shipFrom, data.shipTo)

	local half = SIZE / 2
	local function toScreen(world: Vector2): Vector2
		-- North (+Z) is up on the screen, so world Z is mirrored.
		local delta = world - here
		return rotate(Vector2.new(delta.X, -delta.Y) * scale, turn) + Vector2.new(half, half)
	end
	local function clampToEdge(point: Vector2, inset: number): Vector2
		local d = point - Vector2.new(half, half)
		local limit = half - inset
		local biggest = math.max(math.abs(d.X), math.abs(d.Y))
		if biggest > limit then
			d *= limit / biggest
		end
		return d + Vector2.new(half, half)
	end

	self._me.Rotation = if rotating then 0 else data.heading
	if rotating then
		local north = rotate(Vector2.new(0, -1), turn) * (half - 11) + Vector2.new(half, half)
		self._north.Position = UDim2.fromOffset(north.X, north.Y)
	end

	-- Ship
	self._ship.Visible = data.ship ~= nil
	if data.ship then
		local p = clampToEdge(toScreen(data.ship), 6)
		self._ship.Position = UDim2.fromOffset(p.X, p.Y)
	end

	-- Squadmates (pinned to the edge when far away)
	for i, mate in data.mates do
		local marker = self._mates[i]
		if not marker then
			marker = HudStyle.frame(self._overlay, {
				Name = "Mate",
				AnchorPoint = Vector2.new(0.5, 0.5),
				Size = UDim2.fromOffset(9, 9),
				Rotation = 45,
				ZIndex = 38,
			})
			local outline = Instance.new("UIStroke")
			outline.Color = Color3.new(0, 0, 0)
			outline.Transparency = 0.3
			outline.Parent = marker
			self._mates[i] = marker
		end
		local p = clampToEdge(toScreen(Vector2.new(mate.position.X, mate.position.Z)), 6)
		marker.Visible = true
		marker.BackgroundColor3 = mate.color
		marker.Position = UDim2.fromOffset(p.X, p.Y)
	end
	for i = #data.mates + 1, #self._mates do
		self._mates[i].Visible = false
	end

	-- Squad pings (small squares, pinned to the edge when far away)
	local pings = data.pings or {}
	self._pingDots = self._pingDots or {}
	for i, ping in pings do
		local dot = self._pingDots[i]
		if not dot then
			dot = HudStyle.frame(self._overlay, {
				Name = "PingDot",
				AnchorPoint = Vector2.new(0.5, 0.5),
				Size = UDim2.fromOffset(8, 8),
				ZIndex = 40,
			})
			local outline = Instance.new("UIStroke")
			outline.Color = Color3.new(0, 0, 0)
			outline.Transparency = 0.2
			outline.Parent = dot
			self._pingDots[i] = dot
		end
		local p = clampToEdge(toScreen(Vector2.new(ping.position.X, ping.position.Z)), 6)
		dot.Visible = true
		dot.BackgroundColor3 = ping.color
		dot.Position = UDim2.fromOffset(p.X, p.Y)
	end
	for i = #pings + 1, #self._pingDots do
		self._pingDots[i].Visible = false
	end

	-- Area names
	local seen = {}
	if CONFIG.PoiLabels then
		for _, poi in data.pois do
			seen[poi.name] = true
			local label = self._poiLabels[poi.name]
			if not label then
				label = HudStyle.text(self._overlay, {
					Name = "Poi",
					AnchorPoint = Vector2.new(0.5, 0.5),
					Size = UDim2.fromOffset(120, 14),
					TextSize = 11,
					FontFace = HudStyle.font(Enum.FontWeight.SemiBold),
					Text = string.upper(poi.name),
					TextColor3 = COLORS.Text,
					TextStrokeTransparency = 0.35,
					TextTransparency = 0.1,
					ZIndex = 32,
				})
				self._poiLabels[poi.name] = label
			end
			local p = toScreen(Vector2.new(poi.position.X, poi.position.Z))
			label.Visible = p.X > 20 and p.X < SIZE - 20 and p.Y > 8 and p.Y < SIZE - 8
			label.Position = UDim2.fromOffset(p.X, p.Y)
		end
	end
	for name, label in self._poiLabels do
		if not seen[name] then
			label.Visible = false
		end
	end
end

function Minimap:destroy()
	for _, connection in self._connections do
		connection:Disconnect()
	end
	self.frame:Destroy()
end

return Minimap
