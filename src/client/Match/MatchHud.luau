--[[
	MatchHud

	The match interface (our own design, laid out the way the genre does it):
	  - top left: minimap drawn from the real map (Hud/Minimap), with the ring,
	    the next ring, the ship path, area names, you and your squad; under it
	    the ring timer and damage
	  - top centre: compass (Hud/Compass) and the "entering <area>" banner
	  - top right: squads and players left, and the feed under them
	  - centre: short banners (jumpmaster, ring closing, squad eliminated)
	  - bottom centre: controls and the skydive readout (altitude, speed)
	  - full screen at the end: champions or your placement

	Lobby: the compass and a status panel (waiting / countdown) show; the
	minimap and match counters appear once a match runs.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local HudConfig = require(ReplicatedStorage.Shared.Hud.HudConfig)
local MatchShared = require(ReplicatedStorage.Shared.Match.MatchShared)
local HudStyle = require(script.Parent.Parent.Hud.HudStyle)
local UiTheme = require(game:GetService("ReplicatedStorage").Shared.Ui.UiTheme)
local Minimap = require(script.Parent.Parent.Hud.Minimap)
local Compass = require(script.Parent.Parent.Hud.Compass)
local HudRects = require(script.Parent.Parent.Ui.HudRects)
local Icon = require(script.Parent.Parent.Ui.Icon)
local Motion = require(script.Parent.Parent.Ui.Motion)
local Plate = require(script.Parent.Parent.Ui.Plate)
local OutOfBoundsWarning = require(script.Parent.Parent.Hud.OutOfBoundsWarning)
local Locations = require(script.Parent.Parent.Hud.Locations)
local MapZones = require(script.Parent.Parent.Hud.MapZones)
local PingClient = require(script.Parent.Parent.Ping.PingClient)
local PingColors = require(script.Parent.Parent.Ping.PingColors)
local MatchConfig = require(ReplicatedStorage.Shared.Match.MatchConfig)
local RingMath = require(ReplicatedStorage.Shared.Match.RingMath)

local States = MatchShared.States
local PlayerAttributes = MatchShared.PlayerAttributes
local CharacterAttributes = MatchShared.CharacterAttributes

local COLORS = HudStyle.Colors
local T = UiTheme.Color
local MARGIN = HudStyle.Margin
local ARENA_NAME = "DriftlineArena"
local TOPBAR_GAP = 12

local MatchHud = {}
MatchHud.__index = MatchHud

local function clock(seconds: number): string
	seconds = math.max(math.ceil(seconds), 0)
	return string.format("%d:%02d", seconds // 60, seconds % 60)
end

-- Top of the top-left column in canvas pixels: below Roblox's top bar buttons
-- (GuiService.TopbarInset, screen pixels) with a gap, never above the margin.
function MatchHud.columnTop(topbarBottomPx: number, scale: number): number
	return math.max(MARGIN, topbarBottomPx / math.max(scale, 0.01) + TOPBAR_GAP)
end

function MatchHud.new(folder: Folder, ring: any, drop: any, skydive: any)
	local self = setmetatable({}, MatchHud)
	self._folder = folder
	self._ring = ring
	self._drop = drop
	self._skydive = skydive
	self._player = Players.LocalPlayer
	self._feed = {} :: { { frame: Frame, expires: number } }
	self._locations = Locations.new()
	self._zones = MapZones.new()
	self._zoneLabel = nil :: string?
	self._currentArea = nil :: string?
	self._areaToken = 0
	self:_build()
	return self
end

function MatchHud:_label(parent: Instance, token: string, props: { [string]: any }): TextLabel
	local l = Instance.new("TextLabel")
	l.BackgroundTransparency = 1
	l.BorderSizePixel = 0
	l.TextColor3 = T.TextPrimary
	l.TextStrokeColor3 = T.Ink
	l.TextStrokeTransparency = 0.6
	UiTheme.applyType(l, token)
	for key, value in props do
		(l :: any)[key] = value
	end
	l.Parent = parent
	return l
end

-- One counter plate: icon, big number, caption. Returns the plate and the number label.
function MatchHud:_counter(parent: Instance, iconId: string, caption: string, width: number, edge: Color3)
	local plate = Plate.new(parent, {
		style = "Hud",
		name = iconId,
		size = UDim2.fromOffset(width, 44),
		edge = edge,
	})
	local icon = Icon.new(plate, iconId, 20, edge)
	icon.AnchorPoint = Vector2.new(0, 0.5)
	icon.Position = UDim2.new(0, 12, 0.5, 0)
	local number = self:_label(plate, "NumeralL", {
		Position = UDim2.fromOffset(38, 0),
		Size = UDim2.fromOffset(56, 44),
		TextXAlignment = Enum.TextXAlignment.Left,
	})
	local punch = Instance.new("UIScale")
	punch.Name = "Punch"
	punch.Parent = number
	if caption ~= "" then
		self:_label(plate, "Caption", {
			Position = UDim2.fromOffset(96, 0),
			Size = UDim2.new(1, -102, 1, 0),
			Text = caption,
			TextXAlignment = Enum.TextXAlignment.Left,
			TextColor3 = T.TextSecondary,
			TextStrokeTransparency = 1,
		})
	end
	return plate, number
end

-- A small chip with a Caption label and a NumeralM value (skydive altitude, speed).
function MatchHud:_chip(parent: Instance, caption: string, x: number)
	local chip = Plate.new(parent, {
		style = "Chip",
		name = caption,
		position = UDim2.fromOffset(x, 0),
		size = UDim2.fromOffset(172, 44),
	})
	self:_label(chip, "Caption", {
		Position = UDim2.fromOffset(10, 0),
		Size = UDim2.fromOffset(60, 44),
		Text = caption,
		TextXAlignment = Enum.TextXAlignment.Left,
		TextColor3 = T.TextSecondary,
		TextStrokeTransparency = 1,
	})
	local number = self:_label(chip, "NumeralM", {
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.new(1, -10, 0, 0),
		Size = UDim2.fromOffset(100, 44),
		TextXAlignment = Enum.TextXAlignment.Right,
	})
	return chip, number
end

-- Banner: kicker + title with thin rules, one queue, fade only (spec 7.3).
function MatchHud:_buildBanner(gui: Instance)
	local banner = HudStyle.frame(gui, {
		Name = "Banner",
		BackgroundTransparency = 1,
	})
	self._banner = banner
	self._bannerQueue = {} :: { { kicker: string, text: string, color: Color3, area: boolean } }
	self._bannerBusy = false
	self._bannerKicker = self:_label(banner, "Caption", {
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.fromScale(0.5, 0),
		Size = UDim2.fromOffset(200, 18),
		TextTransparency = 1,
	})
	self._bannerTitle = self:_label(banner, "Title", {
		Position = UDim2.fromOffset(0, 20),
		Size = UDim2.new(1, 0, 0, 36),
		TextTransparency = 1,
		TextStrokeTransparency = 1,
	})
	self._bannerRules = {}
	for _, side in { -1, 1 } do
		local rule = HudStyle.frame(banner, {
			AnchorPoint = Vector2.new(if side < 0 then 1 else 0, 0.5),
			Position = UDim2.new(0.5, side * 70, 0, 9),
			Size = UDim2.fromOffset(0, 1),
			BackgroundTransparency = 1,
		})
		table.insert(self._bannerRules, rule)
	end
end

function MatchHud:_place()
	local rects = HudRects.all()
	local map = rects.Minimap
	if map then
		self._minimap.frame.Position = UDim2.fromOffset(map.x, map.y)
		self._minimap.frame.Size = UDim2.fromOffset(map.w, map.h)
	end
	local ring, area, lobby, compass, banner, counters, feed, readout =
		rects.RingPanel,
		rects.AreaLine,
		rects.LobbyStatus,
		rects.Compass,
		rects.Banner,
		rects.Counters,
		rects.KillFeed,
		rects.SkydiveReadout
	if ring then
		HudRects.place(self._ringPanel, ring)
	end
	if area then
		HudRects.place(self._areaLabel, area)
	end
	if lobby then
		HudRects.place(self._lobbyPanel, lobby)
	end
	if compass then
		self._compass:resize(compass.w, nil)
		self._compass.frame.Position = UDim2.fromOffset(compass.x, compass.y)
	end
	if banner then
		HudRects.place(self._banner, banner)
	end
	if counters then
		HudRects.place(self._counters, counters)
	end
	if feed then
		HudRects.place(self._feedFrame, feed)
	end
	if readout then
		HudRects.place(self._readout, readout)
	end
	local ult = rects.Ultimate
	if ult then
		self._hint.Position = UDim2.fromOffset(ult.x + ult.w / 2, ult.y - 88)
	end
end

function MatchHud:_build()
	local gui = HudStyle.screenGui(self._player, "DriftlineMatchHud", UiTheme.Layer.Hud, true)
	self._gui = gui

	-- Top left: minimap, ring panel (match) or lobby status (outside a match), area line.
	self._minimap = Minimap.new(gui)
	self._uiScale = gui:FindFirstChildOfClass("UIScale")

	-- RingPanel: ring icon + state + timer, progress bar, damage / outside-ring caption.
	local ringPanel = Plate.new(gui, { style = "Hud", name = "RingPanel", edge = T.Ring })
	self._ringPanel = ringPanel
	self._ringIcon = Icon.new(ringPanel, "ring", 20, T.Ring)
	self._ringIcon.Position = UDim2.fromOffset(12, 8)
	self._ringLabel = self:_label(ringPanel, "Label", {
		Position = UDim2.fromOffset(38, 4),
		Size = UDim2.new(1, -110, 0, 26),
		TextXAlignment = Enum.TextXAlignment.Left,
		TextTruncate = Enum.TextTruncate.AtEnd,
	})
	self._ringTimer = self:_label(ringPanel, "NumeralM", {
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.new(1, -10, 0, 1),
		Size = UDim2.fromOffset(70, 28),
		TextXAlignment = Enum.TextXAlignment.Right,
	})
	local ringTrack = HudStyle.frame(ringPanel, {
		Name = "Track",
		Position = UDim2.fromOffset(12, 36),
		Size = UDim2.new(1, -24, 0, 4),
		BackgroundColor3 = T.Track,
		BackgroundTransparency = 0.35,
	})
	self._ringFill = HudStyle.frame(ringTrack, { Size = UDim2.fromScale(0, 1), BackgroundColor3 = T.Ring })
	self._ringCaption = self:_label(ringPanel, "Caption", {
		Position = UDim2.fromOffset(12, 40),
		Size = UDim2.new(1, -24, 0, 15),
		TextXAlignment = Enum.TextXAlignment.Left,
		TextColor3 = T.TextSecondary,
		TextStrokeTransparency = 1,
	})

	-- LobbyStatus: shown instead of the minimap column when there is no match.
	local lobby = Plate.new(gui, { style = "Hud", name = "LobbyStatus", edge = T.Accent })
	self._lobbyPanel = lobby
	self._lobbyLabel = self:_label(lobby, "Label", {
		Position = UDim2.fromOffset(14, 4),
		Size = UDim2.new(1, -90, 0, 26),
		TextXAlignment = Enum.TextXAlignment.Left,
		TextTruncate = Enum.TextTruncate.AtEnd,
	})
	self._lobbyBig = self:_label(lobby, "NumeralM", {
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.new(1, -10, 0, 1),
		Size = UDim2.fromOffset(70, 28),
		TextXAlignment = Enum.TextXAlignment.Right,
	})
	self._lobbySub = self:_label(lobby, "BodySmall", {
		Position = UDim2.fromOffset(14, 31),
		Size = UDim2.new(1, -24, 0, 20),
		TextXAlignment = Enum.TextXAlignment.Left,
		TextTruncate = Enum.TextTruncate.AtEnd,
		TextColor3 = T.TextSecondary,
		TextStrokeTransparency = 1,
	})
	self._areaLabel = self:_label(gui, "Caption", {
		Name = "Area",
		TextXAlignment = Enum.TextXAlignment.Left,
		TextColor3 = T.TextSecondary,
	})

	-- Top centre: compass and the banner (queued: one at a time).
	self._compass = Compass.new(gui)
	self._oob = OutOfBoundsWarning.new(gui)
	self:_buildBanner(gui)

	-- Top right: counters (squads left, your kills) and the kill feed.
	local counters = HudStyle.frame(gui, { Name = "Counters", BackgroundTransparency = 1 })
	self._counters = counters
	self._squadsPlate, self._squadsNumber = self:_counter(counters, "squads", "SQUADS LEFT", 200, T.Warn)
	self._killsPlate, self._killsNumber = self:_counter(counters, "kill", "", 110, T.Accent)
	self._killsPlate.Position = UDim2.fromOffset(200 + 8, 0)
	self._squadsPlate.Position = UDim2.fromOffset(0, 0)
	self._lastSquads, self._lastKills = nil, nil

	local feed = HudStyle.frame(gui, { Name = "Feed", BackgroundTransparency = 1 })
	local layout = Instance.new("UIListLayout")
	layout.HorizontalAlignment = Enum.HorizontalAlignment.Right
	layout.SortOrder = Enum.SortOrder.LayoutOrder
	layout.Padding = UDim.new(0, 2)
	layout.Parent = feed
	self._feedFrame = feed
	self._feedOrder = 0

	-- Bottom centre: contextual hint (ship / skydive) and the skydive readout chips.
	self._hint = self:_label(gui, "Label", {
		Name = "Hint",
		AnchorPoint = Vector2.new(0.5, 0),
		Size = UDim2.fromOffset(700, 24),
		TextColor3 = T.TextPrimary,
	})
	self._readout = Instance.new("Frame")
	self._readout.Name = "SkydiveReadout"
	self._readout.BackgroundTransparency = 1
	self._readout.Visible = false
	self._readout.Parent = gui
	self._altChip, self._altNumber = self:_chip(self._readout, "ALT", 0)
	self._speedChip, self._speedNumber = self:_chip(self._readout, "SPEED", 188)

	self:_place()
	HudRects.Changed:Connect(function()
		self:_place()
	end)

	-- End screen.
	local ending = HudStyle.frame(gui, {
		Name = "EndScreen",
		Size = UDim2.fromScale(1, 1),
		BackgroundColor3 = Color3.fromRGB(8, 11, 16),
		BackgroundTransparency = 0.3,
		Visible = false,
		ZIndex = 50,
	})
	local vignette = Instance.new("UIGradient")
	vignette.Rotation = 90
	vignette.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.2),
		NumberSequenceKeypoint.new(0.5, 0.6),
		NumberSequenceKeypoint.new(1, 0.2),
	})
	vignette.Parent = ending
	self._endCaption = HudStyle.text(ending, {
		Position = UDim2.fromScale(0, 0.3),
		Size = UDim2.new(1, 0, 0, 24),
		TextSize = 18,
		Text = "MATCH COMPLETE",
		TextColor3 = COLORS.Accent,
		ZIndex = 51,
	})
	self._endTitle = HudStyle.text(ending, {
		Position = UDim2.new(0, 0, 0.3, 26),
		Size = UDim2.new(1, 0, 0, 90),
		TextSize = 76,
		ZIndex = 51,
	})
	HudStyle.frame(ending, {
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.new(0.5, 0, 0.3, 124),
		Size = UDim2.fromOffset(420, 2),
		BackgroundColor3 = COLORS.Amber,
		ZIndex = 51,
	})
	self._endSubtitle = HudStyle.text(ending, {
		Position = UDim2.new(0, 0, 0.3, 136),
		Size = UDim2.new(1, 0, 0, 34),
		TextSize = 24,
		FontFace = HudStyle.font(Enum.FontWeight.SemiBold),
		TextColor3 = COLORS.TextDim,
		ZIndex = 51,
	})
	self._ending = ending
