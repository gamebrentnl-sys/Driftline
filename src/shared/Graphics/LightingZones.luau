--[[
	LightingZones

	Interiors need different global light than the outdoors: the sky fill
	that keeps an outdoor shadow side readable makes an interior look flat
	and grey, and the exposure that suits daylight makes interiors too dark.

	A lighting zone is an invisible, non-colliding box part tagged
	"DriftlineLightingZone" with a string attribute "Profile" naming one of
	the profiles below. When the camera is inside a zone, the client blends
	Lighting from the outdoor preset to that profile (ZoneLighting.luau).
	Servers make zones with LightingZones.makeZone.

	Profiles describe targets, not deltas, except ExposureOffset, which is
	added to the preset's exposure. Local lights (fixtures, coils, strips)
	still do the actual lighting; the profile just sets the base under them.
]]

export type Profile = {
	ExposureOffset: number,
	Ambient: Color3,
	EnvironmentDiffuseScale: number,
	EnvironmentSpecularScale: number,
	Bloom: { Intensity: number, Size: number, Threshold: number },
	Contrast: number,
	Saturation: number,
	TintColor: Color3,
	-- Keep close-up shadow/shader quality in this zone when a device has to cut
	-- quality (applied on High, Ultra and Cinematic only).
	PrioritizeLightingQuality: boolean?,
	-- Optional hall haze, blended from the preset's atmosphere. Experimental.
	Atmosphere: { Density: number, Offset: number, Color: Color3, Decay: Color3, Glare: number, Haze: number }?,
}

local LightingZones = {}

LightingZones.Tag = "DriftlineLightingZone"
LightingZones.BlendTime = 0.6 -- seconds to fade between outdoor and zone light

