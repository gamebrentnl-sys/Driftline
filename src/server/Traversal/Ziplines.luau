--[[
	Ziplines (server)

	Builds every zipline and keeps the registry the client and TraversalService
	read (docs/specs/map/p0b-traversal.md sections 3-5).

	Sources:
	  - MapLayout.Ziplines: the long lines between locations. Each end gets a
	    steel pole with the cable at grab height. When the layout's end height
	    is well above the ground and nothing is built there yet (the location's
	    own mast or pylon comes later), a greybox tower with a deck at that
	    height and a vertical zipline up its side is built instead, so the line
	    can be reached.
	  - Anchor pairs placed by location builders: two Attachments named
	    "ZiplineAnchor" with the same string attribute ZiplinePair. Optional
	    attribute ZiplineSag (studs) on either anchor. For a vertical pair, the
	    upper anchor's LookVector is the "onto the roof" push direction.

	Registry: ReplicatedStorage.DriftlineCables holds one Configuration per
	cable (attributes Id, A, B, Sag, Vertical, optional Balloon, TopLook).
	Ziplines.get(id) returns the server's Cable record.
]]

local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Cable = require(ReplicatedStorage.Shared.Traversal.Cable)
local TraversalConfig = require(ReplicatedStorage.Shared.Traversal.TraversalConfig)

local NAMES = TraversalConfig.Names
local BUILD = TraversalConfig.Build
local ZIP = TraversalConfig.Zipline

local Ziplines = {}

export type Entry = {
	id: string,
	cable: Cable.Cable,
	balloon: string?,
	topLook: Vector3?,
	config: Configuration,
	testOnly: boolean,
}

local entries: { [string]: Entry } = {}
local warnings: { string } = {}

local STEEL = Color3.fromRGB(58, 62, 68)
local CABLE_COLOR = Color3.fromRGB(40, 42, 46)
local COLLAR_YELLOW = Color3.fromRGB(236, 190, 40)
local COLLAR_BLACK = Color3.fromRGB(26, 26, 28)
local TEAL = Color3.fromRGB(60, 200, 190)

-- ─── Registry ───────────────────────────────────────────────────────────────

local function cablesFolder(): Folder
	local folder = ReplicatedStorage:FindFirstChild(NAMES.CablesFolder)
	if not folder then
		folder = Instance.new("Folder")
		folder.Name = NAMES.CablesFolder
		folder.Parent = ReplicatedStorage
	end
	return folder :: Folder
end

local function warnOnce(message: string)
	table.insert(warnings, message)
	warn("[Traversal] " .. message)
end

export type RegisterOptions = {
	balloon: string?,
	topLook: Vector3?,
	testOnly: boolean?,
	skipChecks: boolean?,
	heightAt: ((x: number, z: number) -> number)?,
}

-- Adds a cable to the registry. Returns the entry, or nil when the id is taken.
function Ziplines.register(id: string, a: Vector3, b: Vector3, sag: number, options: RegisterOptions?): Entry?
	local opts: RegisterOptions = options or {}
	if entries[id] then
		return nil
	end
	local cable = Cable.new(id, a, b, sag, ZIP.VerticalAngle)
	if not opts.skipChecks then
		for _, problem in Cable.check(cable, BUILD, opts.heightAt, 40) do
			warnOnce(string.format("zipline %s: %s", id, problem))
		end
	end

	local config = Instance.new("Configuration")
	config.Name = id
	config:SetAttribute("Id", id)
	config:SetAttribute("A", a)
	config:SetAttribute("B", b)
	config:SetAttribute("Sag", cable.sag)
	config:SetAttribute("Vertical", cable.vertical)
	if opts.balloon then
		config:SetAttribute("Balloon", opts.balloon)
	end
	if opts.topLook then
		config:SetAttribute("TopLook", opts.topLook)
	end
	if opts.testOnly then
		config:AddTag(NAMES.TestOnlyTag)
	end
	config.Parent = cablesFolder()

	local entry: Entry = {
		id = id,
		cable = cable,
		balloon = opts.balloon,
		topLook = opts.topLook,
		config = config,
		testOnly = opts.testOnly == true,
	}
	entries[id] = entry
	return entry
end

function Ziplines.get(id: string): Entry?
	return entries[id]
end

function Ziplines.all(): { [string]: Entry }
	return entries
end

function Ziplines.warnings(): { string }
	return warnings
end

-- Counts (ziplines without balloons, balloon cables).
function Ziplines.counts(): (number, number)
	local lines, balloons = 0, 0
	for _, entry in entries do
		if entry.balloon then
			balloons += 1
		else
			lines += 1
		end
	end
	return lines, balloons