end

function MatchHud:start()
	RunService.RenderStepped:Connect(function()
		self:_step()
	end)
end

local BANNER_KICKERS = {
	ring = "RING",
	eliminated = "SQUAD",
	champion = "CHAMPIONS",
	jumpmaster = "SQUAD",
	info = "MATCH",
	area = "ENTERING",
}

-- Queue: one banner at a time; area entries are dropped if anything else waits (spec 7.3).
function MatchHud:showBanner(text: string, kind: string?)
	local key = kind or "info"
	local color = if key == "champion"
		then T.Warn
		elseif key == "eliminated" then T.DangerText
		elseif key == "ring" then T.Ring
		elseif key == "area" then T.Accent
		else T.TextPrimary
	if key == "area" and (self._bannerBusy or #self._bannerQueue > 0) then
		return
	end
	if key ~= "area" then
		for i = #self._bannerQueue, 1, -1 do
			if self._bannerQueue[i].area then
				table.remove(self._bannerQueue, i)
			end
		end
	end
	table.insert(self._bannerQueue, {
		kicker = BANNER_KICKERS[key] or "MATCH",
		text = string.upper(text),
		color = color,
		area = key == "area",
	})
	if not self._bannerBusy then
		task.spawn(function()
			self:_runBanners()
		end)
	end
end

function MatchHud:_runBanners()
	self._bannerBusy = true
	while #self._bannerQueue > 0 do
		local item = table.remove(self._bannerQueue, 1) :: any
		local kicker, title, banner = self._bannerKicker, self._bannerTitle, self._banner
		kicker.Text = item.kicker
		kicker.TextColor3 = item.color
		title.Text = item.text
		title.TextColor3 = T.TextPrimary
		-- Enter: fade in and 8 px down; hold 2.6 s; exit: fade only.
		local rest = banner.Position
		if not Motion.reduced() then
			banner.Position = rest - UDim2.fromOffset(0, 8)
		end
		Motion.tween(banner, UiTheme.Motion.Normal, { Position = rest })
		Motion.tween(kicker, UiTheme.Motion.Normal, { TextTransparency = 0 })
		Motion.tween(title, UiTheme.Motion.Normal, { TextTransparency = 0, TextStrokeTransparency = 0.6 })
		for _, rule in self._bannerRules do
			rule.BackgroundColor3 = item.color
			rule.BackgroundTransparency = 0.2
			rule.Size = UDim2.fromOffset(0, 1)
			Motion.tween(rule, UiTheme.Motion.Normal, { Size = UDim2.fromOffset(120, 1) })
		end
		task.wait(UiTheme.Motion.Normal.Time + 2.6)
		local out = TweenInfo.new(UiTheme.Motion.Slow.Time, Enum.EasingStyle.Quad)
		Motion.tween(kicker, out, { TextTransparency = 1 })
		Motion.tween(title, out, { TextTransparency = 1, TextStrokeTransparency = 1 })
		for _, rule in self._bannerRules do
			Motion.tween(rule, out, { BackgroundTransparency = 1 })
		end
		task.wait(UiTheme.Motion.Slow.Time)
	end
	self._bannerBusy = false
end

-- Kill feed (spec 7.4). Lines are plates sized to their content, newest on top.
local KILL_ICONS = { kill = "kill", knock = "knock", finish = "kill", ring = "ring_damage" }
local FEED_ROW_HEIGHT = 30
local KILL_FEED_LIFETIME = 6

local function feedNameColor(self, name: string?, userId: number?): Color3
	if userId and userId == self._player.UserId then
		return T.Accent
	end
	if userId then
		local other = Players:GetPlayerByUserId(userId)
		local mySquad = self._player:GetAttribute(PlayerAttributes.SquadId) or 0
		if other and mySquad ~= 0 and other:GetAttribute(PlayerAttributes.SquadId) == mySquad then
			local slot = other:GetAttribute(PlayerAttributes.SquadSlot) or 1
			return T.Squad[((slot - 1) % #T.Squad) + 1]
		end
	end
	if name and name == self._player.DisplayName then
		return T.Accent
	end
	return T.TextPrimary
end

function MatchHud:_feedRow(): (Frame, number)
	self._feedOrder += 1
	local row = Plate.new(self._feedFrame, { style = "Hud", name = "Line" })
	row.LayoutOrder = -self._feedOrder -- newest first
	row.AutomaticSize = Enum.AutomaticSize.X
	row.Size = UDim2.fromOffset(0, FEED_ROW_HEIGHT)
	local padding = Instance.new("UIPadding")
	padding.PaddingLeft = UDim.new(0, 10)
	padding.PaddingRight = UDim.new(0, 10)
	padding.Parent = row
	local list = Instance.new("UIListLayout")
	list.FillDirection = Enum.FillDirection.Horizontal
	list.VerticalAlignment = Enum.VerticalAlignment.Center
	list.Padding = UDim.new(0, 8)
	list.SortOrder = Enum.SortOrder.LayoutOrder
	list.Parent = row
	return row, self._feedOrder
end

function MatchHud:_trackFeed(row: Frame)
	table.insert(self._feed, { frame = row, expires = os.clock() + KILL_FEED_LIFETIME })
	while #self._feed > 5 do
		table.remove(self._feed, 1).frame:Destroy()
	end
end

local function feedText(
	self,
	parent: Instance,
	text: string,
	color: Color3,
	order: number,
	bold: boolean?
): TextLabel
	local label = self:_label(parent, "Body", {
		LayoutOrder = order,
		Size = UDim2.fromOffset(0, FEED_ROW_HEIGHT),
		AutomaticSize = Enum.AutomaticSize.X,
		Text = text,
		TextColor3 = color,
	})
	if bold then
		label.FontFace = UiTheme.font("Body", Enum.FontWeight.Bold)
	end
	return label
end

-- Plain line (server text): used for everything that is not a kill.
function MatchHud:addFeed(text: string)
	if self._player:GetAttribute("DL_KillFeed") == false then
		return
	end
	-- "<name> was eliminated" and "<name> was taken by the ring" become structured kills.
	local victim = string.match(text, "^(.+) was eliminated$")
	if victim then
		self:addKill({ victim = victim, kind = "kill" })
		return
	end
	local ringVictim = string.match(text, "^(.+) was taken by the ring$")
	if ringVictim then
		self:addKill({ victim = ringVictim, kind = "ring" })
		return
	end
	local row = self:_feedRow()
	feedText(self, row, text, T.TextPrimary, 1)
	self:_trackFeed(row)
end

--[[
	Structured kill line: killer name, icon (weapon silhouette, knock, kill or ring), victim name.
	  { killer: string?, killerUserId: number?, victim: string, victimUserId: number?,
	    weaponId: string?, kind: "kill" | "knock" | "finish" | "ring" }
	Without a killer (the server does not send one yet) the line is icon + victim.
]]
function MatchHud:addKill(info: { [string]: any })
	if self._player:GetAttribute("DL_KillFeed") == false then
		return
	end
	local kind = info.kind or "kill"
	local row = self:_feedRow()
	local colorOf = function(name, userId)
		return feedNameColor(self, name, userId)
	end
	if info.killer then
		local killerColor = colorOf(info.killer, info.killerUserId)
		feedText(self, row, tostring(info.killer), killerColor, 1, killerColor == T.Accent)
	end
	local iconId = if info.weaponId and (kind == "kill")
		then Icon.weapon(tostring(info.weaponId))
		else KILL_ICONS[kind]
	if info.weaponId == nil and kind == "kill" and info.killer then
		iconId = "weapon_unknown"
	end
	local icon = Icon.new(row, iconId or "kill", 22, if kind == "ring" then T.Ring else T.TextPrimary)
	icon.LayoutOrder = 2
	if info.headshot == true and info.killer then
		-- Headshot marker: a small Danger diamond between the weapon and the victim.
		local holder = Instance.new("Frame")
		holder.Name = "Headshot"
		holder.BackgroundTransparency = 1
		holder.LayoutOrder = 3
		holder.Size = UDim2.fromOffset(14, FEED_ROW_HEIGHT)
		holder.Parent = row
		local diamond = Instance.new("Frame")
		diamond.BorderSizePixel = 0
		diamond.BackgroundColor3 = T.Danger
		diamond.AnchorPoint = Vector2.new(0.5, 0.5)
		diamond.Position = UDim2.fromScale(0.5, 0.5)
		diamond.Rotation = 45
		diamond.Size = UDim2.fromOffset(8, 8)
		diamond.Parent = holder
	end
	local victimColor = if kind == "knock" then T.TextSecondary else colorOf(info.victim, info.victimUserId)
	feedText(self, row, tostring(info.victim), victimColor, 4, victimColor == T.Accent)
	self:_trackFeed(row)
end

-- ─── Per frame ──────────────────────────────────────────────────────────────

function MatchHud:_ringText(now: number): (string, string)
	local folder = self._folder
	if folder:GetAttribute("RingActive") ~= true then
		return "", ""
	end
	local phase = folder:GetAttribute("RingPhase")
	local round = folder:GetAttribute("RingRound") or 0
	local remaining = (folder:GetAttribute("RingPhaseEnd") or now) - now
	local damage = folder:GetAttribute("RingDamage") or 0
	local damageText = string.format("Ring damage %d per tick", damage)
	if phase == "Hidden" then
		return "RING 1 REVEALED IN " .. clock(remaining), "Find gear and a position"
	elseif phase == "Preview" then
		return string.format("RING %d CLOSES IN %s", round, clock(remaining)), damageText
	elseif phase == "Closing" then
		return string.format("RING %d CLOSING  %s", round, clock(remaining)), damageText
	elseif phase == "Closed" then
		return "FINAL RING", damageText
	end
	return "", ""
end

function MatchHud:_statusText(now: number): (string, string)
	local folder = self._folder
	local state = folder:GetAttribute("State")
	local endsAt = folder:GetAttribute("StateEndsAt") or 0
	local counts = string.format(
		"%d squads  ·  %d players left",
		folder:GetAttribute("SquadsLeft") or 0,
		folder:GetAttribute("PlayersLeft") or 0
	)
	local debugTag = if folder:GetAttribute("Debug") == true then "  ·  debug: short match" else ""

	if state == States.Waiting then
		local inServer = folder:GetAttribute("PlayersInServer") or 0
		local needed = folder:GetAttribute("MinPlayers") or 1
		if endsAt > 0 then
			return "MATCH STARTS IN " .. clock(endsAt - now), "Practise in the lobby" .. debugTag
		end
		return string.format("WAITING FOR PLAYERS  %d/%d", inServer, needed),
			"Practise in the lobby" .. debugTag
	elseif state == States.LegendSelect then
		return "LEGEND SELECT", counts .. debugTag
	elseif state == States.Dropping or state == States.Playing then
		local alive = self._player:GetAttribute(PlayerAttributes.MatchAlive) == true
		local ringText, ringSub = self:_ringText(now)
		if not alive and (self._player:GetAttribute(PlayerAttributes.SquadId) or 0) == 0 then
			return "MATCH IN PROGRESS", "You'll join the next one  ·  " .. counts
		end
		if ringText ~= "" then
			return ringText, ringSub .. debugTag
		end
		return "DROPPING", counts .. debugTag
	elseif state == States.Ending then
		return "MATCH OVER", "Back to the lobby in " .. clock(endsAt - now)
	end
	return "", ""
end

-- Lobby status: label, big number, second line (spec 7.2 LobbyStatus).
function MatchHud:_lobbyText(now: number): (string, string, string)
	local folder = self._folder
	local state = folder:GetAttribute("State")
	local endsAt = folder:GetAttribute("StateEndsAt") or 0
	if state == States.Waiting and endsAt <= 0 and self._player:GetAttribute("DL_InPractice") then
		return "PROVING YARD", "04", "K   Settings     /     F   Collect"
	end
	local debugKey = if RunService:IsStudio() then "  ·  F6 debug match (Studio)" else ""
	if state == States.Waiting then
		if endsAt > 0 then
			return "MATCH STARTS IN", clock(endsAt - now), "Practise in the lobby" .. debugKey
		end
		local inServer = folder:GetAttribute("PlayersInServer") or 0
		local needed = folder:GetAttribute("MinPlayers") or 1
		return "WAITING FOR PLAYERS",
			string.format("%d/%d", inServer, needed),
			"Practise in the lobby" .. debugKey
	elseif state == States.LegendSelect then
		return "LEGEND SELECT", "", ""
	elseif state == States.Ending then
		return "MATCH OVER", clock(endsAt - now), "Back to the lobby"
	end
	local text, sub = self:_statusText(now)
	return text, "", sub
end

-- RingPanel content; returns the compass ring marker while you are outside the ring.
function MatchHud:_updateRingPanel(now: number, root: BasePart?): { heading: number, distance: number }?
	local folder = self._folder
	local panel = self._ringPanel
	panel.Visible = true
	local ringActive = folder:GetAttribute("RingActive") == true
	local phase = folder:GetAttribute("RingPhase")
	local round = folder:GetAttribute("RingRound") or 0
	local finish = folder:GetAttribute("RingPhaseEnd") or now
	local start = folder:GetAttribute("RingPhaseStart") or now
	local remaining = finish - now
	local closing = phase == "Closing"
	local label, timer, caption = "", "", ""
	if not ringActive then
		local text, sub = self:_statusText(now)
		label, caption = text, sub
	elseif phase == "Hidden" then
		label, timer, caption = "RING 1 REVEALED", clock(remaining), "FIND GEAR AND A POSITION"
	elseif phase == "Preview" then
		label, timer = string.format("RING %d", round), clock(remaining)
	elseif closing then
		label, timer = string.format("RING %d CLOSING", round), clock(remaining)
	elseif phase == "Closed" then
		label = "FINAL RING"
	end
	local damage = folder:GetAttribute("RingDamage") or 0
	if ringActive and caption == "" and damage > 0 then
		caption = string.format("%d DMG/TICK", damage)
	end
	local fraction = 0
	if ringActive and finish > start and (closing or phase == "Preview" or phase == "Hidden") then
		fraction = math.clamp((now - start) / (finish - start), 0, 1)
	end

	-- Outside the ring: edge turns Danger, text DangerText, distance to the edge.
	local outside = nil
	local circle = self._ring.current
	if ringActive and circle and root and self._ring.outside then
		local flat = RingMath.flat(root.Position)
		local toCentre = circle.center - flat
		local metres =
			math.max(math.floor((toCentre.Magnitude - circle.radius) * MatchConfig.MetersPerStud), 0)
		caption = string.format("OUTSIDE RING · %d m", metres)
		outside = { heading = Compass.headingOf(Vector3.new(toCentre.X, 0, toCentre.Y)), distance = metres }
	end
	local isOutside = outside ~= nil
	self._ringLabel.Text = label
	self._ringTimer.Text = timer
	self._ringCaption.Text = caption
	self._ringLabel.TextColor3 = if isOutside then T.DangerText else T.TextPrimary
	self._ringCaption.TextColor3 = if isOutside then T.DangerText else T.TextSecondary
	local edge = panel:FindFirstChild("Edge") :: Frame
	edge.BackgroundColor3 = if isOutside then T.Danger else T.Ring
	self._ringFill.Size = UDim2.fromScale(fraction, 1)
	self._ringFill.BackgroundColor3 = if closing then T.Ring else T.TextSecondary
	return outside
end

-- Number punch: 1.15 -> 1 in 0.12 s (none with reduced motion).
function MatchHud:_punch(number: TextLabel)
	local scale = number:FindFirstChild("Punch") :: UIScale?
	if scale and not Motion.reduced() then
		scale.Scale = 1.15
		Motion.tween(scale, UiTheme.Motion.Fast, { Scale = 1 })
	end
end

function MatchHud:_hintText(): string
	if self._drop:isAboard() then
		local now = Workspace:GetServerTimeNow()
		local doors = self._folder:GetAttribute("ShipDoorsOpenAt") or 0
		if now < doors then
			return "Doors open in " .. clock(doors - now)
		end
		if self._player:GetAttribute(PlayerAttributes.Jumpmaster) == true then
			return "[Space] Launch squad    [H] Hand off jumpmaster"
		end
		if (self._player:GetAttribute(PlayerAttributes.FollowLeader) or 0) ~= 0 then
			return "Following your jumpmaster    [Space] Launch alone    [X] Break formation"
		end
		return "[Space] Launch alone"
	end
	if self._skydive:isActive() then
		if self._skydive.followingName then
			return "Following " .. self._skydive.followingName .. "    [X] Break off"
		end
		return "Look down + [W] to dive    Look level to glide"
	end
	return ""
end

function MatchHud:_mates(): { Minimap.Mate }
	local mates = {}
	local squadId = self._player:GetAttribute(PlayerAttributes.SquadId) or 0
	if squadId == 0 then
		return mates
	end
	for _, other in Players:GetPlayers() do
		local otherCharacter = other.Character
		local otherRoot = otherCharacter and otherCharacter:FindFirstChild("HumanoidRootPart")
		local mate = other ~= self._player
			and other:GetAttribute(PlayerAttributes.SquadId) == squadId
			and other:GetAttribute(PlayerAttributes.MatchAlive) == true
		if mate and otherRoot and otherRoot:IsA("BasePart") then
			local slot = other:GetAttribute(PlayerAttributes.SquadSlot) or (#mates + 2)
			local color = COLORS.Squad[((slot - 1) % #COLORS.Squad) + 1]
			table.insert(mates, { position = otherRoot.Position, color = color })
		end
	end
	return mates
end

-- Squad pings for the minimap (ping system, docs/PING.md).
function MatchHud:_pingDots(): { Minimap.PingDot }
	local dots = {}
	for _, ping in PingClient.active() do
		table.insert(dots, { position = ping.pos, color = PingColors.forRecord(ping), icon = nil })
	end
	return dots
end

-- The arena square the match uses, if the player is inside it (with margin).
local function insideArena(position: Vector3, center: Vector3, size: number): boolean
	local half = size / 2 + 150
	return math.abs(position.X - center.X) < half and math.abs(position.Z - center.Z) < half
end

function MatchHud:_updateMap(root: BasePart?, heading: number): boolean
	local folder = self._folder
	local mapCenter = folder:GetAttribute("MapCenter")
	local mapSize = folder:GetAttribute("MapSize")
	local state = folder:GetAttribute("State")
	local inMatch = state == States.Dropping or state == States.Playing
	if not root then
		self._minimap:setVisible(false)
		self._zoneLabel = nil
		return false
	end

	-- Which map to draw: the match arena while you are in it, else a zone
	-- you stand in (an interior, the map slice), else none.
	local arena = Workspace:FindFirstChild(ARENA_NAME)
	local useArena = inMatch
		and arena ~= nil
		and typeof(mapCenter) == "Vector3"
		and type(mapSize) == "number"
		and insideArena(root.Position, mapCenter, mapSize)
	local zone = if useArena then nil else self._zones:at(root.Position)
	self._zoneLabel = if zone then zone.label else nil
	if useArena then
		self._minimap:setSource(arena, mapCenter, mapSize)
		self._locations:setSource(arena)
	elseif zone then
		self._minimap:setSource(
			zone.source,
			zone.center,
			zone.size,
			{ range = zone.range, ceiling = zone.ceiling }
		)
		self._locations:setSource(nil)
	else
		self._minimap:setVisible(false)
		return false
	end
	self._minimap:setVisible(true)

	local shipActive = useArena and folder:GetAttribute("ShipActive") == true
	local start = folder:GetAttribute("ShipStart")
	local finish = folder:GetAttribute("ShipEnd")
	local shipFrom, shipTo, ship = nil, nil, nil
	if shipActive and typeof(start) == "Vector3" and typeof(finish) == "Vector3" then
		shipFrom = Vector2.new(start.X, start.Z)
		shipTo = Vector2.new(finish.X, finish.Z)
		local shipCFrame = self._drop:shipCFrame(Workspace:GetServerTimeNow())
		if shipCFrame then
			ship = Vector2.new(shipCFrame.Position.X, shipCFrame.Position.Z)
		end
	end

	self._minimap:update({
		position = root.Position,
		heading = heading,
		ring = if useArena then self._ring.current else nil,
		nextRing = if useArena then self._ring.next else nil,
		shipFrom = shipFrom,
		shipTo = shipTo,
		ship = ship,
		mates = self:_mates(),
		pois = if useArena then self._locations:list() else {},
		pings = self:_pingDots(),
	})
	return true
end

function MatchHud:_showArea(name: string)
	self:showBanner(name, "area")
end

function MatchHud:_updateArea(root: BasePart?, inMatch: boolean)
	local character = self._player.Character
	local airborne = self._skydive:isActive()
		or self._drop:isAboard()
		or (character ~= nil and character:GetAttribute(CharacterAttributes.InShip) == true)
	local area = nil
	if root and inMatch and not airborne then
		area = self._locations:areaAt(root.Position, HudConfig.Locations.AnnounceRadius)
	end
	if area ~= self._currentArea then
		self._currentArea = area
		if area then
			self:_showArea(area)
		end
	end
	local shown = area or self._zoneLabel
	self._areaLabel.Text = if shown then "◆ " .. string.upper(shown) else ""
end

function MatchHud:_updateCompassPings(camera: Camera?)
	local marks = {}
	if camera then
		for _, ping in PingClient.active() do
			local offset = ping.pos - camera.CFrame.Position
			table.insert(marks, {
				heading = Compass.headingOf(offset),
				color = PingColors.forRecord(ping),
				distance = math.floor(offset.Magnitude * MatchConfig.MetersPerStud),
			})
		end
	end
	self._compass:setMarkers(marks)
end

function MatchHud:_step()
	local now = Workspace:GetServerTimeNow()
	local folder = self._folder
	local state = folder:GetAttribute("State")
	local inMatch = state == States.Dropping or state == States.Playing

	local character = self._player.Character
	local rootInstance = character and character:FindFirstChild("HumanoidRootPart")
	local root = if rootInstance and rootInstance:IsA("BasePart") then rootInstance else nil
	local camera = Workspace.CurrentCamera
	local heading = if camera then Compass.headingOf(camera.CFrame.LookVector) else 0

	self._compass.frame.Visible = HudConfig.Compass.Enabled
		and self._player:GetAttribute("DL_ShowCompass") ~= false
	self._compass:update(heading)
	self._oob:update(character and character:GetAttribute("DriftlineOOBUntil"), now)
	self:_updateCompassPings(camera)
	local mapShown = self:_updateMap(root, heading)
	self:_updateArea(root, inMatch)

	-- Layout state: what is on screen decides where things sit (HudRects).
	local skydiving = self._skydive:isActive()
		and not (character and character:GetAttribute(CharacterAttributes.InShip) == true)
	HudRects.setState({ inMatch = inMatch, mapShown = mapShown, skydiving = skydiving })
	self._lastMapShown = mapShown

	-- Top left column: ring panel + area line in a match or map zone, lobby status otherwise.
	local rects = HudRects.all()
	self._minimap.frame.Visible = self._minimap.frame.Visible and rects.Minimap ~= nil
	self._lobbyPanel.Visible = rects.LobbyStatus ~= nil
	self._ringPanel.Visible = false
	self._areaLabel.Visible = false
	local outsideInfo = nil
	if rects.LobbyStatus then
		local title, big, sub = self:_lobbyText(now)
		self._lobbyLabel.Text = title
		self._lobbyBig.Text = big
		self._lobbySub.Text = sub
		self._lobbyPanel.Visible = title ~= ""
	elseif rects.RingPanel then
		outsideInfo = self:_updateRingPanel(now, root)
		self._areaLabel.Visible = rects.AreaLine ~= nil and mapShown
		local shown = self._currentArea or self._zoneLabel
		self._areaLabel.Text = if shown then string.upper(shown) else ""
	end
	self._compass:setRingMarker(outsideInfo)

	-- Counters: only in a match, only once the server has published numbers.
	local squadsLeft = folder:GetAttribute("SquadsLeft")
	local playersLeft = folder:GetAttribute("PlayersLeft")
	self._counters.Visible = rects.Counters ~= nil
		and type(squadsLeft) == "number"
		and type(playersLeft) == "number"
	local squadsNow = if type(squadsLeft) == "number" then squadsLeft else 0
	local killsNow = self._player:GetAttribute("StatKills")
	killsNow = if type(killsNow) == "number" then killsNow else 0
	self._squadsNumber.Text = tostring(squadsNow)
	self._killsNumber.Text = tostring(killsNow)
	if self._lastSquads ~= nil and self._lastSquads ~= squadsNow then
		self:_punch(self._squadsNumber)
	end
	if self._lastKills ~= nil and self._lastKills ~= killsNow then
		self:_punch(self._killsNumber)
	end
	self._lastSquads, self._lastKills = squadsNow, killsNow
	self._squadsPlate.Visible = true
	self._killsPlate.Visible = true

	-- Contextual hint (ship doors, launch, dive) and the skydive readout chips.
	self._hint.Text = self:_hintText()
	self._hint.Visible = self._hint.Text ~= ""
	self._readout.Visible = skydiving and rects.SkydiveReadout ~= nil
	if skydiving then
		self._altNumber.Text = string.format("%d m", math.floor(self._skydive.altitude))
		self._speedNumber.Text = string.format("%d m/s", math.floor(self._skydive.speed))
	end

	-- Fade old feed lines.
	local clockNow = os.clock()
	for i = #self._feed, 1, -1 do
		local entry = self._feed[i]
		if clockNow > entry.expires then
			entry.frame:Destroy()
			table.remove(self._feed, i)
		end
	end

	-- End screen
	-- The frontend's own end screen takes over when it sets DL_FrontendEndScreen.
	local ending = state == States.Ending and self._player:GetAttribute("DL_FrontendEndScreen") ~= true
	self._ending.Visible = ending
	if ending then
		local placement = self._player:GetAttribute(PlayerAttributes.Placement) or 0
		local champions = folder:GetAttribute("ChampionNames") or ""
		if placement == 1 then
			self._endTitle.Text = "YOU ARE THE CHAMPIONS"
			self._endTitle.TextColor3 = Color3.fromRGB(255, 215, 90)
		elseif placement > 1 then
			local squads = folder:GetAttribute("SquadsAtStart") or 0
			self._endTitle.Text = string.format("#%d OF %d", placement, squads)
			self._endTitle.TextColor3 = COLORS.Text
		else
			self._endTitle.Text = "MATCH OVER"
			self._endTitle.TextColor3 = COLORS.Text
		end
		local subtitle = if champions ~= "" then "Champions: " .. champions else "No champions this time"
		self._endSubtitle.Text = subtitle
	end
end

return MatchHud
