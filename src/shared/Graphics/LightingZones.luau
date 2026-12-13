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
}

local LightingZones = {}

LightingZones.Tag = "DriftlineLightingZone"
LightingZones.BlendTime = 0.6 -- seconds to fade between outdoor and zone light

LightingZones.Profiles = {
	-- Sci-fi industrial interior: cool neutral base, a bit brighter exposure,
	-- low sky contribution, slightly stronger bloom so coils and strips glow.
	Interior = {
		ExposureOffset = 0.3,
		Ambient = Color3.fromRGB(36, 42, 56),
		EnvironmentDiffuseScale = 0.35,
		EnvironmentSpecularScale = 0.7,
		Bloom = { Intensity = 0.38, Size = 20, Threshold = 1.15 },
		Contrast = 0.16,
		Saturation = 0.02,
		TintColor = Color3.fromRGB(242, 247, 255),
	},
	-- Per-area tuning (Coil Station). Bloom is the main difference: a low
	-- corridor puts the light channel right next to the camera, so it gets
	-- a higher threshold; the reactor hall can take more glow; the control
	-- room is lit by orange screens and gets a slightly warmer grade.
	Corridor = {
		ExposureOffset = 0.15,
		Ambient = Color3.fromRGB(34, 40, 54),
		EnvironmentDiffuseScale = 0.3,
		EnvironmentSpecularScale = 0.7,
		Bloom = { Intensity = 0.26, Size = 16, Threshold = 1.35 },
		Contrast = 0.17,
		Saturation = 0.02,
		TintColor = Color3.fromRGB(240, 246, 255),
	},
	ReactorHall = {
		ExposureOffset = 0.3,
		Ambient = Color3.fromRGB(34, 42, 58),
		EnvironmentDiffuseScale = 0.35,
		EnvironmentSpecularScale = 0.75,
		Bloom = { Intensity = 0.42, Size = 22, Threshold = 1.1 },
		Contrast = 0.17,
		Saturation = 0.03,
		TintColor = Color3.fromRGB(238, 246, 255),
	},
	ControlRoom = {
		ExposureOffset = 0.25,
		Ambient = Color3.fromRGB(44, 40, 40),
		EnvironmentDiffuseScale = 0.3,
		EnvironmentSpecularScale = 0.6,
		Bloom = { Intensity = 0.3, Size = 18, Threshold = 1.25 },
		Contrast = 0.15,
		Saturation = 0.04,
		TintColor = Color3.fromRGB(255, 246, 236),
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
