--[[
	LightingPresets

	The game's look, as data. Each preset is one biome / time of day and sets
	everything that makes up the image: sun, ambient light, sky, atmosphere
	(haze and fog) and post-processing.

	Art direction (what we're matching from the reference game, with our own
	world and names):
	  - Stylized realism: physically based materials, but clean shapes and a
	    slightly pushed, saturated grade. Never murky.
	  - Warm sun, cool shadows. The sun is a warm key light; the shadow side
	    gets a cool blue fill from the sky. This warm/cool split is most of
	    the "look", and it is also what makes shapes easy to read.
	  - High readability first. Shadows are never crushed to black, interiors
	    stay readable, haze is light enough that a player 150+ m away still
	    reads as a silhouette. Effects like sun rays stay subtle.
	  - Depth through aerial perspective: distant terrain fades toward a
	    pale, slightly blue haze, which layers the map into near / mid / far.
	  - Bloom only on things that are actually bright (sun, neon, muzzle
	    flashes), never on lit walls.

	Values are tuned for Roblox's current lighting (LightingStyle = Realistic,
	the successor of Future). Edit a number, stop and press Play to see it.
	In Play mode you can also press ] to cycle presets (see the client script).

	Units:
	  ClockTime      hours, 0-24
	  Latitude       degrees; with ClockTime it sets the sun's height and angle
	  Brightness     sun intensity (Roblox default 2; 2.5-3.5 reads as strong daylight)
	  Exposure       stops (+1 = twice as bright)
	  Colors         Color3.fromRGB, 0-255 per channel
]]

export type AtmosphereSettings = {
	Density: number, -- 0-1. How thick the air is: higher fades distant objects sooner.
	Offset: number, -- 0-1. How the haze is spread: higher pushes the fade into the distance and blends the horizon.
	Color: Color3, -- Haze color near the sun / overall tint of the fog.
	Decay: Color3, -- Haze color away from the sun (keep it cooler than Color).
	Glare: number, -- 0-10. Glow around the sun inside the haze.
	Haze: number, -- 0-10. How much haze sits on the horizon.
}

export type SkySettings = {
	SunAngularSize: number, -- Degrees. Roblox default is 21.
	MoonAngularSize: number,
	StarCount: number,
	CelestialBodiesShown: boolean,
}

export type PostSettings = {
	Bloom: { Intensity: number, Size: number, Threshold: number },
	ColorCorrection: { Brightness: number, Contrast: number, Saturation: number, TintColor: Color3 },
	SunRays: { Intensity: number, Spread: number },
}

export type CloudSettings = {
	Cover: number, -- 0-1. How much of the sky has clouds.
	Density: number, -- 0-1. How thick / opaque they look.
	Color: Color3,
}

export type Preset = {
	DisplayName: string,
	Description: string,

	ClockTime: number,
	GeographicLatitude: number,

	Brightness: number,
	ExposureCompensation: number,
	ShadowSoftness: number, -- 0 = razor edges, 1 = very soft. Reference game sits on the crisp side.

	-- Sky-light colors.
	Ambient: Color3, -- Fill in places the sky can't see (interiors, under roofs).
	OutdoorAmbient: Color3, -- Fill outdoors (the cool shadow color).
	ColorShiftTop: Color3, -- Tint on surfaces facing the sun (the warm sun color).
	ColorShiftBottom: Color3, -- Tint on surfaces facing away from the sun (bounce light).

	EnvironmentDiffuseScale: number, -- 0-1. Light from the sky on rough surfaces.
	EnvironmentSpecularScale: number, -- 0-1. Sky reflections on smooth and metal surfaces.

	Atmosphere: AtmosphereSettings,
	Sky: SkySettings,
	Post: PostSettings,
	Clouds: CloudSettings?,
}

local LightingPresets = {}

-- Which preset the server applies when the game starts.
LightingPresets.Default = "Frontier"

-- Order used when cycling presets with ] in Play mode.
LightingPresets.Order = { "Frontier", "Canyon", "Glacier", "Coast" }

