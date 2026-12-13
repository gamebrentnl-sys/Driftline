--[[
	HeroVisuals

	The visual identity of every Driftline hero in one data table: palette
	(hex values match docs/characters/ROSTER.md), the material for each "look",
	and the first-person glove and sleeve looks the viewmodel can use.

	This module is data only. Nothing here turns a hero on in gameplay:
	`playable` mirrors whether the hero exists in Shared.Abilities.Legends.
	Concept heroes (playable = false) must not appear in live legend select.

	Look names are shared with the Blender pipeline: a mesh called
	`<Part>_<Look>` (e.g. `UpperTorso_Armor`, `RightArm_Glove`) takes the
	color and material of that look. See docs/characters/ for the specs.
]]

export type Look = {
	Color: Color3,
	Material: string, -- Enum.Material name
	Reflectance: number?,
}

export type HeroVisual = {
	id: string,
	callsign: string,
	role: string, -- the brief's role (Assault, Recon, ...)
	class: string, -- gameplay class in Shared.Abilities.Classes
	playable: boolean,
	palette: { [string]: string }, -- name -> "#RRGGBB" (documentation and UI)
	looks: { [string]: Look }, -- look name -> color/material for meshes
	energy: Color3, -- ability VFX core color
	uiAccent: Color3, -- portrait frame / icon tint
}

local function hex(value: string): Color3
	local digits = string.gsub(value, "#", "")
	return Color3.fromRGB(
		tonumber(string.sub(digits, 1, 2), 16) or 0,
		tonumber(string.sub(digits, 3, 4), 16) or 0,
		tonumber(string.sub(digits, 5, 6), 16) or 0
	)
end

local function look(color: string, material: string, reflectance: number?): Look
	return { Color = hex(color), Material = material, Reflectance = reflectance }
end

local Heroes: { [string]: HeroVisual } = {}

Heroes.Kestrel = {
	id = "Kestrel",
	callsign = "Crosswind",
	role = "Mobility",
	class = "Skirmisher",
	playable = true,
	palette = {
		Navy = "#1B2A4A",
		Graphite = "#2E3238",
		Gold = "#F0B03C",
		Cyan = "#3FD8FF",
		Bone = "#D9DEE5",
		Rubber = "#15171B",
	},
	looks = {
		Suit = look("#1B2A4A", "Fabric"),
		Armor = look("#2E3238", "SmoothPlastic"),
		Accent = look("#F0B03C", "SmoothPlastic"),
		Energy = look("#3FD8FF", "Neon"),
		Trim = look("#D9DEE5", "SmoothPlastic"),
		Rubber = look("#15171B", "Rubber"),
		Metal = look("#5A616B", "Metal"),
		Visor = look("#0B1220", "Glass", 0.25),
		-- Spec 10 section 5.3 (arms v3): mid-value warm-grey glove, navy sleeve. The v3 arms
		-- carry baked textures; these tint the weapon-built fallback arms.
		Glove = look("#4E4A45", "Fabric"),
		Sleeve = look("#24324F", "Fabric"),
	},
	energy = hex("#3FD8FF"),
	uiAccent = hex("#F0B03C"),
}

Heroes.Lumen = {
	id = "Lumen",
	callsign = "Fathom",
	role = "Recon",
	class = "Recon",
	playable = true,
	palette = {
		Abyss = "#0E3B45",
		Wetsuit = "#121619",
		Sonar = "#50AAE6",
		Brass = "#B98A4B",
		Biolume = "#6FFFE0",
		Coral = "#E9A38C",
	},
	looks = {
		Suit = look("#121619", "Rubber"),
		Armor = look("#0E3B45", "SmoothPlastic"),
		Accent = look("#B98A4B", "Metal"),
		Energy = look("#6FFFE0", "Neon"),
		Trim = look("#E9A38C", "SmoothPlastic"),
		Rubber = look("#121619", "Rubber"),
		Metal = look("#B98A4B", "Metal"),
		Visor = look("#0A1A22", "Glass", 0.3),
		Glove = look("#121619", "Rubber"),
		Sleeve = look("#0E3B45", "Fabric"),
	},
	energy = hex("#6FFFE0"),
	uiAccent = hex("#50AAE6"),
}

