--[[
	CreateMaterialVariants.lua  (run ONCE in Studio's Command Bar)

	After importing assets/models/MaterialSwatches.fbx (see docs/ASSET_IMPORT.md,
	step B), this turns each swatch's SurfaceAppearance into a MaterialVariant
	named Driftline_<Name> in MaterialService. Safe to run again: it updates
	existing variants.

	How: View > Command Bar, paste this whole file, press Enter. Then save the place.
]]
local MaterialService = game:GetService("MaterialService")
local SETTINGS = {
	PaintedPanel = { "Metal", 8 },
	PaintedPanelDark = { "Metal", 8 },
	PaintedPanelRed = { "Metal", 8 },
	BrushedAluminum = { "Metal", 4 },
	RawSteel = { "Metal", 6 },
	TacticalPolymer = { "Plastic", 2 },
	Rubber = { "Plastic", 2 },
	Concrete = { "Concrete", 12 },
	TechFabric = { "Fabric", 2 },
	FloorPlate = { "DiamondPlate", 8 },
	RustedMetal = { "CorrodedMetal", 8 },
	Hazard = { "Plastic", 4 },
}
local MAPS = { "ColorMap", "NormalMap", "RoughnessMap", "MetalnessMap" }

local function copyMap(from, to, map)
	-- Newer engines use *Content (Content objects); older ones use string ids.
	local ok = pcall(function()
		to[map .. "Content"] = from[map .. "Content"]
	end)
	if not ok then
		pcall(function()
			to[map] = from[map]
		end)
	end
end

local made, missing = 0, {}
for name, setting in SETTINGS do
	local swatch
	for _, d in game:GetDescendants() do
		if d:IsA("MeshPart") and d.Name == "Swatch_" .. name then
			swatch = d
			break
		end
	end
	local appearance = swatch and swatch:FindFirstChildOfClass("SurfaceAppearance")
	if appearance then
		local variant = MaterialService:FindFirstChild("Driftline_" .. name)
			or Instance.new("MaterialVariant")
		variant.Name = "Driftline_" .. name
		variant.BaseMaterial = Enum.Material[setting[1]]
		variant.StudsPerTile = setting[2]
		for _, map in MAPS do
			copyMap(appearance, variant, map)
		end
		variant.Parent = MaterialService
		made += 1
	else
		table.insert(missing, name)
	end
end
print(("[Driftline] Created/updated %d MaterialVariants."):format(made))
if #missing > 0 then
	warn(
		"[Driftline] No swatch with textures found for: "
			.. table.concat(missing, ", ")
			.. ". Check that the import created a SurfaceAppearance inside each Swatch_ part."
	)
end
