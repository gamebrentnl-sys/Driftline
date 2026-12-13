--[[
	LightingApplier

	Writes a preset from LightingPresets into the Lighting service.

	The server calls this once at startup so every player gets the same base
	look. Each client then calls it again with its own quality tier: changes a
	client makes to Lighting stay on that client, so a phone can turn off sun
	rays without affecting anyone else.

	It owns one of each of these under Lighting, named "Driftline...":
	Sky, Atmosphere, ColorGradingEffect, ColorCorrectionEffect, BloomEffect,
	SunRaysEffect. Any other Sky, Atmosphere or post effect already in
	Lighting (for example the ones Studio's Baseplate template ships with) is
	removed, because Roblox only uses one Sky and one Atmosphere and stacks
	every post effect, which would muddy the grade.
]]

local Lighting = game:GetService("Lighting")
local Workspace = game:GetService("Workspace")

local GraphicsQuality = require(script.Parent.GraphicsQuality)
local LightingPresets = require(script.Parent.LightingPresets)

local LightingApplier = {}

-- Attribute on Lighting that tells clients which preset the server chose.
LightingApplier.PresetAttribute = "DriftlinePreset"

local PREFIX = "Driftline"

local OWNED_CLASSES = {
	"Sky",
	"Atmosphere",
	"ColorGradingEffect",
	"ColorCorrectionEffect",
	"BloomEffect",
	"SunRaysEffect",
	"DepthOfFieldEffect",
	"BlurEffect",
}

local function isOwnedClass(instance: Instance): boolean
	for _, className in OWNED_CLASSES do
		if instance.ClassName == className then
			return true
		end
	end
	return false
end

-- Removes Skies, Atmospheres and post effects that aren't ours.
local function removeForeignEffects()
	for _, child in Lighting:GetChildren() do
		if isOwnedClass(child) and string.sub(child.Name, 1, #PREFIX) ~= PREFIX then
			child:Destroy()
		end
	end
end

local function getOrCreate(className: string): any
	local name = PREFIX .. className
	local existing = Lighting:FindFirstChild(name)
	if existing and existing.ClassName == className then
		return existing
	end
	local instance = Instance.new(className)
	instance.Name = name
	instance.Parent = Lighting
	return instance
end

-- Some Lighting properties are newer than others or were locked to scripts
-- in older engine versions. Setting them in a pcall keeps the game running
-- on any version; a failure only means Roblox keeps its own default.
local function trySet(object: Instance, property: string, value: any)
	local ok = pcall(function()
		(object :: any)[property] = value
	end)
	if not ok then
		warn(`[LightingApplier] Could not set {object.ClassName}.{property}; using the engine default`)
	end
end

function LightingApplier.apply(presetName: string, tier: GraphicsQuality.Tier?)
	local preset = LightingPresets.get(presetName)
	local tierSettings = GraphicsQuality.Tiers[tier or "High"]

	removeForeignEffects()

	-- Lighting engine. LightingStyle Realistic = full real-time shadows from
	-- the sun and every light (what used to be Technology = Future).
	trySet(Lighting, "LightingStyle", Enum.LightingStyle.Realistic)
	-- When a device has to cut quality, keep view distance rather than
	-- close-up shadow detail: in a battle royale, seeing a player far away
	-- matters more than crisp shadows.
	trySet(Lighting, "PrioritizeLightingQuality", false)

	Lighting.GlobalShadows = true
	Lighting.ClockTime = preset.ClockTime
	Lighting.GeographicLatitude = preset.GeographicLatitude
	Lighting.Brightness = preset.Brightness
	Lighting.ExposureCompensation = preset.ExposureCompensation
	trySet(Lighting, "ShadowSoftness", preset.ShadowSoftness)

	Lighting.Ambient = preset.Ambient
	Lighting.OutdoorAmbient = preset.OutdoorAmbient
	Lighting.ColorShift_Top = preset.ColorShiftTop
	Lighting.ColorShift_Bottom = preset.ColorShiftBottom
	Lighting.EnvironmentDiffuseScale = preset.EnvironmentDiffuseScale
	Lighting.EnvironmentSpecularScale = preset.EnvironmentSpecularScale

	-- Atmosphere replaces the old FogStart/FogEnd fog. Push the old fog out
	-- of the way so it can't add a second, flat fog on top.
	Lighting.FogStart = 0
	Lighting.FogEnd = 100000

	local sky: Sky = getOrCreate("Sky")
	sky.SunAngularSize = preset.Sky.SunAngularSize
	sky.MoonAngularSize = preset.Sky.MoonAngularSize
	sky.StarCount = preset.Sky.StarCount
	sky.CelestialBodiesShown = preset.Sky.CelestialBodiesShown

	local atmosphere: Atmosphere = getOrCreate("Atmosphere")
	atmosphere.Density = preset.Atmosphere.Density
	atmosphere.Offset = preset.Atmosphere.Offset
	atmosphere.Color = preset.Atmosphere.Color
	atmosphere.Decay = preset.Atmosphere.Decay
	atmosphere.Glare = preset.Atmosphere.Glare
	atmosphere.Haze = preset.Atmosphere.Haze

	-- Default tonemapper: the modern, vivid filmic curve (Retro mimics the
	-- flat pre-2019 look).
	local grading: ColorGradingEffect = getOrCreate("ColorGradingEffect")
	trySet(grading, "TonemapperPreset", Enum.TonemapperPreset.Default)
	grading.Enabled = true

	-- Clouds live under Terrain, not Lighting.
	local cloudSettings = preset.Clouds
	local terrain = Workspace:FindFirstChildOfClass("Terrain")
	if terrain then
		local clouds = terrain:FindFirstChild("DriftlineClouds") :: Clouds?
		if cloudSettings and tierSettings.Clouds then
			if not clouds then
				for _, other in terrain:GetChildren() do
					if other:IsA("Clouds") then
						other:Destroy()
					end
				end
				local newClouds = Instance.new("Clouds")
				newClouds.Name = "DriftlineClouds"
				newClouds.Parent = terrain
				clouds = newClouds
			end
			local c = clouds :: Clouds
			c.Cover = cloudSettings.Cover
			c.Density = cloudSettings.Density
			c.Color = cloudSettings.Color
			c.Enabled = true
		elseif clouds then
			clouds.Enabled = false
		end
	end

	local post = preset.Post
	-- Cinematic: a little more contrast and saturation, for screenshots.
	local cinematic = tierSettings.CinematicPost

	local colorCorrection: ColorCorrectionEffect = getOrCreate("ColorCorrectionEffect")
	colorCorrection.Brightness = post.ColorCorrection.Brightness
	colorCorrection.Contrast = post.ColorCorrection.Contrast + (if cinematic then 0.05 else 0)
	colorCorrection.Saturation = post.ColorCorrection.Saturation + (if cinematic then 0.06 else 0)
	colorCorrection.TintColor = post.ColorCorrection.TintColor
	colorCorrection.Enabled = true

	local bloom: BloomEffect = getOrCreate("BloomEffect")
	bloom.Intensity = post.Bloom.Intensity * tierSettings.BloomScale
	bloom.Size = post.Bloom.Size
	bloom.Threshold = post.Bloom.Threshold
	bloom.Enabled = tierSettings.BloomScale > 0

	local sunRays: SunRaysEffect = getOrCreate("SunRaysEffect")
	sunRays.Intensity = post.SunRays.Intensity * tierSettings.SunRaysScale
	sunRays.Spread = post.SunRays.Spread
	sunRays.Enabled = tierSettings.SunRaysScale > 0
end

return LightingApplier
