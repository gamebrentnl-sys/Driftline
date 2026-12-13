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
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local GraphicsQuality = require(ReplicatedStorage.Shared.Graphics.GraphicsQuality)
local LightingPresets = require(ReplicatedStorage.Shared.Graphics.LightingPresets)
local LightingZones = require(ReplicatedStorage.Shared.Graphics.LightingZones)

local ZoneLighting = {}

-- Fires with the zone profile name, or nil when the camera is outdoors.
local zoneChanged = Instance.new("BindableEvent")
ZoneLighting.ZoneChanged = zoneChanged.Event

local base = nil
local tierSettings = GraphicsQuality.Tiers.High
local alpha = 0
local activeProfile: LightingZones.Profile? = nil
local activeName: string? = nil
local tierName: GraphicsQuality.Tier = "High"
local lastPrioritize: boolean? = nil
local checkTimer = 0
local target = 0

local function inside(zone: BasePart, point: Vector3): boolean
	local localPoint = zone.CFrame:PointToObjectSpace(point)
	local half = zone.Size / 2
	return math.abs(localPoint.X) <= half.X
		and math.abs(localPoint.Y) <= half.Y
		and math.abs(localPoint.Z) <= half.Z
end

local function findZone(point: Vector3): (LightingZones.Profile?, string?)
	for _, zone in CollectionService:GetTagged(LightingZones.Tag) do
		if zone:IsA("BasePart") and zone:IsDescendantOf(Workspace) and inside(zone, point) then
			local profile = LightingZones.Profiles[zone:GetAttribute("Profile") :: any]
			if profile then
				return profile, zone:GetAttribute("Profile") :: string
			end
		end
	end
	return nil, nil
end

-- Tiers that keep close-up shadow detail inside interiors.
local PRIORITIZE_TIERS = { High = true, Ultra = true, Cinematic = true }

local function setPrioritize(value: boolean)
	if value == lastPrioritize then
		return
	end
	lastPrioritize = value
	pcall(function()
		(Lighting :: any).PrioritizeLightingQuality = value
	end)
end

local function atmosphere(): Atmosphere?
	return Lighting:FindFirstChildOfClass("Atmosphere")
end

-- Call after LightingApplier.apply with the same preset and tier.
function ZoneLighting.setBase(presetName: string, tier: GraphicsQuality.Tier)
	base = LightingPresets.get(presetName)
	tierSettings = GraphicsQuality.Tiers[tier]
	tierName = tier
	-- LightingApplier.apply just reset this to false; make sure we re-send it.
	lastPrioritize = nil
	ZoneLighting.apply()
end

--[[
	Studio-only live tuning: Workspace attributes DL_Zone_<Profile>_<Field> override one
	profile value at runtime, so values can be tuned live and the final numbers then be
	baked into LightingZones.luau. Fields: ExposureOffset, EnvironmentDiffuseScale,
	Contrast, Saturation (numbers) and Ambient (Color3). Ignored outside Studio.
]]
local function tunedNumber(field: string, default: number): number
	if activeName and RunService:IsStudio() then
		local v = Workspace:GetAttribute(`DL_Zone_{activeName}_{field}`)
		if type(v) == "number" then
			return v
		end
	end
	return default
end

local function tunedColor(field: string, default: Color3): Color3
	if activeName and RunService:IsStudio() then
		local v = Workspace:GetAttribute(`DL_Zone_{activeName}_{field}`)
		if typeof(v) == "Color3" then
			return v
		end
	end
	return default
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
	setPrioritize(
		p ~= nil and a > 0.5 and p.PrioritizeLightingQuality == true and PRIORITIZE_TIERS[tierName] == true
	)
	local atmo = atmosphere()
	if atmo then
		local from = base.Atmosphere
		local to = if p and p.Atmosphere then p.Atmosphere else from
		atmo.Density = mix(from.Density, to.Density)
		atmo.Offset = mix(from.Offset, to.Offset)
		atmo.Color = from.Color:Lerp(to.Color, a)
		atmo.Decay = from.Decay:Lerp(to.Decay, a)
		atmo.Glare = mix(from.Glare, to.Glare)
		atmo.Haze = mix(from.Haze, to.Haze)
	end
	Lighting.ExposureCompensation = base.ExposureCompensation
		+ (if p then tunedNumber("ExposureOffset", p.ExposureOffset) * a else 0)
	if p then
		Lighting.Ambient = base.Ambient:Lerp(tunedColor("Ambient", p.Ambient), a)
		Lighting.EnvironmentDiffuseScale = mix(
			base.EnvironmentDiffuseScale,
			tunedNumber("EnvironmentDiffuseScale", p.EnvironmentDiffuseScale)
		)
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
		local cinematic = if tierSettings.CinematicPost then 1 - a else 0
		local contrast = if p then tunedNumber("Contrast", p.Contrast) else post.ColorCorrection.Contrast
		local saturation = if p
			then tunedNumber("Saturation", p.Saturation)
			else post.ColorCorrection.Saturation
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
		local profile, name = findZone(camera.CFrame.Position)
		if profile then
			activeProfile = profile
		end
		if name ~= activeName then
			activeName = name
			-- Readable from the Studio command bar / MCP to check a zone really applied.
			Lighting:SetAttribute("DL_ActiveZone", name or "")
			zoneChanged:Fire(name)
			-- Moving straight from one interior zone to another (corridor -> hall): alpha
			-- is already at its target, so the blend below would never run and the old
			-- zone's values would stay. Apply the new profile right away.
			if profile then
				ZoneLighting.apply()
			end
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

-- For the readout: profile name the camera is in now (nil = outdoor).
function ZoneLighting.currentZone(): string?
	return activeName
end

-- Studio live tuning (see tunedNumber): re-apply when a DL_Zone_ attribute changes.
if RunService:IsStudio() then
	local ok, signal = pcall(function()
		return Workspace.AttributeChanged
	end)
	if ok then
		signal:Connect(function(name)
			if string.sub(name, 1, 8) == "DL_Zone_" then
				ZoneLighting.apply()
			end
		end)
	end
end

return ZoneLighting