LightingPresets.Presets = {
	--[[
		Frontier: the hero look, tuned against the reference screenshots.
		The older presets read flat and pastel because the sky fill was strong
		(high OutdoorAmbient + full environment diffuse) and the grade was low
		contrast, so lit and shaded sides came out nearly the same.

		Here the sun does the work and the fill is neutral and lower:
		  - Brightness 2.6 with exposure slightly under 0 keeps whites from
		    clipping, so white panels still show their shape.
		  - OutdoorAmbient and EnvironmentDiffuseScale are pulled down, so
		    shaded faces are clearly darker than lit faces (form and depth),
		    but never black (readability).
		  - Neutral global light; color comes from local lights (blue energy,
		    orange accents) instead of tinting the whole world blue.
		  - Contrast up, saturation neutral, a barely cool tint.
		  - Bloom only on real emitters (threshold above white surfaces).
		  - Light haze so the far distance fades, but long sightlines stay.
	]]
	Frontier = {
		DisplayName = "Frontier (default)",
		Description = "Neutral midday sun, crisp shadows, light haze, controlled bloom",

		ClockTime = 13.8,
		GeographicLatitude = 38,

		Brightness = 2.6,
		ExposureCompensation = -0.05,
		ShadowSoftness = 0.2,

		Ambient = Color3.fromRGB(40, 44, 52),
		OutdoorAmbient = Color3.fromRGB(86, 92, 104),
		ColorShiftTop = Color3.fromRGB(255, 240, 220),
		ColorShiftBottom = Color3.fromRGB(96, 100, 112),

		EnvironmentDiffuseScale = 0.7,
		EnvironmentSpecularScale = 0.9,

		Atmosphere = {
			Density = 0.24,
			Offset = 0.32,
			Color = Color3.fromRGB(196, 206, 220),
			Decay = Color3.fromRGB(96, 116, 150),
			Glare = 0.2,
			Haze = 1.0,
		},

		Sky = {
			SunAngularSize = 11,
			MoonAngularSize = 11,
			StarCount = 0,
			CelestialBodiesShown = true,
		},

		Post = {
			Bloom = { Intensity = 0.22, Size = 18, Threshold = 1.4 },
			ColorCorrection = {
				Brightness = -0.01,
				Contrast = 0.14,
				Saturation = -0.05,
				TintColor = Color3.fromRGB(248, 251, 255),
			},
			SunRays = { Intensity = 0.02, Spread = 0.45 },
		},

		Clouds = { Cover = 0.5, Density = 0.55, Color = Color3.fromRGB(240, 244, 250) },
	},

	--[[
		Canyon: dry rock canyon in the mid-afternoon. The game's "hero" look:
		hot, bright, clean, with long-ish shadows that model the terrain.
		A sun a bit past noon at mid latitude gives shapes a lit top and a
		shaded side, which reads better than a sun straight overhead.
	]]
	Canyon = {
		DisplayName = "Canyon (afternoon)",
		Description = "Dry rock canyon, warm afternoon sun, light blue haze",

		ClockTime = 14.6,
		GeographicLatitude = 32,

		Brightness = 3.2,
		ExposureCompensation = 0.1,
		ShadowSoftness = 0.18,

		Ambient = Color3.fromRGB(58, 62, 74),
		OutdoorAmbient = Color3.fromRGB(128, 140, 162),
		ColorShiftTop = Color3.fromRGB(255, 226, 184),
		ColorShiftBottom = Color3.fromRGB(150, 118, 92),

		EnvironmentDiffuseScale = 1,
		EnvironmentSpecularScale = 1,

		Atmosphere = {
			Density = 0.28,
			Offset = 0.22,
			Color = Color3.fromRGB(212, 196, 172),
			Decay = Color3.fromRGB(118, 136, 164),
			Glare = 0.4,
			Haze = 1.4,
		},

		Sky = {
			SunAngularSize = 14,
			MoonAngularSize = 11,
			StarCount = 0,
			CelestialBodiesShown = true,
		},

		Post = {
			Bloom = { Intensity = 0.35, Size = 24, Threshold = 1.6 },
			ColorCorrection = {
				Brightness = 0.02,
				Contrast = 0.08,
				Saturation = 0.12,
				TintColor = Color3.fromRGB(255, 249, 240),
			},
			SunRays = { Intensity = 0.03, Spread = 0.6 },
		},
	},

	--[[
		Glacier: cold industrial snowfield, late morning, with hot accents
		(lava, furnaces, neon) that will pop against it. Whiter, hazier, a
		touch less saturated. Exposure is pulled down a little so snow keeps
		detail instead of clipping to white.
	]]
	Glacier = {
		DisplayName = "Glacier (late morning)",
		Description = "Snow and steel under a pale sun, cold haze, hot accents",

		ClockTime = 10.4,
		GeographicLatitude = 58,

		Brightness = 2.8,
		ExposureCompensation = -0.15,
		ShadowSoftness = 0.22,

		Ambient = Color3.fromRGB(56, 64, 80),
		OutdoorAmbient = Color3.fromRGB(132, 150, 178),
		ColorShiftTop = Color3.fromRGB(255, 240, 222),
		ColorShiftBottom = Color3.fromRGB(104, 118, 140),

		EnvironmentDiffuseScale = 1,
		EnvironmentSpecularScale = 1,

		Atmosphere = {
			Density = 0.34,
			Offset = 0.3,
			Color = Color3.fromRGB(206, 214, 224),
			Decay = Color3.fromRGB(104, 126, 160),
			Glare = 0.25,
			Haze = 2.2,
		},

		Sky = {
			SunAngularSize = 12,
			MoonAngularSize = 11,
			StarCount = 0,
			CelestialBodiesShown = true,
		},

		Post = {
			Bloom = { Intensity = 0.4, Size = 24, Threshold = 1.5 },
			ColorCorrection = {
				Brightness = 0,
				Contrast = 0.1,
				Saturation = 0.04,
				TintColor = Color3.fromRGB(244, 249, 255),
			},
			SunRays = { Intensity = 0.02, Spread = 0.5 },
		},
	},

	--[[
		Coast: tropical coast at golden hour. Low orange sun, long shadows,
		purple-blue shadow side. The most "cinematic" preset, so it gets the
		strongest sun rays, but ambient stays high enough that the shadow
		side of a player is still readable.
	]]
	Coast = {
		DisplayName = "Coast (golden hour)",
		Description = "Tropical coast at sunset, orange sun, violet-blue shadows",

		ClockTime = 17.7,
		GeographicLatitude = 18,

		Brightness = 3,
		ExposureCompensation = 0.25,
		ShadowSoftness = 0.25,

		Ambient = Color3.fromRGB(64, 58, 78),
		OutdoorAmbient = Color3.fromRGB(122, 120, 158),
		ColorShiftTop = Color3.fromRGB(255, 186, 120),
		ColorShiftBottom = Color3.fromRGB(150, 96, 110),

		EnvironmentDiffuseScale = 1,
		EnvironmentSpecularScale = 1,

		Atmosphere = {
			Density = 0.3,
			Offset = 0.18,
			Color = Color3.fromRGB(236, 178, 128),
			Decay = Color3.fromRGB(110, 104, 156),
			Glare = 1.2,
			Haze = 1.8,
		},

		Sky = {
			SunAngularSize = 18,
			MoonAngularSize = 11,
			StarCount = 600,
			CelestialBodiesShown = true,
		},

		Post = {
			Bloom = { Intensity = 0.45, Size = 28, Threshold = 1.4 },
			ColorCorrection = {
				Brightness = 0.01,
				Contrast = 0.1,
				Saturation = 0.16,
				TintColor = Color3.fromRGB(255, 244, 232),
			},
			SunRays = { Intensity = 0.06, Spread = 0.7 },
		},
	},
} :: { [string]: Preset }

function LightingPresets.get(name: string): Preset
	local preset = LightingPresets.Presets[name]
	if preset == nil then
		warn(`[LightingPresets] Unknown preset "{name}", using {LightingPresets.Default}`)
		preset = LightingPresets.Presets[LightingPresets.Default]
	end
	return preset
end

return LightingPresets
