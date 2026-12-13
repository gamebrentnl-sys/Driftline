--[[
	ZoneLighting (client)

	Blends Lighting between the outdoor preset and an interior profile when
	the camera enters a lighting zone (see shared LightingZones). Only this
	module changes these properties after LightingApplier has run, and it
	always blends from the preset's own values, so the two never fight:
	Graphics.client calls setBase() after every LightingApplier.apply().
]]

local CollectionService = game:GetService("CollectionService")
local Lighting = game:GetService("Lighting")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local GraphicsQuality = require(ReplicatedStorage.Shared.Graphics.GraphicsQuality)
local LightingPresets = require(ReplicatedStorage.Shared.Graphics.LightingPresets)
local LightingZones = require(ReplicatedStorage.Shared.Graphics.LightingZones)

local ZoneLighting = {}

local base = nil
local tierSettings = GraphicsQuality.Tiers.High
local alpha = 0
local activeProfile: LightingZones.Profile? = nil
local checkTimer = 0
local target = 0

local function inside(zone: BasePart, point: Vector3): boolean
	local localPoint = zone.CFrame:PointToObjectSpace(point)
	local half = zone.Size / 2
	return math.abs(localPoint.X) <= half.X
		and math.abs(localPoint.Y) <= half.Y
		and math.abs(localPoint.Z) <= half.Z
end

local function findZone(point: Vector3): LightingZones.Profile?
	for _, zone in CollectionService:GetTagged(LightingZones.Tag) do
		if zone:IsA("BasePart") and zone:IsDescendantOf(Workspace) and inside(zone, point) then
			local profile = LightingZones.Profiles[zone:GetAttribute("Profile") :: any]
			if profile then
				return profile
			end
		end
	end
	return nil
end

-- Call after LightingApplier.apply with the same preset and tier.
function ZoneLighting.setBase(presetName: string, tier: GraphicsQuality.Tier)
	base = LightingPresets.get(presetName)
	tierSettings = GraphicsQuality.Tiers[tier]
	ZoneLighting.apply()
end

function ZoneLighting.apply()
	if not base then
		return
	end
	local p = activeProfile
	local a = if p then alpha else 0
	local function mix(x: number, y: number): number
		return x + (y - x) * a
	end
	local post = base.Post
	Lighting.ExposureCompensation = base.ExposureCompensation + (if p then p.ExposureOffset * a else 0)
	if p then
		Lighting.Ambient = base.Ambient:Lerp(p.Ambient, a)
		Lighting.EnvironmentDiffuseScale = mix(base.EnvironmentDiffuseScale, p.EnvironmentDiffuseScale)
		Lighting.EnvironmentSpecularScale = mix(base.EnvironmentSpecularScale, p.EnvironmentSpecularScale)
	else
		Lighting.Ambient = base.Ambient
		Lighting.EnvironmentDiffuseScale = base.EnvironmentDiffuseScale
		Lighting.EnvironmentSpecularScale = base.EnvironmentSpecularScale
	end
	local bloom = Lighting:FindFirstChild("DriftlineBloomEffect") :: BloomEffect?
	if bloom and tierSettings.BloomScale > 0 then
		local bloomTarget = if p then p.Bloom else post.Bloom
		bloom.Intensity = mix(post.Bloom.Intensity, bloomTarget.Intensity) * tierSettings.BloomScale
		bloom.Size = mix(post.Bloom.Size, bloomTarget.Size)
		bloom.Threshold = mix(post.Bloom.Threshold, bloomTarget.Threshold)
	end
	local cc = Lighting:FindFirstChild("DriftlineColorCorrectionEffect") :: ColorCorrectionEffect?
	if cc then
		local cinematic = if tierSettings.CinematicPost then 1 else 0
		local contrast = if p then p.Contrast else post.ColorCorrection.Contrast
		local saturation = if p then p.Saturation else post.ColorCorrection.Saturation
		cc.Contrast = mix(post.ColorCorrection.Contrast, contrast) + 0.05 * cinematic
		cc.Saturation = mix(post.ColorCorrection.Saturation, saturation) + 0.06 * cinematic
		cc.TintColor = if p
			then post.ColorCorrection.TintColor:Lerp(p.TintColor, a)
			else post.ColorCorrection.TintColor
	end
end

function ZoneLighting.step(dt: number)
	checkTimer -= dt
	local camera = Workspace.CurrentCamera
	if checkTimer <= 0 and camera then
		checkTimer = 0.15
		local profile = findZone(camera.CFrame.Position)
		if profile then
			activeProfile = profile
		end
		target = if profile then 1 else 0
	end
	if alpha == target then
		return
	end
	local stepSize = dt / LightingZones.BlendTime
	alpha = if target > alpha then math.min(target, alpha + stepSize) else math.max(target, alpha - stepSize)
	ZoneLighting.apply()
end

return ZoneLighting
