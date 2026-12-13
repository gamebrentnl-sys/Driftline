--[[
	DownedHud

	Everything on screen for knockdowns, built with HudStyle:
	  - own bleedout bar, red vignette and a hint while downed
	  - a progress bar under the crosshair while you revive or are being revived
	  - world markers over downed squadmates, banners and (if you carry a banner) beacons
	  - a banner-window line for a dead player waiting for a respawn

	Reads attributes only (DownedShared). Squad-only: markers show for your own squad.
]]

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local DownedShared = require(ReplicatedStorage.Shared.Downed.DownedShared)
local HudStyle = require(script.Parent.Parent.Hud.HudStyle)
local UiTheme = require(game:GetService("ReplicatedStorage").Shared.Ui.UiTheme)

local COLORS = HudStyle.Colors
local CA = DownedShared.CharacterAttributes
local PA = DownedShared.PlayerAttributes
local UPDATE = 0.1

local DownedHud = {}
DownedHud.__index = DownedHud

local function clock(seconds: number): string
	seconds = math.max(0, math.ceil(seconds))
	return string.format("%d:%02d", seconds // 60, seconds % 60)
end

local function squadOf(player: Player): number
	local id = player:GetAttribute("SquadId")
	return if type(id) == "number" then id else 0
end

function DownedHud.new(player: Player)
	local self = setmetatable({}, DownedHud)
	self.player = player
	self._markers = {} :: { [Instance]: BillboardGui }
	self._spectateText = ""
	return self
end

function DownedHud:_build()
	local gui = HudStyle.screenGui(self.player, "DriftlineDowned", UiTheme.Layer.Modal, true)
	HudStyle.hideDuringPresentation(gui)
	self.gui = gui

	self.vignette = HudStyle.frame(gui, {
		Name = "Vignette",
		Size = UDim2.fromScale(1, 1),
		BackgroundColor3 = COLORS.Red,
		BackgroundTransparency = 1,
		ZIndex = 0,
	})

	-- Bleedout panel, bottom centre.
	local panel = HudStyle.panel(gui, {
		Name = "Bleedout",
		AnchorPoint = Vector2.new(0.5, 1),
		Position = UDim2.new(0.5, 0, 1, -120),
		Size = UDim2.fromOffset(360, 64),
		Visible = false,
	})
	self.bleedPanel = panel
	self.bleedTitle = HudStyle.text(panel, {
		Position = UDim2.fromOffset(14, 6),
		Size = UDim2.fromOffset(200, 22),
		Text = "DOWN",
		TextSize = 20,
		TextColor3 = COLORS.Red,
		TextXAlignment = Enum.TextXAlignment.Left,
	})
	self.bleedTime = HudStyle.text(panel, {
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.new(1, -14, 0, 4),
		Size = UDim2.fromOffset(120, 26),
		Text = "1:30",
		TextSize = 24,
		FontFace = HudStyle.MonoFont,
		TextXAlignment = Enum.TextXAlignment.Right,
	})
	local track = HudStyle.frame(panel, {
		Position = UDim2.fromOffset(14, 40),
		Size = UDim2.new(1, -28, 0, 8),
		BackgroundColor3 = COLORS.Empty,
	})
	self.bleedFill = HudStyle.frame(track, { Size = UDim2.fromScale(1, 1), BackgroundColor3 = COLORS.Red })

	self.hint = HudStyle.text(gui, {
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.62),
		Size = UDim2.fromOffset(500, 28),
		TextSize = 22,
		Text = "",
		Visible = false,
	})

	-- Revive bar under the crosshair.
	local bar = HudStyle.panel(gui, {
		Name = "ReviveBar",
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.fromScale(0.5, 0.56),
		Size = UDim2.fromOffset(240, 46),
		Visible = false,
	})
	self.reviveBar = bar
	self.reviveLabel = HudStyle.text(bar, {
		Position = UDim2.fromOffset(10, 4),
		Size = UDim2.new(1, -20, 0, 20),
		TextSize = 17,
		Text = "Reviving",
	})
	local reviveTrack = HudStyle.frame(bar, {
		Position = UDim2.fromOffset(10, 30),
		Size = UDim2.new(1, -20, 0, 6),
		BackgroundColor3 = COLORS.Empty,
	})
	self.reviveFill =
		HudStyle.frame(reviveTrack, { Size = UDim2.fromScale(0, 1), BackgroundColor3 = COLORS.Accent })

	-- Dead player's banner window, top centre.
	self.deadLine = HudStyle.text(gui, {
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.new(0.5, 0, 0, 90),
		Size = UDim2.fromOffset(600, 30),
		TextSize = 24,
		Text = "",
		Visible = false,
	})
end

-- Spectate.lua writes what it wants shown for a dead player.
function DownedHud:setDeadLine(text: string?)
	self._spectateText = text or ""
end

function DownedHud:_marker(target: Instance, adornee: BasePart): BillboardGui
	local existing = self._markers[target]
	if existing and existing.Parent then
		return existing
	end
	local billboard = Instance.new("BillboardGui")
	billboard.Name = "DriftlineDownedMarker"
	billboard.AlwaysOnTop = true
	billboard.Size = UDim2.fromOffset(120, 44)
	billboard.StudsOffset = Vector3.new(0, 3.2, 0)
	billboard.MaxDistance = 400
	billboard.Adornee = adornee
	billboard.ResetOnSpawn = false
	local label = HudStyle.text(billboard, {
		Name = "Label",
		Size = UDim2.fromScale(1, 1),
		TextSize = 16,
	})
	label.TextWrapped = true
	billboard.Parent = self.gui
	self._markers[target] = billboard
	return billboard
