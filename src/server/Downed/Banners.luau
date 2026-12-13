--[[
	Banners

	When a squadmate dies for good but the squad still stands, they leave a banner.
	A standing squadmate takes it (hold the prompt) and carries it to a respawn
	beacon (see Beacons.luau). Uncollected banners expire after
	DownedConfig.Banner.WindowSeconds and the player is then out for good.

	Each banner is a record with a state machine on the server:
	  created -> carried -> used      (carried -> created when the carrier goes down or leaves)
	  created -> expired
	so a duplicate pickup or a second respawn from the same banner is a no-op.

	No remotes: the pickup is a ProximityPrompt checked here (squad, state, distance).
]]

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local DownedConfig = require(ReplicatedStorage.Shared.Downed.DownedConfig)
local DownedShared = require(ReplicatedStorage.Shared.Downed.DownedShared)
local DownedMath = require(ReplicatedStorage.Shared.Downed.DownedMath)
local RemoteGuard = require(script.Parent.Parent.Security.RemoteGuard)
local Holds = require(script.Parent.Holds)

local PlayerAttributes = DownedShared.PlayerAttributes

local Banners = {}
Banners.__index = Banners

export type Banner = {
	id: number,
	owner: any, -- Roster.Combatant (the dead one)
	squadId: number,
	state: "created" | "carried" | "used" | "expired",
	diedAt: number,
	expiresAt: number,
	carrier: any?, -- Roster.Combatant
	part: Part,
	prompt: ProximityPrompt,
}

local BANNER_COLOR = Color3.fromRGB(120, 220, 255)

function Banners.new(service)
	local self = setmetatable({}, Banners)
	self.service = service
	self.list = {} :: { Banner }
	self._nextId = 1
	return self
end

local function folder(): Folder
	local existing = Workspace:FindFirstChild(DownedShared.BannersFolder)
	if existing and existing:IsA("Folder") then
		return existing
	end
	local created = Instance.new("Folder")
	created.Name = DownedShared.BannersFolder
	created.Parent = Workspace
	return created
end

local function groundBelow(position: Vector3): Vector3
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = { folder() }
	local hit = Workspace:Raycast(position + Vector3.new(0, 4, 0), Vector3.new(0, -60, 0), params)
	return if hit then hit.Position else position
end

function Banners:_setCarriedCount(combatant)
	local player = combatant and combatant.player
	if not player then
		return
	end
	local count = 0
	for _, banner in self.list do
		if banner.state == "carried" and banner.carrier == combatant then
			count += 1
		end
	end
	player:SetAttribute(PlayerAttributes.BannersCarried, count)
end

-- Creates the banner of a dead combatant at the given position.
function Banners:create(owner, position: Vector3): Banner
	local now = Workspace:GetServerTimeNow()
	local config = DownedConfig.Banner
	local part = Instance.new("Part")
	part.Name = "Banner_" .. owner.name
	part.Size = Vector3.new(1.2, 3.2, 0.25)
	part.Anchored = true
	part.CanCollide = false
	part.CanQuery = false
	part.Material = Enum.Material.Neon
	part.Color = BANNER_COLOR
	part.CFrame = CFrame.new(groundBelow(position) + Vector3.new(0, 2.2, 0))
	local light = Instance.new("PointLight")
	light.Color = BANNER_COLOR
	light.Range = 14
	light.Brightness = 1.5
	light.Parent = part

	local prompt = Instance.new("ProximityPrompt")
	prompt.ActionText = "Take banner"
	prompt.ObjectText = owner.name
	prompt.HoldDuration = config.PickupHoldSeconds
	prompt.MaxActivationDistance = config.Range
	prompt.RequiresLineOfSight = false
	prompt.Exclusivity = Enum.ProximityPromptExclusivity.OnePerButton
	prompt.KeyboardKeyCode = Enum.KeyCode.E
	prompt:SetAttribute("DriftlineSquadId", owner.squad.id)
	prompt.Parent = part

	local banner: Banner = {
		id = self._nextId,
		owner = owner,
		squadId = owner.squad.id,
		state = "created",
		diedAt = now,
		expiresAt = now + config.WindowSeconds,
		carrier = nil,
		part = part,
		prompt = prompt,
	}
	self._nextId += 1
	table.insert(self.list, banner)

	part:SetAttribute("BannerId", banner.id)
	part:SetAttribute("OwnerName", owner.name)
	part:SetAttribute("OwnerUserId", if owner.player then owner.player.UserId else 0)
	part:SetAttribute("SquadId", banner.squadId)
	part:SetAttribute("ExpiresAt", banner.expiresAt)
	part:SetAttribute("Carried", false)
	part:SetAttribute("PingKind", "Banner")
	part:SetAttribute("PingLabel", owner.name .. "'s banner")
	CollectionService:AddTag(part, DownedShared.BannerTag)
	CollectionService:AddTag(part, DownedShared.PingableTag)
	part.Parent = folder()

	Holds.bind(prompt, {
		triggered = function(player, heldFor)
			self:_onTriggered(banner, player, heldFor)
		end,
	})
	if owner.player then
		owner.player:SetAttribute(PlayerAttributes.BannerEndsAt, banner.expiresAt)
	end
	return banner
