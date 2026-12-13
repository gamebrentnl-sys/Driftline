--[[
	Rail

	Builds the elevated freight rail line (full-map section 5.3) from RailPath:
	a 14-wide deck, piers every 30 studs where the deck is more than 4 studs above
	the ground, 3-high parapets with 6-stud gaps every 40 studs, access stairs
	(35 degree ramps with rails) from RailPath.stairIndexes, and 8 freight wagons
	as cover. The deck goes in the persistent arena model (the drop ship and the
	minimap see the line); piers, parapets, stairs and wagons stream.

	The tunnel under the Shelf (T1) belongs to Low Line Station (P4): here the
	deck simply passes over the saddle at no more than RailPath.MaxDeck.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local MapHeight = require(ReplicatedStorage.Shared.Map.MapHeight)
local MapLayout = require(ReplicatedStorage.Shared.Map.MapLayout)
local RailPath = require(ReplicatedStorage.Shared.Map.RailPath)

local Rail = {}

local DECK_WIDTH = MapLayout.Rail.width
local DECK_THICKNESS = 2
local PARAPET = 3
local CONCRETE = Color3.fromRGB(140, 138, 132)
local DARK = Color3.fromRGB(92, 94, 98)
local WAGON = Color3.fromRGB(118, 84, 66)

local function part(parent: Instance, name: string, size: Vector3, cframe: CFrame, color: Color3): Part
	local p = Instance.new("Part")
	p.Name = name
	p.Anchored = true
	p.Size = size
	p.CFrame = cframe
	p.Color = color
	p.Material = Enum.Material.Concrete
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	p.Parent = parent
	return p
end

-- A slab between two points; its top surface runs through both.
local function slab(
	parent: Instance,
	name: string,
	a: Vector3,
	b: Vector3,
	width: number,
	thickness: number,
	color: Color3
): Part
	local middle = (a + b) / 2
	return part(
		parent,
		name,
		Vector3.new(width, thickness, (b - a).Magnitude),
		CFrame.lookAt(middle, b) * CFrame.new(0, -thickness / 2, 0),
		color
	)
end

--[[
	Builds the line. `silhouette` is the persistent arena model (deck only), `streamed` the streamed
	structure model (piers, parapets, stairs, wagons). `centre` is the world position of the arena centre.
	Returns { decks, piers, parapets, stairs, wagons } part counts.
]]
function Rail.build(silhouette: Instance, streamed: Instance, centre: Vector3): { [string]: number }
	local samples = RailPath.samples()
	local counts = { decks = 0, piers = 0, parapets = 0, stairs = 0, wagons = 0 }
	local deckFolder = Instance.new("Folder")
	deckFolder.Name = "RailDeck"
	local detail = Instance.new("Model")
	detail.Name = "RailStructure"

	local function world(x: number, y: number, z: number): Vector3
		return centre + Vector3.new(x, y, z)
	end

	for i = 1, #samples - 1 do
		local a, b = samples[i], samples[i + 1]
		local pa, pb = world(a.x, a.deck, a.z), world(b.x, b.deck, b.z)
		slab(deckFolder, "Deck", pa, pb, DECK_WIDTH, DECK_THICKNESS, CONCRETE)
		counts.decks += 1

		-- Piers under open stretches (the deck bottom is 2 below the top).
		local clearance = a.deck - DECK_THICKNESS - a.ground
		-- No piers in water: Pumpline carries the deck over the river end on its own truss.
		if clearance > 4 and a.ground > -3 and not MapLayout.inOpenVoid(a.x, a.z, a.ground, 3) then
			local height = clearance + 3
			part(
				detail,
				"Pier",
				Vector3.new(3, height, 3),
				CFrame.lookAt(
					world(a.x, a.ground - 3 + height / 2, a.z),
					world(a.x + a.dx, a.ground - 3 + height / 2, a.z + a.dz)
				),
				DARK
			)
			counts.piers += 1
		end

		-- Parapets along both sides with a 6-stud gap every 40 studs (30-stud pieces here, so a gap
		-- every second piece; the piece is shortened by 6).
		local gapEvery = (i % 4 == 0)
		local length = (pb - pa).Magnitude
		local pieceLength = if gapEvery then length - 6 else length
		local forward = (pb - pa).Unit
		local right = forward:Cross(Vector3.yAxis)
		for _, side in if a.halt and b.halt then {} else { -1, 1 } do
			local from = pa + right * side * (DECK_WIDTH / 2 - 0.4)
			local to = from + forward * pieceLength
			local rail = slab(
				detail,
				"Parapet",
				from + Vector3.new(0, PARAPET, 0),
				to + Vector3.new(0, PARAPET, 0),
				0.8,
				PARAPET,
				CONCRETE
			)
			rail.CanCollide = true
			counts.parapets += 1
		end
	end

	-- Access stairs: a 35 degree ramp from the deck edge down to the ground, with a rail on each side.
	local tan35 = math.tan(math.rad(35))
	for _, index in RailPath.stairIndexes() do
		local s = samples[index]
		local rightX, rightZ = s.dz, -s.dx
		local run = math.max(8, (s.deck - s.ground) / tan35)
		local startX, startZ = s.x + rightX * (DECK_WIDTH / 2 + 3), s.z + rightZ * (DECK_WIDTH / 2 + 3)
		local top = world(startX, s.deck, startZ)
		local footGround = MapHeight.heightAt(startX + rightX * run, startZ + rightZ * run)
		local bottom =
			world(startX + rightX * run, math.max(footGround, s.deck - run * tan35), startZ + rightZ * run)
		slab(detail, "Stairs", top, bottom, 5, 1, DARK)
		-- A landing that bridges the parapet gap to the deck.
		part(
			detail,
			"StairLanding",
			Vector3.new(6, 1, 6),
			CFrame.new(
				world(s.x + rightX * (DECK_WIDTH / 2 + 1), s.deck - 0.5, s.z + rightZ * (DECK_WIDTH / 2 + 1))
			),
			DARK
		)
		counts.stairs += 1
	end

	-- Freight wagons on the deck as cover (12 x 8.6 x 9 studs).
	for _, arc in RailPath.wagonArcs(8) do
		local nearest, bestDelta = samples[1], math.huge
		for _, s in samples do
			local delta = math.abs(s.arc - arc)
			if delta < bestDelta then
				nearest, bestDelta = s, delta
			end
		end
		local cframe = CFrame.lookAt(
			world(nearest.x, nearest.deck + 4.5, nearest.z),
			world(nearest.x + nearest.dx, nearest.deck + 4.5, nearest.z + nearest.dz)
		)
		part(detail, "Wagon", Vector3.new(8.6, 9, 12), cframe, WAGON)
		counts.wagons += 1
	end

	deckFolder.Parent = silhouette
	detail.Parent = streamed
	return counts
end

return Rail