end

function DownedHud:_dropMarkers(keep: { [Instance]: boolean })
	for target, billboard in self._markers do
		if not keep[target] or not target.Parent then
			billboard:Destroy()
			self._markers[target] = nil
		end
	end
end

function DownedHud:_update()
	local player = self.player
	local character = player.Character
	local mySquad = squadOf(player)
	local now = Workspace:GetServerTimeNow()
	local downed = character ~= nil and character:GetAttribute(CA.Downed) == true

	-- Own bleedout.
	self.bleedPanel.Visible = downed
	self.vignette.BackgroundTransparency = 1
	if downed and character then
		local endsAt = character:GetAttribute(CA.DownEndsAt)
		local duration = character:GetAttribute(CA.DownDuration)
		local left = if type(endsAt) == "number" then math.max(endsAt - now, 0) else 0
		local total = if type(duration) == "number" and duration > 0 then duration else 90
		self.bleedTime.Text = clock(left)
		self.bleedFill.Size = UDim2.fromScale(math.clamp(left / total, 0, 1), 1)
		local pulse = 0.5 + 0.5 * math.sin(os.clock() * (2 + 6 * (1 - math.clamp(left / total, 0, 1))))
		local reduced = HudStyle.reducedEffects()
		self.vignette.BackgroundTransparency = 0.88 - (if reduced then 0.04 else 0.08 * pulse)
		local progress = character:GetAttribute(CA.ReviveProgress)
		local beingRevived = type(progress) == "number" and progress > 0
		self.hint.Visible = true
		self.hint.Text = if beingRevived then "Being revived" else "Waiting for a squadmate"
	else
		self.hint.Visible = false
	end

	-- Revive bar: yours (reviving someone) or being revived.
	local barText: string? = nil
	local barProgress = 0
	local barColor = COLORS.Accent
	if downed and character then
		local progress = character:GetAttribute(CA.ReviveProgress)
		if type(progress) == "number" and progress > 0 then
			barText, barProgress, barColor = "Being revived", progress, Color3.fromRGB(110, 230, 140)
		end
	elseif character and character:GetAttribute(CA.Reviving) == true then
		for _, other in Players:GetPlayers() do
			local otherCharacter = other.Character
			if other ~= player and otherCharacter and otherCharacter:GetAttribute(CA.Downed) == true then
				local progress = otherCharacter:GetAttribute(CA.ReviveProgress)
				if squadOf(other) == mySquad and type(progress) == "number" and progress > 0 then
					barText, barProgress = "Reviving " .. other.DisplayName, progress
				end
			end
		end
	end
	self.reviveBar.Visible = barText ~= nil
	if barText then
		self.reviveLabel.Text = barText
		self.reviveFill.Size = UDim2.fromScale(barProgress, 1)
		self.reviveFill.BackgroundColor3 = barColor
	end

	-- Dead player waiting for a banner.
	self.deadLine.Visible = self._spectateText ~= ""
	self.deadLine.Text = self._spectateText

	-- World markers for the squad.
	local keep: { [Instance]: boolean } = {}
	if mySquad ~= 0 then
		for _, other in Players:GetPlayers() do
			local otherCharacter = other.Character
			local root = otherCharacter and otherCharacter:FindFirstChild("HumanoidRootPart")
			if
				other ~= player
				and squadOf(other) == mySquad
				and otherCharacter
				and root
				and root:IsA("BasePart")
				and otherCharacter:GetAttribute(CA.Downed) == true
			then
				local endsAt = otherCharacter:GetAttribute(CA.DownEndsAt)
				local left = if type(endsAt) == "number" then math.max(endsAt - now, 0) else 0
				local label = self:_marker(otherCharacter, root):FindFirstChild("Label") :: TextLabel
				label.Text = other.DisplayName .. "\nDOWN " .. clock(left)
				label.TextColor3 = COLORS.Red
				keep[otherCharacter] = true
			end
		end
		for _, banner in CollectionService:GetTagged(DownedShared.BannerTag) do
			if banner:IsA("BasePart") and banner:GetAttribute("SquadId") == mySquad and banner.Parent then
				local expires = banner:GetAttribute("ExpiresAt")
				local text = if type(expires) == "number" and expires ~= math.huge
					then clock(expires - now)
					else "carry me"
				local label = self:_marker(banner, banner):FindFirstChild("Label") :: TextLabel
				label.Text = tostring(banner:GetAttribute("OwnerName")) .. "\nBanner " .. text
				label.TextColor3 = COLORS.Accent
				keep[banner] = true
			end
		end
		if (player:GetAttribute(PA.BannersCarried) or 0) > 0 then
			for _, beacon in CollectionService:GetTagged(DownedShared.BeaconTag) do
				if beacon:IsA("BasePart") and beacon.Parent then
					local label = self:_marker(beacon, beacon):FindFirstChild("Label") :: TextLabel
					label.Text = "Respawn beacon"
					label.TextColor3 = COLORS.Amber
					keep[beacon] = true
				end
			end
		end
	end
	self:_dropMarkers(keep)
end

function DownedHud:start()
	self:_build()
	local accumulator = 0
	RunService.RenderStepped:Connect(function(dt)
		accumulator += dt
		if accumulator >= UPDATE then
			accumulator = 0
			self:_update()
		end
	end)
end

return DownedHud