Heroes.Halden = {
	id = "Halden",
	callsign = "Drydock",
	role = "Controller",
	class = "Controller",
	playable = true,
	palette = {
		Plum = "#4A3A5C",
		Violet = "#AA78DC",
		Steel = "#6B7178",
		Canvas = "#8C7B62",
		Hazard = "#F2A93B",
		Soot = "#1E1C21",
	},
	looks = {
		Suit = look("#8C7B62", "Fabric"),
		Armor = look("#4A3A5C", "DiamondPlate"),
		Accent = look("#F2A93B", "SmoothPlastic"),
		Energy = look("#AA78DC", "Neon"),
		Trim = look("#6B7178", "Metal"),
		Rubber = look("#1E1C21", "Rubber"),
		Metal = look("#6B7178", "Metal"),
		Visor = look("#1A1420", "Glass", 0.2),
		Glove = look("#5B4A3A", "Leather"),
		Sleeve = look("#8C7B62", "Fabric"),
	},
	energy = hex("#AA78DC"),
	uiAccent = hex("#AA78DC"),
}

Heroes.Corvane = {
	id = "Corvane",
	callsign = "Breachline",
	role = "Assault",
	class = "Assault",
	playable = false,
	palette = {
		Oxide = "#7A2E24",
		Gunmetal = "#3A3D42",
		Signal = "#E05646",
		Olive = "#4B4F3A",
		Ember = "#FF7A3D",
		Ash = "#BFB8AE",
	},
	looks = {
		Suit = look("#4B4F3A", "Fabric"),
		Armor = look("#3A3D42", "Metal"),
		Accent = look("#E05646", "SmoothPlastic"),
		Energy = look("#FF7A3D", "Neon"),
		Trim = look("#BFB8AE", "SmoothPlastic"),
		Rubber = look("#191A1C", "Rubber"),
		Metal = look("#7A2E24", "CorrodedMetal"),
		Visor = look("#2A0E0A", "Glass", 0.2),
		Glove = look("#3A3D42", "Leather"),
		Sleeve = look("#4B4F3A", "Fabric"),
	},
	energy = hex("#FF7A3D"),
	uiAccent = hex("#E05646"),
}

Heroes.Tamsin = {
	id = "Tamsin",
	callsign = "Suture",
	role = "Support",
	class = "Support",
	playable = false,
	palette = {
		Linen = "#E6E1D6",
		Sage = "#6EC878",
		Slate = "#2F3A40",
		Copper = "#B5653A",
		Mint = "#9CFFC0",
		Ink = "#14191C",
	},
	looks = {
		Suit = look("#2F3A40", "Fabric"),
		Armor = look("#E6E1D6", "SmoothPlastic"),
		Accent = look("#6EC878", "SmoothPlastic"),
		Energy = look("#9CFFC0", "Neon"),
		Trim = look("#B5653A", "Metal"),
		Rubber = look("#14191C", "Rubber"),
		Metal = look("#8E949A", "Metal"),
		Visor = look("#10201A", "Glass", 0.2),
		Glove = look("#E6E1D6", "Fabric"),
		Sleeve = look("#2F3A40", "Fabric"),
	},
	energy = hex("#9CFFC0"),
	uiAccent = hex("#6EC878"),
}

Heroes.Garrow = {
	id = "Garrow",
	callsign = "Pavise",
	role = "Defensive",
	class = "Controller",
	playable = false,
	palette = {
		Bastion = "#3C4A5A",
		Concrete = "#9A9C96",
		Amber = "#FFB547",
		Lavender = "#B79CF0",
		Iron = "#24272B",
		Tan = "#A88B64",
	},
	looks = {
		Suit = look("#A88B64", "Fabric"),
		Armor = look("#3C4A5A", "Metal"),
		Accent = look("#FFB547", "SmoothPlastic"),
		Energy = look("#B79CF0", "Neon"),
		Trim = look("#9A9C96", "Concrete"),
		Rubber = look("#24272B", "Rubber"),
		Metal = look("#24272B", "Metal"),
		Visor = look("#1B1530", "Glass", 0.3),
		Glove = look("#24272B", "Leather"),
		Sleeve = look("#A88B64", "Fabric"),
	},
	energy = hex("#B79CF0"),
	uiAccent = hex("#AA78DC"),
}

