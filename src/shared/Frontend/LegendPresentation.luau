--[[
	LegendPresentation

	How each legend is presented in the menu: short biography, the pose they
	hold on the platform, their intro move, light colours and camera framing.
	Gameplay data (abilities, class) stays in Shared.Abilities.Legends; this
	file only covers the show.

	Biographies are written for Driftline and are first drafts: the hero
	roster thread may replace them with the final lore.

	pose / intro name entries in src/client/Frontend/HeroPoses.luau.
	key / rim are Color3s for the key light and the rim light; accent tints
	the platform ring and the legend's restrained effect.
	camera: framing for the legend shot. height = how much of the hero
	(studs, from the feet) fills the frame; screenX = where the hero sits
	horizontally (0 = left edge, 1 = right edge); yaw = degrees the camera
	swings around the hero (positive = to the hero's left side).
]]

export type Presentation = {
	bio: string,
	origin: string,
	pose: string,
	intro: string,
	effect: string?,
	key: Color3,
	rim: Color3,
	accent: Color3,
	camera: { height: number, screenX: number, yaw: number, pitch: number },
}

local LegendPresentation: { [string]: Presentation } = {
	Kestrel = {
		bio = "Kestrel ran sealed cargo through the storm belt for the Free Couriers, on a wing rig built from salvaged turbine blades. When the Directorate grounded every courier on the coast, Kestrel kept flying anyway. Now the ring is the route, and the cargo is the one thing nobody can confiscate: a reputation for always arriving.",
		origin = "Free Couriers  ·  Storm belt",
		pose = "Poised",
		intro = "Dash",
		effect = "Wind",
		key = Color3.fromRGB(255, 236, 214),
		rim = Color3.fromRGB(255, 186, 90),
		accent = Color3.fromRGB(240, 176, 60),
		camera = { height = 6.2, screenX = 0.64, yaw = 14, pitch = 4 },
	},
	Lumen = {
		bio = "Lumen spent eleven years in a pressure station on the sea floor, mapping trenches by sound alone. She came up when the station went quiet and found the surface just as hostile. She listens first, and by the time you hear her dart, she already knows where you are.",
		origin = "Meridian Deepwatch  ·  Station 9",
		pose = "Listening",
		intro = "Pulse",
		effect = "Sonar",
		key = Color3.fromRGB(226, 240, 255),
		rim = Color3.fromRGB(110, 200, 255),
		accent = Color3.fromRGB(80, 170, 230),
		camera = { height = 6.0, screenX = 0.64, yaw = -12, pitch = 3 },
	},
	Halden = {
		bio = "Halden built sea walls for forty years and watched the storm take every one of them. The habit stayed: stand between people and whatever is coming. Halden's anchors and barriers are dock gear, rebuilt for a fight nobody on the breakwater crews ever asked for.",
		origin = "Saltline harbour  ·  Breakwater crews",
		pose = "Braced",
		intro = "Stomp",
		effect = "Dust",
		key = Color3.fromRGB(255, 244, 228),
		rim = Color3.fromRGB(196, 160, 245),
		accent = Color3.fromRGB(170, 120, 220),
		camera = { height = 6.4, screenX = 0.64, yaw = 8, pitch = 5 },
	},
}

local DEFAULT: Presentation = {
	bio = "",
	origin = "",
	pose = "Neutral",
	intro = "None",
	effect = nil,
	key = Color3.fromRGB(255, 244, 232),
	rim = Color3.fromRGB(120, 210, 240),
	accent = Color3.fromRGB(72, 221, 244),
	camera = { height = 6.2, screenX = 0.64, yaw = 10, pitch = 4 },
}

local module = {}

function module.get(legendId: string?): Presentation
	return (legendId and LegendPresentation[legendId]) or DEFAULT
end

return module