end

function Banners:_onTriggered(banner: Banner, player: Player, heldFor: number)
	local service = self.service
	local roster = service.match.roster
	local taker = roster and roster:get(player)
	if banner.state ~= "created" or not taker then
		return
	end
	local ok = service:isLive() and taker.alive and not taker.downed and taker.squad.id == banner.squadId
	if not ok then
		RemoteGuard.reject(player, "DownedBanner", "not allowed to take this banner")
		return
	end
	if not service:inRange(taker, banner.part.Position, DownedConfig.Banner.Range) then
		RemoteGuard.reject(player, "DownedBanner", "too far from the banner")
		return
	end
	local needed = DownedConfig.Banner.PickupHoldSeconds - DownedConfig.Revive.EarlyTolerance
	if heldFor < needed then
		RemoteGuard.reject(player, "DownedBanner", "completed too early")
		return
	end
	banner.state = "carried"
	banner.carrier = taker
	banner.part.Transparency = 1
	banner.part.Parent = nil -- hidden while carried; the record keeps the part
	banner.prompt.Enabled = false
	banner.part:SetAttribute("Carried", true)
	self:_setCarriedCount(taker)
	service:feed(taker.name .. " took " .. banner.owner.name .. "'s banner")
end

-- Banners a combatant carries, oldest first.
function Banners:carriedBy(combatant): { Banner }
	local result = {}
	for _, banner in self.list do
		if banner.state == "carried" and banner.carrier == combatant then
			table.insert(result, banner)
		end
	end
	return result
end

-- The carrier went down, died or left: banners go back on the ground, no expiry.
function Banners:dropCarried(carrier, position: Vector3?)
	for _, banner in self:carriedBy(carrier) do
		banner.state = "created"
		banner.carrier = nil
		banner.expiresAt = math.huge
		banner.part.CFrame = CFrame.new(groundBelow(position or Vector3.zero) + Vector3.new(0, 2.2, 0))
		banner.part.Transparency = 0
		banner.part:SetAttribute("Carried", false)
		banner.part:SetAttribute("ExpiresAt", banner.expiresAt)
		banner.prompt.Enabled = true
		banner.part.Parent = folder()
		if banner.owner.player then
			banner.owner.player:SetAttribute(PlayerAttributes.BannerEndsAt, 0)
		end
	end
	self:_setCarriedCount(carrier)
end

local function destroyBanner(banner: Banner)
	if banner.part then
		banner.part:Destroy()
	end
end

-- A beacon used this banner: it is spent.
function Banners:consume(banner: Banner)
	if banner.state ~= "carried" then
		return false
	end
	local carrier = banner.carrier
	banner.state = "used"
	banner.carrier = nil
	destroyBanner(banner)
	self:_setCarriedCount(carrier)
	return true
end

-- Removes every banner of a squad (squad wiped) or all of them (match end).
function Banners:destroySquad(squadId: number?)
	for index = #self.list, 1, -1 do
		local banner = self.list[index]
		if squadId == nil or banner.squadId == squadId then
			local carrier = banner.carrier
			banner.state = "expired"
			banner.carrier = nil
			destroyBanner(banner)
			table.remove(self.list, index)
			if carrier then
				self:_setCarriedCount(carrier)
			end
		end
	end
end

-- Removes the banners that belong to one dead player (they left the game).
function Banners:destroyOwnedBy(owner)
	for index = #self.list, 1, -1 do
		local banner = self.list[index]
		if banner.owner == owner then
			local carrier = banner.carrier
			banner.state = "expired"
			banner.carrier = nil
			destroyBanner(banner)
			table.remove(self.list, index)
			if carrier then
				self:_setCarriedCount(carrier)
			end
		end
	end
end

-- Expires banners on the ground whose window has passed. Returns the owners to eliminate.
function Banners:tick(now: number): { any }
	local expired = {}
	for index = #self.list, 1, -1 do
		local banner = self.list[index]
		if
			banner.state == "created"
			and DownedMath.bannerExpired(banner.diedAt, now, DownedConfig.Banner.WindowSeconds)
		then
			if banner.expiresAt ~= math.huge then
				banner.state = "expired"
				destroyBanner(banner)
				table.remove(self.list, index)
				table.insert(expired, banner.owner)
			end
		end
	end
	return expired
end

function Banners:clear()
	self:destroySquad(nil)
	local existing = Workspace:FindFirstChild(DownedShared.BannersFolder)
	if existing then
		existing:Destroy()
	end
	for _, player in Players:GetPlayers() do
		player:SetAttribute(PlayerAttributes.BannersCarried, 0)
		player:SetAttribute(PlayerAttributes.BannerEndsAt, 0)
	end
end

return Banners