Heroes.Juno = {
	id = "Juno",
	callsign = "Patchwork",
	role = "Technological",
	class = "Recon",
	playable = false,
	palette = {
		Denim = "#2C3E66",
		Hivis = "#D8F23A",
		Magenta = "#E4409B",
		Charcoal = "#202226",
		Solder = "#C0C4C8",
		Patch = "#C75B2A",
	},
	looks = {
		Suit = look("#2C3E66", "Fabric"),
		Armor = look("#202226", "SmoothPlastic"),
		Accent = look("#D8F23A", "SmoothPlastic"),
		Energy = look("#E4409B", "Neon"),
		Trim = look("#C75B2A", "Fabric"),
		Rubber = look("#202226", "Rubber"),
		Metal = look("#C0C4C8", "Metal"),
		Visor = look("#26102A", "Glass", 0.3),
		Glove = look("#202226", "Fabric"),
		Sleeve = look("#2C3E66", "Fabric"),
	},
	energy = hex("#E4409B"),
	uiAccent = hex("#50AAE6"),
}

Heroes.Wren = {
	id = "Wren",
	callsign = "Hollow",
	role = "Infiltration",
	class = "Assault",
	playable = false,
	palette = {
		Pitch = "#111317",
		Smoke = "#4A4F57",
		Crimson = "#B3243A",
		Pewter = "#8A8F96",
		Shimmer = "#C9D6FF",
		Bruise = "#3B2A44",
	},
	looks = {
		Suit = look("#111317", "Fabric"),
		Armor = look("#4A4F57", "SmoothPlastic"),
		Accent = look("#B3243A", "SmoothPlastic"),
		Energy = look("#C9D6FF", "Neon"),
		Trim = look("#8A8F96", "Metal"),
		Rubber = look("#111317", "Rubber"),
		Metal = look("#8A8F96", "Metal"),
		Visor = look("#0C0D10", "Glass", 0.4),
		Glove = look("#111317", "Leather"),
		Sleeve = look("#3B2A44", "Fabric"),
	},
	energy = hex("#C9D6FF"),
	uiAccent = hex("#E05646"),
}

Heroes.Ottoline = {
	id = "Ottoline",
	callsign = "Lodestar",
	role = "Mobility",
	class = "Skirmisher",
	playable = false,
	palette = {
		Cobalt = "#2450B8",
		Cream = "#EFE6D2",
		Chrome = "#B8C0C8",
		Coil = "#FF5A2E",
		Field = "#7FA8FF",
		Walnut = "#5A3B26",
	},
	looks = {
		Suit = look("#EFE6D2", "Fabric"),
		Armor = look("#2450B8", "SmoothPlastic"),
		Accent = look("#FF5A2E", "SmoothPlastic"),
		Energy = look("#7FA8FF", "Neon"),
		Trim = look("#B8C0C8", "Metal", 0.1),
		Rubber = look("#1A1A1E", "Rubber"),
		Metal = look("#B8C0C8", "Metal"),
		Visor = look("#0E1A33", "Glass", 0.3),
		Glove = look("#5A3B26", "Leather"),
		Sleeve = look("#EFE6D2", "Fabric"),
	},
	energy = hex("#7FA8FF"),
	uiAccent = hex("#F0B03C"),
}

local ORDER = { "Kestrel", "Lumen", "Halden", "Corvane", "Tamsin", "Garrow", "Juno", "Wren", "Ottoline" }

local module = {
	byId = Heroes,
	order = ORDER,
}

function module.get(id: string?): HeroVisual?
	if type(id) ~= "string" then
		return nil
	end
	return Heroes[id]
end

-- The look table for a hero, falling back to Kestrel so a missing entry never errors.
function module.look(id: string?, lookName: string): Look?
	local hero = module.get(id) or Heroes.Kestrel
	return hero.looks[lookName]
end

return module
