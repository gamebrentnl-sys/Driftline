--[[
	Surfaces

	Maps what a character stands on to a footstep surface (the Step.<surface>
	cues). Pure lookup, unit tested.

	Order of precedence:
	  1. A part attribute "Surface" (string) - lets level designers say "this
	     plastic part is grating" without changing its look.
	  2. The part's Material (or terrain material) via the table below.
	  3. "concrete".
]]

local Surfaces = {}

Surfaces.Default = "concrete"

-- Every Roblox material we expect to see, grouped by how it sounds.
local BY_MATERIAL: { [string]: string } = {
	-- hard mineral
	Concrete = "concrete",
	Cobblestone = "concrete",
	Brick = "concrete",
	Pavement = "concrete",
	Asphalt = "concrete",
	Plastic = "concrete",
	SmoothPlastic = "concrete",
	Marble = "concrete",
	Granite = "rock",
	Slate = "rock",
	Rock = "rock",
	Basalt = "rock",
	Limestone = "rock",
	Sandstone = "rock",
	Salt = "rock",
	Pebble = "rock",
	CrackedLava = "rock",
	Glacier = "rock",
	Ice = "glass",
	-- metal
	Metal = "metal",
	CorrodedMetal = "metal",
	DiamondPlate = "grating",
	Foil = "metal",
	-- glass and hard synthetic
	Glass = "glass",
	Neon = "glass",
	ForceField = "glass",
	-- soft ground
	Ground = "dirt",
	Mud = "dirt",
	Sand = "dirt",
	Snow = "dirt",
	Grass = "grass",
	LeafyGrass = "grass",
	-- wood
	Wood = "wood",
	WoodPlanks = "wood",
	Cardboard = "wood",
	-- soft synthetic
	Fabric = "rubber",
	Rubber = "rubber",
	Carpet = "rubber",
	Leather = "rubber",
	Plaster = "concrete",
	Ceramic = "glass",
	ClayRoofTiles = "rock",
	RoofShingles = "rock",
	-- liquid
	Water = "water",
}

local VALID = {
	concrete = true,
	metal = true,
	grating = true,
	dirt = true,
	rock = true,
	grass = true,
	wood = true,
	glass = true,
	water = true,
	rubber = true,
}

function Surfaces.isValid(surface: string): boolean
	return VALID[surface] == true
end

function Surfaces.fromMaterialName(materialName: string): string
	return BY_MATERIAL[materialName] or Surfaces.Default
end

-- attribute: the part's "Surface" attribute (any type), materialName: the
-- Enum.Material name of what was hit.
function Surfaces.resolve(attribute: any, materialName: string?): string
	if type(attribute) == "string" then
		local lower = string.lower(attribute)
		if VALID[lower] then
			return lower
		end
	end
	if materialName then
		return Surfaces.fromMaterialName(materialName)
	end
	return Surfaces.Default
end

return Surfaces