end

-- ─── Visuals ────────────────────────────────────────────────────────────────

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
	p.Material = material or Enum.Material.Metal
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	p.Parent = parent
	return p
end

local function endLight(parent: BasePart)
	local light = Instance.new("PointLight")
	light.Color = TEAL
	light.Range = 8
	light.Brightness = 1.2
	light.Shadows = false
	light.Parent = parent
end

-- A Beam that follows the cable's parabola exactly (see Cable.beamCurve).
-- holder0/holder1 get new attachments at the ends with their X axes set for the curve.
function Ziplines.drawCable(cable: Cable.Cable, holder0: Instance, holder1: Instance, parent: Instance): Beam
	local c0, c1 = Cable.beamCurve(cable)
	local function attachmentAt(holder: Instance, position: Vector3, axis: Vector3, name: string): Attachment
		local attachment = Instance.new("Attachment")
		attachment.Name = name
		attachment.Parent = holder
		local x = if axis.Magnitude > 1e-4 then axis.Unit else Vector3.xAxis
		local up = if math.abs(x.Y) < 0.99 then Vector3.yAxis else Vector3.zAxis
		local z = x:Cross(up).Unit
		local y = z:Cross(x).Unit
		attachment.WorldCFrame = CFrame.fromMatrix(position, x, y, z)
		return attachment
	end
	local a0 = attachmentAt(holder0, cable.a, c0, "ZiplineBeam0")
	local a1 = attachmentAt(holder1, cable.b, c1, "ZiplineBeam1")

	local beam = Instance.new("Beam")
	beam.Name = "ZiplineCable_" .. cable.id
	beam.Attachment0 = a0
	beam.Attachment1 = a1
	beam.CurveSize0 = if cable.sag > 0 then c0.Magnitude else 0
	beam.CurveSize1 = if cable.sag > 0 then -c1.Magnitude else 0
	beam.Width0 = 0.25
	beam.Width1 = 0.25
	beam.Color = ColorSequence.new(CABLE_COLOR)
	beam.LightInfluence = 1
	beam.FaceCamera = true
	beam.Segments = math.clamp(math.floor(cable.length / 20), 2, 60)
	beam.Transparency = NumberSequence.new(0)
	beam.Parent = parent
	return beam
end

-- How far a pole stands behind the cable end, so a rider at the very end doesn't hit it.
local POLE_SETBACK = 3.5