LightingZones.Profiles = {
	-- Generic sci-fi industrial interior: near-black ambient, low sky
	-- contribution, bloom only on true emitters.
	Interior = {
		ExposureOffset = 0.5,
		Ambient = Color3.fromRGB(44, 45, 47),
		EnvironmentDiffuseScale = 0.32,
		EnvironmentSpecularScale = 0.55,
		Bloom = { Intensity = 0.45, Size = 22, Threshold = 1.65 },
		Contrast = 0.22,
		Saturation = -0.1,
		TintColor = Color3.fromRGB(250, 250, 248),
		PrioritizeLightingQuality = true,
	},
	-- Per-area tuning (Coil Station). Interiors are dark on purpose: a very low
	-- ambient
	-- (docs/specs/visual-art-pass.md section 6.2). Bloom threshold is high so
	-- only real emitters (neon, lamp tubes, reactor glass) glow, never paint.
	Corridor = {
		ExposureOffset = -2.0,
		Ambient = Color3.fromRGB(28, 28, 30),
		EnvironmentDiffuseScale = 0.3,
		EnvironmentSpecularScale = 0.55,
		Bloom = { Intensity = 0.45, Size = 20, Threshold = 1.7 },
		Contrast = 1.0,
		Saturation = -0.3,
		TintColor = Color3.fromRGB(250, 250, 248),
		PrioritizeLightingQuality = true,
	},
	ReactorHall = {
		ExposureOffset = 0.8,
		Ambient = Color3.fromRGB(62, 62, 66),
		EnvironmentDiffuseScale = 0.6,
		EnvironmentSpecularScale = 0.6,
		Bloom = { Intensity = 0.6, Size = 28, Threshold = 1.55 },
		Contrast = 0.24,
		Saturation = -0.4,
		TintColor = Color3.fromRGB(252, 252, 252),
		PrioritizeLightingQuality = true,
		-- Subtle hall haze. Experimental: set to nil if doorways or outdoors look wrong.
		Atmosphere = {
			Density = 0.32,
			Offset = 0.05,
			Color = Color3.fromRGB(60, 60, 60),
			Decay = Color3.fromRGB(44, 44, 44),
			Glare = 0,
			Haze = 0,
		},
	},
	ControlRoom = {
		ExposureOffset = 0.6,
		Ambient = Color3.fromRGB(62, 58, 56),
		EnvironmentDiffuseScale = 0.32,
		EnvironmentSpecularScale = 0.5,
		Bloom = { Intensity = 0.4, Size = 22, Threshold = 1.65 },
		Contrast = 0.2,
		Saturation = -0.06,
		TintColor = Color3.fromRGB(255, 248, 240),
		PrioritizeLightingQuality = true,
	},
	-- AAA_VisualBenchmark (docs/benchmark/BENCHMARK.md). Round 1 in Studio was
	-- badly overexposed (world p50 56-87, 27-53 % clipped): +0.35 exposure,
	-- bloom 0.5 over hundreds of Neon strips and the outdoor haze (density
	-- 0.24, haze 1) carried inside. Now: exposure one stop under the preset,
	-- no haze indoors, bloom only far above paint brightness, almost no grade.
	-- Round 2 at -1.0 had no clipping but leaned dark (photo-cam p50 8-34,
	-- 42-64 % dark), so half a stop back up.
	Benchmark = {
		ExposureOffset = -0.5,
		Ambient = Color3.fromRGB(16, 17, 19),
		EnvironmentDiffuseScale = 0.12,
		-- Full indoor reflections: Future lighting captures an indoor probe where the
		-- light grid is sky-occluded (the benchmark's opaque shell guarantees that).
		EnvironmentSpecularScale = 0.9,
		Bloom = { Intensity = 0.12, Size = 18, Threshold = 2.4 },
		Contrast = 0.06,
		Saturation = -0.1,
		TintColor = Color3.fromRGB(255, 253, 250),
		PrioritizeLightingQuality = true,
		Atmosphere = {
			Density = 0.02,
			Offset = 0,
			Color = Color3.fromRGB(120, 122, 126),
			Decay = Color3.fromRGB(110, 112, 116),
			Glare = 0,
			Haze = 0,
		},
	},
	-- Renderer calibration room (docs/benchmark/CALIBRATION.md): the renderer
	-- alone. No bloom, no grade, no haze; exposure at the preset's value.
	-- Read the 18 % grey card: it should land near sRGB 118 (L* ~50).
	-- Round 2: at 0 the room read p50 19.8 / 51 % dark, at +0.5 p50 27.1, so
	-- the room sits at +0.5 (the key light stays the only shadowed light).
	Calibration = {
		ExposureOffset = 0.5,
		Ambient = Color3.fromRGB(10, 10, 10),
		EnvironmentDiffuseScale = 0.15,
		EnvironmentSpecularScale = 1.0,
		Bloom = { Intensity = 0, Size = 0, Threshold = 4 },
		Contrast = 0,
		Saturation = 0,
		TintColor = Color3.fromRGB(255, 255, 255),
		PrioritizeLightingQuality = true,
		Atmosphere = {
			Density = 0,
			Offset = 0,
			Color = Color3.fromRGB(128, 128, 128),
			Decay = Color3.fromRGB(128, 128, 128),
			Glare = 0,
			Haze = 0,
		},
	},
	-- Glass-heavy interiors still get a lot of sky light.
	BrightInterior = {
		ExposureOffset = 0.1,
		Ambient = Color3.fromRGB(56, 64, 72),
		EnvironmentDiffuseScale = 0.6,
		EnvironmentSpecularScale = 0.9,
		Bloom = { Intensity = 0.28, Size = 18, Threshold = 1.3 },
		Contrast = 0.14,
		Saturation = 0.02,
		TintColor = Color3.fromRGB(244, 255, 250),
	},
	-- Armory shed of the Proving Yard (docs/specs/firing-range.md 6.5): open on
	-- one side, so it only softens the outdoor light; the lamps do the rest.
	Shed = {
		-- Studio shots: first 7.7 median (too dark), then 54.8 with 45 % bright (too much); this is the middle.
		ExposureOffset = 0.3,
		Ambient = Color3.fromRGB(122, 124, 130),
		EnvironmentDiffuseScale = 0.85,
		EnvironmentSpecularScale = 0.7,
		Bloom = { Intensity = 0.18, Size = 18, Threshold = 2.2 },
		Contrast = 0.06,
		Saturation = -0.1,
		TintColor = Color3.fromRGB(252, 250, 246),
		PrioritizeLightingQuality = false,
	},
	-- Proving Yard outdoors: the sky-lit scene read flat and bright (median L* 70, 4-7 %
	-- dark). Lower exposure, more contrast, less colour; the shed has its own zone.
	Yard = {
		ExposureOffset = -0.4, -- round 4: highlights were low (p95 63-77)
		Ambient = Color3.fromRGB(40, 44, 52),
		EnvironmentDiffuseScale = 0.55,
		EnvironmentSpecularScale = 0.8,
		Bloom = { Intensity = 0.2, Size = 18, Threshold = 1.5 },
		Contrast = 0.32,
		Saturation = -0.16,
		TintColor = Color3.fromRGB(248, 250, 252),
	},
	-- Main menu hangar (frontend presentation): a touch darker base than a
	-- play interior so the hero's key and rim lights do the shaping, gentle
	-- bloom on screens and neon, a little more contrast for a filmed look.
	Presentation = {
		ExposureOffset = 0.15,
		Ambient = Color3.fromRGB(30, 35, 46),
		EnvironmentDiffuseScale = 0.45,
		EnvironmentSpecularScale = 0.85,
		Bloom = { Intensity = 0.32, Size = 22, Threshold = 1.2 },
		Contrast = 0.2,
		Saturation = 0.04,
		TintColor = Color3.fromRGB(244, 248, 255),
	},
} :: { [string]: Profile }

-- Server helper: an invisible zone box. cframe/size cover the interior.
function LightingZones.makeZone(
	parent: Instance,
	name: string,
	cframe: CFrame,
	size: Vector3,
	profile: string
): Part
	local zone = Instance.new("Part")
	zone.Name = name
	zone.Anchored = true
	zone.CanCollide = false
	zone.CanQuery = false
	zone.CanTouch = false
	zone.CastShadow = false
	zone.Transparency = 1
	zone.Size = size
	zone.CFrame = cframe
	zone:SetAttribute("Profile", profile)
	zone:AddTag(LightingZones.Tag)
	zone.Parent = parent
	return zone
end

return LightingZones
