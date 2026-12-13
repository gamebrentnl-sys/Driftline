--[[
	PingMarkers

	Draws every active ping as a screen-space marker (icon, label, distance,
	owner pip, reply pips), clamped to the screen edge with an arrow when it is
	off-screen or behind you, plus an optional world beam for location pings.

	  PingMarkers.new(gui, PingClient)
	  markers:markerAt(crosshair: Vector2, radiusPx: number) -> record?   nearest on-screen marker
	  markers:destroy()
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local Workspace = game:GetService("Workspace")

local PingConfig = require(ReplicatedStorage.Shared.Ping.PingConfig)
local PingKinds = require(ReplicatedStorage.Shared.Ping.PingKinds)
local PingMath = require(ReplicatedStorage.Shared.Ping.PingMath)
local HudStyle = require(script.Parent.Parent.Hud.HudStyle)
local Icon = require(script.Parent.Parent.Ui.Icon)
local UiTheme = require(ReplicatedStorage.Shared.Ui.UiTheme)
local PingColors = require(script.Parent.PingColors)

local CONFIG = PingConfig.Markers
local player = Players.LocalPlayer

local PingMarkers = {}
PingMarkers.__index = PingMarkers

local BEAM_KINDS =
	{ Going = true, Looting = true, Attacking = true, Defending = true, Watching = true, Regroup = true }

local function buildMarker(parent: Instance, index: number)
	local root = Instance.new("CanvasGroup")
	root.Name = "Marker" .. index
	root.AnchorPoint = Vector2.new(0.5, (14 + CONFIG.IconPx / 2) / 100) -- the icon's centre sits on the point
	root.BackgroundTransparency = 1
	root.Size = UDim2.fromOffset(150, 100)
	root.Visible = false
	local scale = Instance.new("UIScale")
	scale.Parent = root
	root.Parent = parent

	local iconHolder = HudStyle.frame(root, {
		Name = "IconHolder",
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.new(0.5, 0, 0, 14),
		Size = UDim2.fromOffset(CONFIG.IconPx, CONFIG.IconPx),
		BackgroundTransparency = 1,
	})
	local ownerPip = HudStyle.frame(root, {
		Name = "OwnerPip",
		AnchorPoint = Vector2.new(1, 0.5),
		Position = UDim2.new(0.5, -CONFIG.IconPx / 2 - 6, 0, 14 + CONFIG.IconPx / 2),
		Size = UDim2.fromOffset(7, 7),
	})
	local pipCorner = Instance.new("UICorner")
	pipCorner.CornerRadius = UDim.new(1, 0)
	pipCorner.Parent = ownerPip
	local replyPips = {}
	for i = 1, 3 do
		local pip = HudStyle.frame(root, {
			Name = "ReplyPip" .. i,
			AnchorPoint = Vector2.new(0, 0.5),
			Position = UDim2.new(0.5, CONFIG.IconPx / 2 + 6, 0, 14 + CONFIG.IconPx / 2 + (i - 2) * 9),
			Size = UDim2.fromOffset(7, 7),
			Visible = false,
		})
		local corner = Instance.new("UICorner")
		corner.CornerRadius = UDim.new(1, 0)
		corner.Parent = pip
		table.insert(replyPips, pip)
	end
	local label = HudStyle.text(root, {
		Name = "Label",
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.new(0.5, 0, 0, 14 + CONFIG.IconPx + 2),
		Size = UDim2.fromOffset(150, 18),
		TextStrokeTransparency = 0.3,
	})
	UiTheme.applyType(label, "Caption")
	label.TextStrokeColor3 = UiTheme.Color.Ink
	local distance = HudStyle.text(root, {
		Name = "Distance",
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.new(0.5, 0, 0, 14 + CONFIG.IconPx + 18),
		Size = UDim2.fromOffset(150, 20),
		TextColor3 = UiTheme.Color.TextSecondary,
		TextStrokeTransparency = 0.3,
	})
	UiTheme.applyType(distance, "NumeralS")
	distance.TextStrokeColor3 = UiTheme.Color.Ink
	local arrow = HudStyle.text(root, {
		Name = "Arrow",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.new(0.5, 0, 0, 14 + CONFIG.IconPx / 2),
		Size = UDim2.fromOffset(20, 20),
		Text = "▲",
		TextSize = 14,
		Visible = false,
	})
	return {
		root = root,
		scale = scale,
		iconHolder = iconHolder,
		ownerPip = ownerPip,
		replyPips = replyPips,
		label = label,
		distance = distance,
		arrow = arrow,
		drawnIcon = nil :: string?,
		drawnSize = 0,
		recordId = nil :: number?,
		shownAt = 0,
	}
end

function PingMarkers.new(gui: Instance, client: any)
	local self = setmetatable({}, PingMarkers)
	self._client = client
	self._gui = gui
	self._pool = {}
	self._screen = {} :: { [number]: { pos: Vector2, record: any } } -- on-screen markers this frame
	self._beams = {} :: { [number]: Part }
	for i = 1, CONFIG.Pool do
		table.insert(self._pool, buildMarker(gui, i))
	end

	RunService:BindToRenderStep("DriftlinePings", Enum.RenderPriority.Camera.Value + 1, function()
		self:_step()
	end)
	self._connections = {
		client.events.added:Connect(function(record)
			self:_onAdded(record)
		end),
		client.events.removed:Connect(function(record)
			self:_removeBeam(record.id)
		end),
	}
	return self
end

-- ─── Beams ──────────────────────────────────────────────────────────────────

local function fxFolder(): Folder
	local folder = Workspace:FindFirstChild("DriftlineClientFx")
	if not folder then
		folder = Instance.new("Folder")
		folder.Name = "DriftlineClientFx"
		folder.Parent = Workspace
	end
	return folder :: Folder
end

function PingMarkers:_onAdded(record: any)
	if not BEAM_KINDS[record.kind] then
		return
	end
	if player:GetAttribute(PingConfig.Settings.Beam) == false then
		return
	end
	if player:GetAttribute("DL_GraphicsQuality") == "Low" then
		return
	end
	if self._client.isMuted(record.ownerUserId) then
		return
	end
	local part = Instance.new("Part")
	part.Name = "PingBeam"
	part.Anchored = true
	part.CanCollide = false
	part.CanQuery = false
	part.CanTouch = false
	part.CastShadow = false
	part.Material = Enum.Material.Neon
	part.Color = PingColors.forRecord(record)
	part.Size = Vector3.new(0.25, 40, 0.25)
	part.CFrame = CFrame.new(record.pos + Vector3.new(0, 20, 0))
	part.Transparency = 0.35
	part:AddTag("DriftlineDecor")
	part.Parent = fxFolder()
	self._beams[record.id] = part
	TweenService:Create(part, TweenInfo.new(4, Enum.EasingStyle.Quad), { Transparency = 1 }):Play()
end

function PingMarkers:_removeBeam(id: number)
	local part = self._beams[id]
	if part then
		self._beams[id] = nil
		part:Destroy()
	end
end

-- ─── Per-frame drawing ──────────────────────────────────────────────────────

-- Atlas ids for the ping kinds (line art in Hud/Icons covers them until the atlas exists).
local ATLAS_ICONS = {
	PingGoing = "ping_going",
	PingEnemy = "ping_enemy",
	PingItem = "ping_loot",
	PingLooting = "ping_loot",
	PingDeath = "skull_squad",
	PingBanner = "banner",
	PingBeacon = "beacon",
	PingAttacking = "ping_enemy",
	PingDefending = "ping_defend",
	PingWatching = "ping_watch",
	PingHeard = "ping_watch",
	PingAvoid = "ping_danger",
	PingRegroup = "ping_going",
	PingHelp = "ping_ack",
	PingHealing = "heal_incoming",
}

local function drawIcon(marker: any, iconId: string, size: number, color: Color3)
	if marker.drawnIcon ~= iconId or marker.drawnSize ~= size then
		marker.iconHolder:ClearAllChildren()
		marker.iconHolder.Size = UDim2.fromOffset(size, size)
		local drawn = Icon.new(marker.iconHolder, ATLAS_ICONS[iconId], size, color, iconId)
		drawn.Name = "Icon"
		marker.drawnIcon = iconId
		marker.drawnSize = size
		marker.drawnColor = color
	elseif marker.drawnColor ~= color then
		local holder = marker.iconHolder:FindFirstChild("Icon")
		if holder then
			Icon.setColor(holder :: GuiObject, color)
		end
		marker.drawnColor = color
	end
end

local function visibleRecords(client: any): { any }
	local list = client.active()
	local maxVisible = CONFIG.MaxVisible
	-- Beyond the cap the oldest non-enemy markers hide.
	local i = 1
	while #list > maxVisible and i <= #list do
		local kind = PingKinds.List[list[i].kind]
		if kind and kind.slot ~= "Enemy" then
			table.remove(list, i)
		else
			i += 1
		end
	end
	while #list > maxVisible do
		table.remove(list, 1)
	end
	return list
end

function PingMarkers:_step()
	local camera = Workspace.CurrentCamera
	table.clear(self._screen)
	if not camera then
		return
	end
	local viewport = camera.ViewportSize
	local hidden = HudStyle.presentationActive()
	local list = if hidden then {} else visibleRecords(self._client)
	local scaleFactor = HudStyle.scaleFor(viewport)
		* math.clamp(self._client.setting(PingConfig.Settings.Scale, 1), 0.75, 1.5)
	local reduced = self._client.setting("DL_ReducedMotion", false)
	local t = Workspace:GetServerTimeNow()
	local centre = viewport / 2
	local cameraPos = camera.CFrame.Position
	local iconSize = math.floor(
		CONFIG.IconPx * math.clamp(self._client.setting(PingConfig.Settings.Scale, 1), 0.75, 1.5) + 0.5
	)

	for index, marker in self._pool do
		local record = list[index]
		if not record then
			marker.root.Visible = false
			marker.recordId = nil
		else
			local kind = PingKinds.List[record.kind] or PingKinds.List.System
			local projected = camera:WorldToViewportPoint(record.pos)
			local point, onScreen, angle = PingMath.clampToEdge(
				Vector2.new(projected.X, projected.Y),
				projected.Z,
				viewport,
				CONFIG.EdgeInset
			)
			marker.root.Visible = true
			marker.root.Position = UDim2.fromOffset(point.X, point.Y)
			if marker.recordId ~= record.id then
				marker.recordId = record.id
				marker.shownAt = os.clock()
			end
			local color = PingColors.forRecord(record)
			drawIcon(marker, kind.icon, iconSize, color)

			-- Pop on appearance, smaller when an enemy marker gets old.
			local pop = 1
			if not reduced then
				local age = os.clock() - marker.shownAt
				pop = 1 + 0.25 * math.max(0, 1 - age / 0.15)
			end
			local old = if kind.slot == "Enemy" and t - record.createdAt > 3 then 0.85 else 1
			marker.scale.Scale = scaleFactor * pop * old

			-- Fade out over the last FadeTime seconds.
			local remaining = record.expiresAt - t
			marker.root.GroupTransparency = if remaining < CONFIG.FadeTime
				then 0.7 * (1 - math.max(remaining, 0) / CONFIG.FadeTime)
				else 0

			-- Text: label only near the crosshair, distance always.
			local fromCentre = (point - centre).Magnitude
			local showLabel = onScreen and fromCentre < viewport.Y * 0.35
			marker.label.Visible = showLabel or fromCentre < 80
			local text = record.label
			if not text or text == "" then
				text = kind.label
			end
			local dibs = false
			for _, replyKind in record.replies do
				if replyKind == "Dibs" then
					dibs = true
				end
			end
			marker.label.Text = string.upper(if dibs then "DIBS · " .. text else text)
			marker.label.TextColor3 = color
			marker.distance.Text =
				PingMath.formatDistance((record.pos - cameraPos).Magnitude, PingConfig.StudsToMetres)

			-- Owner pip and reply pips (one per squadmate who answered).
			marker.ownerPip.BackgroundColor3 = PingColors.squad(record.ownerUserId)
			marker.ownerPip.Visible = record.ownerUserId ~= 0
			local pipIndex = 0
			for userIdText in record.replies do
				pipIndex += 1
				local pip = marker.replyPips[pipIndex]
				if pip then
					pip.Visible = true
					pip.BackgroundColor3 = PingColors.squad(tonumber(userIdText) or 0)
				end
			end
			for i = pipIndex + 1, #marker.replyPips do
				marker.replyPips[i].Visible = false
			end

			-- Arrow for off-screen markers.
			marker.arrow.Visible = not onScreen
			if not onScreen then
				marker.arrow.Rotation = angle
				marker.arrow.TextColor3 = color
				local radians = math.rad(angle)
				marker.arrow.Position = UDim2.new(
					0.5 + math.sin(radians) * 0.17,
					0,
					0,
					14 + iconSize / 2 - math.cos(radians) * 24
				)
			end

			if onScreen then
				self._screen[record.id] = { pos = point, record = record }
			end
		end
	end
end

-- The on-screen marker nearest to `crosshair` within radiusPx, or nil.
function PingMarkers:markerAt(crosshair: Vector2, radiusPx: number): any?
	local best, bestDistance = nil, radiusPx
	for _, entry in self._screen do
		local distance = (entry.pos - crosshair).Magnitude
		if distance < bestDistance then
			best, bestDistance = entry.record, distance
		end
	end
	return best
end

function PingMarkers:destroy()
	RunService:UnbindFromRenderStep("DriftlinePings")
	for _, connection in self._connections do
		connection:Disconnect()
	end
	for id in self._beams do
		self:_removeBeam(id)
	end
	self._gui:Destroy()
end

return PingMarkers