--[[
	A 2x2 steel pole standing POLE_SETBACK studs behind the cable end (away is the
	flat direction from the cable end to the pole), an arm out to the cable end,
	a yellow-black collar at grab height and a small teal light. Returns the arm
	(the cable's attachment holder).
]]
function Ziplines.buildPole(
	parent: Instance,
	name: string,
	base: Vector3,
	top: Vector3,
	away: Vector3?
): BasePart
	local back = if away and away.Magnitude > 1e-3 then Vector3.new(away.X, 0, away.Z).Unit else Vector3.zero
	local polePos = top + back * POLE_SETBACK
	local height = math.max(top.Y - base.Y + 1.5, 2)
	part(
		parent,
		name,
		Vector3.new(2, height, 2),
		CFrame.new(Vector3.new(polePos.X, base.Y + height / 2, polePos.Z)),
		STEEL
	)
	local collarY = top.Y - ZIP.HangOffset - 1.5
	for i = 0, 3 do
		local band = part(
			parent,
			name .. "Collar",
			Vector3.new(2.3, 0.5, 2.3),
			CFrame.new(polePos.X, collarY + i * 0.5, polePos.Z),
			if i % 2 == 0 then COLLAR_YELLOW else COLLAR_BLACK,
			Enum.Material.SmoothPlastic
		)
		band.CanCollide = false
	end
	-- The arm from the pole top to the cable end (no collision: riders pass under it).
	local armLength = math.max((polePos - top).Magnitude + 1, 1.2)
	local armCenter = (polePos + top) / 2 + Vector3.new(0, 0.5, 0)
	local armFrame = if (polePos - top).Magnitude > 1e-3
		then CFrame.lookAt(armCenter, armCenter + (polePos - top))
		else CFrame.new(armCenter)
	local arm = part(parent, name .. "Arm", Vector3.new(0.8, 0.8, armLength), armFrame, STEEL)
	arm.CanCollide = false
	local cap = part(
		parent,
		name .. "Cap",
		Vector3.new(1.2, 0.6, 1.2),
		CFrame.new(polePos + Vector3.new(0, 1.2, 0)),
		TEAL,
		Enum.Material.Neon
	)
	cap.CanCollide = false
	cap.CastShadow = false
	endLight(cap)
	return arm
end

-- ─── Ground and towers ──────────────────────────────────────────────────────

local function groundRay(position: Vector3, ignore: { Instance }): RaycastResult?
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = ignore
	params.IgnoreWater = false
	return Workspace:Raycast(position + Vector3.new(0, 600, 0), Vector3.new(0, -1200, 0), params)
end

-- Top surface at (x, z) in world space, or fallback.
function Ziplines.groundY(x: number, z: number, fallback: number, ignore: { Instance }?): number
	local hit = groundRay(Vector3.new(x, fallback, z), ignore or {})
	return if hit then hit.Position.Y else fallback
end

--[[
	A greybox tower (steel legs, deck) whose deck is at deckY, with a vertical
	zipline up one side. Returns the deck centre. Used when a long line starts
	high above the ground and the location's real structure isn't built yet.
]]
function Ziplines.buildTower(
	parent: Instance,
	id: string,
	groundPos: Vector3,
	deckY: number,
	towardOther: Vector3
)
	local model = Instance.new("Model")
	model.Name = "ZiplineTower_" .. id
	model.Parent = parent
	local height = deckY - groundPos.Y
	local deckSize = 14
	local center = Vector3.new(groundPos.X, deckY, groundPos.Z)
	local forward = Vector3.new(towardOther.X, 0, towardOther.Z)
	forward = if forward.Magnitude > 1e-3 then forward.Unit else Vector3.zAxis
	local frame = CFrame.lookAt(center, center + forward)

	-- Deck and four legs.
	part(
		model,
		"Deck",
		Vector3.new(deckSize, 1, deckSize),
		frame * CFrame.new(0, -0.5, 0),
		Color3.fromRGB(92, 96, 102)
	)
	for _, corner in { Vector2.new(-1, -1), Vector2.new(1, -1), Vector2.new(-1, 1), Vector2.new(1, 1) } do
		local offset =
			Vector3.new(corner.X * (deckSize / 2 - 1), -height / 2 - 0.5, corner.Y * (deckSize / 2 - 1))
		part(model, "Leg", Vector3.new(1.5, height, 1.5), frame * CFrame.new(offset), STEEL)
	end
	-- Rails on the left and right (front and back stay open: the line and the vertical cable).
	for _, side in { -1, 1 } do
		local rail = Vector3.new(0.4, 3, deckSize)
		part(
			model,
			"Rail",
			rail,
			frame * CFrame.new(side * deckSize / 2, 1.5, 0),
			COLLAR_YELLOW,
			Enum.Material.SmoothPlastic
		)
	end

	-- Vertical zipline on the back face: from grab height at the foot to above the deck.
	local back = frame * CFrame.new(0, 0, deckSize / 2 + 2.5)
	local bottom = Vector3.new(back.Position.X, groundPos.Y + BUILD.PoleCableHeight, back.Position.Z)
	local top = Vector3.new(back.Position.X, deckY + ZIP.HangOffset + 3.5, back.Position.Z)
	local foot = Ziplines.buildPole(model, "VerticalFoot", groundPos, bottom, -forward)
	local head =
		part(model, "VerticalHead", Vector3.new(2, 2, 2), CFrame.new(top + Vector3.new(0, 1, 0)), STEEL)
	-- The arm joining the head to the deck.
	local armLength = (Vector3.new(top.X, 0, top.Z) - Vector3.new(center.X, 0, center.Z)).Magnitude
		- deckSize / 2
		+ 1
	part(
		model,
		"Arm",
		Vector3.new(1, 1, armLength),
		CFrame.lookAt(top, Vector3.new(center.X, top.Y, center.Z)) * CFrame.new(0, 1, -armLength / 2),
		STEEL
	)
	-- Popping off the top pushes you toward the deck centre.
	local inward = Vector3.new(center.X - top.X, 0, center.Z - top.Z)
	local entry = Ziplines.register(id .. "V", bottom, top, 0, {
		topLook = if inward.Magnitude > 1e-3 then inward.Unit else forward,
		skipChecks = true,
	})
	if entry then
		Ziplines.drawCable(entry.cable, foot, head, model)
	end
	return center
end

-- ─── Builders ───────────────────────────────────────────────────────────────

local TOWER_MIN_HEIGHT = 6 -- layout end higher than the ground by this: build a tower
local STRUCTURE_TOLERANCE = 4 -- something already within this of the layout height: use it

--[[
	Builds MapLayout.Ziplines. toWorld maps local layout studs to world space;
	heightAt(localX, localZ) gives terrain height (for the clearance warning).
]]
function Ziplines.buildLong(
	parent: Instance,
	layoutZiplines: { any },
	toWorld: (number, number, number) -> Vector3,
	heightAt: ((number, number) -> number)?
)
	local origin = toWorld(0, 0, 0)
	local function worldHeight(x: number, z: number): number
		if heightAt then
			return origin.Y + heightAt(x - origin.X, z - origin.Z)
		end
		return Ziplines.groundY(x, z, origin.Y)
	end

	local made = 0
	for _, line in layoutZiplines do
		local ends = {}
		for index, spot in { line.from, line.to } do
			local layoutPoint = toWorld(spot.x, spot.y, spot.z)
			local ground = Ziplines.groundY(layoutPoint.X, layoutPoint.Z, layoutPoint.Y, { parent })
			local other = if index == 1 then line.to else line.from
			local otherPoint = toWorld(other.x, other.y, other.z)
			local base
			if
				layoutPoint.Y - ground > TOWER_MIN_HEIGHT
				and math.abs(layoutPoint.Y - ground) > STRUCTURE_TOLERANCE
			then
				-- Nothing stands at the layout height yet: a tower with a vertical line up.
				local deck = Ziplines.buildTower(
					parent,
					line.id .. (if index == 1 then "A" else "B"),
					Vector3.new(layoutPoint.X, ground, layoutPoint.Z),
					layoutPoint.Y,
					otherPoint - layoutPoint
				)
				base = deck
			else
				base = Vector3.new(layoutPoint.X, ground, layoutPoint.Z)
			end
			ends[index] = base
		end
		-- The pole stands a little toward the other end so the cable clears the deck rails.
		local a = ends[1] + Vector3.new(0, BUILD.PoleCableHeight, 0)
		local b = ends[2] + Vector3.new(0, BUILD.PoleCableHeight, 0)
		local sag = BUILD.LongLineSagRatio * (b - a).Magnitude
		local entry = Ziplines.register(line.id, a, b, sag, { heightAt = worldHeight })
		if entry then
			local poleA = Ziplines.buildPole(parent, line.id .. "PoleA", ends[1], a, a - b)
			local poleB = Ziplines.buildPole(parent, line.id .. "PoleB", ends[2], b, b - a)
			Ziplines.drawCable(entry.cable, poleA, poleB, parent)
			made += 1
		end
	end
	return made
end

-- Finds anchor pairs anywhere in the Workspace and registers the new ones.
function Ziplines.scanAnchors(parent: Instance): number
	local pairsById: { [string]: { Attachment } } = {}
	for _, descendant in Workspace:GetDescendants() do
		if descendant:IsA("Attachment") and descendant.Name == NAMES.AnchorName then
			local pairId = descendant:GetAttribute(NAMES.PairAttribute)
			if type(pairId) == "string" and pairId ~= "" then
				pairsById[pairId] = pairsById[pairId] or {}
				table.insert(pairsById[pairId], descendant)
			end
		end
	end

	local made = 0
	for pairId, anchors in pairsById do
		if entries[pairId] then
			continue
		end
		if #anchors ~= 2 then
			warnOnce(string.format("anchor pair %s has %d anchor(s), needs 2: skipped", pairId, #anchors))
			continue
		end
		local first, second = anchors[1], anchors[2]
		local a, b = first.WorldPosition, second.WorldPosition
		local sag = first:GetAttribute("ZiplineSag") or second:GetAttribute("ZiplineSag") or 0
		local upper = if a.Y >= b.Y then first else second
		local look = upper.WorldCFrame.LookVector
		local flatLook = Vector3.new(look.X, 0, look.Z)
		local testOnly = CollectionService:HasTag(first, NAMES.TestOnlyTag)
			or CollectionService:HasTag(second, NAMES.TestOnlyTag)
		local entry = Ziplines.register(pairId, a, b, if type(sag) == "number" then sag else 0, {
			topLook = if flatLook.Magnitude > 1e-3 then flatLook.Unit else nil,
			testOnly = testOnly,
		})
		if entry then
			local holder0 = first.Parent or parent
			local holder1 = second.Parent or parent
			Ziplines.drawCable(entry.cable, holder0, holder1, parent)
			made += 1
		end
	end
	return made
end

-- For tests: forget everything (does not destroy instances).
function Ziplines._reset()
	table.clear(entries)
	table.clear(warnings)
end

return Ziplines
