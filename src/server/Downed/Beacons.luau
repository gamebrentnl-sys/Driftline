--[[
	Beacons

	Respawn beacons. A standing squadmate who carries a banner holds the prompt for
	DownedConfig.Beacon.UseHoldSeconds and the banner's owner drops back into the
	match in a pod (see DownedService:respawn).

	Sites: parts tagged DriftlineRespawnBeaconSite (placed by the map), or the
	placeholder spots in DownedConfig.Beacon.Spots around the map centre.
	Beacons are rebuilt each match and removed when it ends. No remotes.
]]

local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local DownedConfig = require(ReplicatedStorage.Shared.Downed.DownedConfig)
local DownedShared = require(ReplicatedStorage.Shared.Downed.DownedShared)
local MatchConfig = require(ReplicatedStorage.Shared.Match.MatchConfig)
local RemoteGuard = require(script.Parent.Parent.Security.RemoteGuard)
local Holds = require(script.Parent.Holds)

local BEACON_COLOR = Color3.fromRGB(120, 220, 255)

local Beacons = {}
Beacons.__index = Beacons

export type Beacon = {
	model: Model,
	base: Part,
	prompt: ProximityPrompt,
	position: Vector3,
	readyAt: number, -- server time the beacon can be used again
}

function Beacons.new(service)
	local self = setmetatable({}, Beacons)
	self.service = service
	self.list = {} :: { Beacon }
	return self
end

local function folder(): Folder
	local existing = Workspace:FindFirstChild(DownedShared.BeaconsFolder)
	if existing and existing:IsA("Folder") then
		return existing
	end
	local created = Instance.new("Folder")
	created.Name = DownedShared.BeaconsFolder
	created.Parent = Workspace
	return created
end

local function groundAt(position: Vector3): Vector3
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = { folder() }
	local hit = Workspace:Raycast(position + Vector3.new(0, 800, 0), Vector3.new(0, -1600, 0), params)
	return if hit then hit.Position else position
end

local function part(
	name: string,
	size: Vector3,
	cframe: CFrame,
	color: Color3,
	material: Enum.Material,
	parent: Instance
)
	local p = Instance.new("Part")
	p.Name = name
	p.Size = size
	p.CFrame = cframe
	p.Color = color
	p.Material = material
	p.Anchored = true
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	p.Parent = parent
	return p
end

-- A simple pylon: wide base, mast, glowing cap.
function Beacons:_build(origin: CFrame): Beacon
	local model = Instance.new("Model")
	model.Name = "RespawnBeacon"
	local dark = Color3.fromRGB(45, 52, 60)
	local base =
		part("Base", Vector3.new(7, 1, 7), origin * CFrame.new(0, 0.5, 0), dark, Enum.Material.Metal, model)
	part("Mast", Vector3.new(1.4, 9, 1.4), origin * CFrame.new(0, 5.5, 0), dark, Enum.Material.Metal, model)
	local cap = part(
		"Cap",
		Vector3.new(2.6, 2.6, 2.6),
		origin * CFrame.new(0, 11.3, 0),
		BEACON_COLOR,
		Enum.Material.Neon,
		model
	)
	local light = Instance.new("PointLight")
	light.Color = BEACON_COLOR
	light.Range = 30
	light.Brightness = 2
	light.Parent = cap
	model.PrimaryPart = base

	local prompt = Instance.new("ProximityPrompt")
	prompt.ActionText = "Respawn squadmate"
	prompt.ObjectText = "Respawn beacon"
	prompt.HoldDuration = DownedConfig.Beacon.UseHoldSeconds
	prompt.MaxActivationDistance = DownedConfig.Beacon.Range
	prompt.RequiresLineOfSight = false
	prompt.Exclusivity = Enum.ProximityPromptExclusivity.OnePerButton
	prompt.KeyboardKeyCode = Enum.KeyCode.E
	prompt.Parent = base

	base:SetAttribute("PingKind", "Beacon")
	base:SetAttribute("PingLabel", "Respawn beacon")
	CollectionService:AddTag(base, DownedShared.BeaconTag)
	CollectionService:AddTag(base, DownedShared.PingableTag)
	model.Parent = folder()

	local beacon: Beacon =
		{ model = model, base = base, prompt = prompt, position = origin.Position, readyAt = 0 }
	Holds.bind(prompt, {
		began = function(player)
			self.service:onBusy(player, true)
		end,
		ended = function(player)
			self.service:onBusy(player, false)
		end,
		triggered = function(player, heldFor)
			self:_onTriggered(beacon, player, heldFor)
		end,
	})
	return beacon
end

-- Builds beacons for a match: marker parts first, placeholder spots when none exist.
function Beacons:build()
	self:clear()
	local sites = CollectionService:GetTagged(DownedShared.BeaconSiteTag)
	if #sites > 0 then
		for _, site in sites do
			if site:IsA("BasePart") then
				table.insert(self.list, self:_build(site.CFrame))
			end
		end
		return
	end
	local center = MatchConfig.Map.Center
	for _, offset in DownedConfig.Beacon.Spots do
		table.insert(self.list, self:_build(CFrame.new(groundAt(center + offset))))
	end
end

function Beacons:_enabledNow(): boolean
	local round = self.service.match.folder:GetAttribute("RingRound")
	return type(round) ~= "number" or round < DownedConfig.Beacon.DisableFromRound
end

function Beacons:_onTriggered(beacon: Beacon, player: Player, heldFor: number)
	local service = self.service
	local roster = service.match.roster
	local user = roster and roster:get(player)
	if not user then
		return
	end
	local function refuse(reason: string)
		RemoteGuard.reject(player, "DownedBeacon", reason)
	end
	if not service:isLive() or not user.alive or user.downed then
		return refuse("not allowed to use a beacon now")
	end
	local needed = DownedConfig.Beacon.UseHoldSeconds - DownedConfig.Revive.EarlyTolerance
	if heldFor < needed then
		return refuse("completed too early")
	end
	if not service:inRange(user, beacon.position, DownedConfig.Beacon.Range) then
		return refuse("too far from the beacon")
	end
	local now = Workspace:GetServerTimeNow()
	if now < beacon.readyAt or not self:_enabledNow() then
		return
	end
	-- Oldest carried banner whose owner can still come back.
	for _, banner in service.banners:carriedBy(user) do
		local owner = banner.owner
		if owner.recoverable and owner.squad.alive and owner.respawns < DownedConfig.MaxRespawnsPerPlayer then
			if service.banners:consume(banner) then
				beacon.readyAt = now + DownedConfig.Beacon.CooldownSeconds
				service:respawn(owner, beacon.position)
			end
			return
		end
	end
end

function Beacons:clear()
	for _, beacon in self.list do
		beacon.model:Destroy()
	end
	self.list = {}
	local existing = Workspace:FindFirstChild(DownedShared.BeaconsFolder)
	if existing then
		existing:Destroy()
	end
end

return Beacons
