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

local GuiService = game:GetService("GuiService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local Workspace = game:GetService("Workspace")

local HudConfig = require(ReplicatedStorage.Shared.Hud.HudConfig)
local MatchShared = require(ReplicatedStorage.Shared.Match.MatchShared)
local HudStyle = require(script.Parent.Parent.Hud.HudStyle)
local UiTheme = require(game:GetService("ReplicatedStorage").Shared.Ui.UiTheme)
local Minimap = require(script.Parent.Parent.Hud.Minimap)
local Compass = require(script.Parent.Parent.Hud.Compass)
local OutOfBoundsWarning = require(script.Parent.Parent.Hud.OutOfBoundsWarning)
local Locations = require(script.Parent.Parent.Hud.Locations)
local MapZones = require(script.Parent.Parent.Hud.MapZones)
local PingClient = require(script.Parent.Parent.Ping.PingClient)
local PingColors = require(script.Parent.Parent.Ping.PingColors)

local States = MatchShared.States
local PlayerAttributes = MatchShared.PlayerAttributes
local CharacterAttributes = MatchShared.CharacterAttributes

local COLORS = HudStyle.Colors
local MARGIN = HudStyle.Margin
local MAP_SIZE = HudConfig.Minimap.SizePx
local RING_COLOR = Color3.fromRGB(190, 140, 255)
local FEED_LINES = 6
local FEED_LIFETIME = 8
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

function MatchHud:_topLeftY(): number
	local scale = self._uiScale
	local factor = if scale then scale.Scale else 1
	return MatchHud.columnTop(GuiService.TopbarInset.Max.Y, factor)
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

-- A small angular counter badge: big number + caption, with an accent edge.
local function badge(parent: Instance, name: string, width: number, accent: Color3)
	local panel = HudStyle.panel(parent, {
		Name = name,
		AnchorPoint = Vector2.new(1, 0),
		Size = UDim2.fromOffset(width, 34),
	})
	HudStyle.frame(panel, { Size = UDim2.new(0, 3, 1, 0), BackgroundColor3 = accent })
	local number = HudStyle.text(panel, {
		Position = UDim2.fromOffset(12, 0),
		Size = UDim2.new(0, 40, 1, 0),
		TextSize = 24,
		TextXAlignment = Enum.TextXAlignment.Left,
	})
	local caption = HudStyle.text(panel, {
		Position = UDim2.fromOffset(44, 0),
		Size = UDim2.new(1, -52, 1, 0),
		TextSize = 14,
		FontFace = HudStyle.font(Enum.FontWeight.SemiBold),
		TextColor3 = COLORS.TextDim,
		TextXAlignment = Enum.TextXAlignment.Left,
	})
	return panel, number, caption
end

function MatchHud:_build()
	local gui = HudStyle.screenGui(self._player, "DriftlineMatchHud", UiTheme.Layer.Hud, true)
	self._gui = gui
	HudStyle.hideDuringPresentation(gui)

	-- Top left: minimap and ring panel.
	self._minimap = Minimap.new(gui)
	self._uiScale = gui:FindFirstChildOfClass("UIScale")

	local status = HudStyle.panel(gui, {
		Name = "Status",
		Position = UDim2.fromOffset(MARGIN, MARGIN),
		Size = UDim2.fromOffset(MAP_SIZE, 50),
	})
	self._statusPanel = status
	self._statusAccent = HudStyle.frame(status, {
		Size = UDim2.new(0, 3, 1, 0),
		BackgroundColor3 = RING_COLOR,
	})
	self._status = HudStyle.text(status, {
		Name = "Status",
		Position = UDim2.fromOffset(12, 4),
		Size = UDim2.new(1, -18, 0, 22),
		TextSize = 17,
		TextXAlignment = Enum.TextXAlignment.Left,
		TextTruncate = Enum.TextTruncate.AtEnd,
	})
	self._substatus = HudStyle.text(status, {
		Name = "Substatus",
		Position = UDim2.fromOffset(12, 25),
		Size = UDim2.new(1, -18, 0, 18),
		TextSize = 13,
		FontFace = HudStyle.font(Enum.FontWeight.SemiBold),
		TextColor3 = COLORS.TextDim,
		TextXAlignment = Enum.TextXAlignment.Left,
		TextTruncate = Enum.TextTruncate.AtEnd,
	})
	self._areaLabel = HudStyle.text(gui, {
		Name = "Area",
		Position = UDim2.fromOffset(MARGIN, MARGIN + MAP_SIZE + 62),
		Size = UDim2.fromOffset(MAP_SIZE, 16),
		TextSize = 13,
		FontFace = HudStyle.font(Enum.FontWeight.SemiBold),
		TextColor3 = COLORS.TextDim,
		TextXAlignment = Enum.TextXAlignment.Left,
		TextStrokeTransparency = 0.6,
	})

	-- Top centre: compass and area banner.
	self._compass = Compass.new(gui)
	self._oob = OutOfBoundsWarning.new(gui)
	local area = HudStyle.frame(gui, {
		Name = "AreaBanner",
		BackgroundTransparency = 1,
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.new(0.5, 0, 0, 104),
		Size = UDim2.fromOffset(420, 56),
		Visible = false,
	})
	self._areaBanner = area
	self._areaCaption = HudStyle.text(area, {
		Size = UDim2.new(1, 0, 0, 16),
		TextSize = 13,
		Text = "ENTERING",
		FontFace = HudStyle.font(Enum.FontWeight.SemiBold),
		TextColor3 = COLORS.Accent,
	})
	self._areaName = HudStyle.text(area, {
		Position = UDim2.fromOffset(0, 16),
		Size = UDim2.new(1, 0, 0, 30),
		TextSize = 28,
		TextStrokeTransparency = 0.6,
	})
	self._areaRule = HudStyle.frame(area, {
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.new(0.5, 0, 0, 50),
		Size = UDim2.fromOffset(160, 1),
		BackgroundColor3 = COLORS.Line,
		BackgroundTransparency = 0.4,
	})

	-- Top right: squads and players left, feed.
	local counters = HudStyle.frame(gui, {
		Name = "Counters",
		BackgroundTransparency = 1,
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.new(1, -MARGIN, 0, MARGIN),
		Size = UDim2.fromOffset(330, 34),
	})
	self._counters = counters
	local squads, squadsNumber, squadsCaption = badge(counters, "Squads", 168, COLORS.Amber)
	squads.Position = UDim2.new(1, -112, 0, 0)
	squadsCaption.Text = "SQUADS LEFT"
	self._squadsNumber = squadsNumber
	local playersPanel, playersNumber, playersCaption = badge(counters, "Players", 104, COLORS.Accent)
	playersPanel.Position = UDim2.fromScale(1, 0)
	playersCaption.Text = "ALIVE"
	self._playersNumber = playersNumber

	local feed = HudStyle.frame(gui, {
		Name = "Feed",
		BackgroundTransparency = 1,
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.new(1, -MARGIN, 0, MARGIN + 46),
		Size = UDim2.fromOffset(380, FEED_LINES * 26),
	})
	local layout = Instance.new("UIListLayout")
	layout.HorizontalAlignment = Enum.HorizontalAlignment.Right
	layout.SortOrder = Enum.SortOrder.LayoutOrder
	layout.Padding = UDim.new(0, 4)
	layout.Parent = feed
	self._feedFrame = feed
	self._feedOrder = 0

	-- Centre banner.
	local banner = HudStyle.frame(gui, {
		Name = "Banner",
		BackgroundTransparency = 1,
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.3),
		Size = UDim2.fromOffset(900, 56),
	})
	self._banner = HudStyle.text(banner, {
		Size = UDim2.fromScale(1, 1),
		TextSize = 34,
		TextTransparency = 1,
		TextStrokeTransparency = 1,
	})
	self._bannerLines = {}
	for _, side in { -1, 1 } do
		local line = HudStyle.frame(banner, {
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.new(0.5, side * 0, 1, 2),
			Size = UDim2.fromOffset(0, 2),
			BackgroundColor3 = COLORS.Line,
			BackgroundTransparency = 1,
		})
		table.insert(self._bannerLines, line)
	end

	-- Bottom centre: hints and skydive readout (above the ability row).
	self._readout = HudStyle.text(gui, {
		Name = "Readout",
		AnchorPoint = Vector2.new(0.5, 1),
		Position = UDim2.new(0.5, 0, 1, -196),
		Size = UDim2.fromOffset(700, 30),
		TextSize = 24,
	})
	self._hint = HudStyle.text(gui, {
		Name = "Hint",
		AnchorPoint = Vector2.new(0.5, 1),
		Position = UDim2.new(0.5, 0, 1, -168),
		Size = UDim2.fromOffset(700, 22),
		TextSize = 16,
		FontFace = HudStyle.font(Enum.FontWeight.SemiBold),
	})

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

function MatchHud:showBanner(text: string, kind: string?)
	local banner = self._banner
	local color = if kind == "champion"
		then Color3.fromRGB(255, 215, 90)
		elseif kind == "eliminated" then Color3.fromRGB(255, 110, 100)
		elseif kind == "ring" then RING_COLOR
		else COLORS.Text
	banner.Text = string.upper(text)
	banner.TextColor3 = color
	banner.TextTransparency = 0
	banner.TextStrokeTransparency = 0.6
	local width = math.min(banner.TextBounds.X + 60, 860)
	for i, line in self._bannerLines do
		line.BackgroundColor3 = color
		line.BackgroundTransparency = 0.2
		line.Size = UDim2.fromOffset(0, 2)
		line.Position = UDim2.new(0.5, 0, 1, 2)
		local target = if i == 1 then -width / 4 else width / 4
		TweenService:Create(line, TweenInfo.new(0.35, Enum.EasingStyle.Quart), {
			Size = UDim2.fromOffset(width / 2, 2),
			Position = UDim2.new(0.5, target, 1, 2),
		}):Play()
	end
	self._bannerToken = (self._bannerToken or 0) + 1
	local token = self._bannerToken
	task.delay(3, function()
		if self._bannerToken == token then
			local info = TweenInfo.new(0.6)
			TweenService:Create(banner, info, { TextTransparency = 1, TextStrokeTransparency = 1 }):Play()
			for _, line in self._bannerLines do
				TweenService:Create(line, info, { BackgroundTransparency = 1 }):Play()
			end
		end
	end)
end

function MatchHud:addFeed(text: string)
	self._feedOrder += 1
	local row = HudStyle.panel(self._feedFrame, {
		Name = "Line",
		Size = UDim2.fromOffset(10, 22),
		AutomaticSize = Enum.AutomaticSize.X,
		LayoutOrder = self._feedOrder,
	})
	local padding = Instance.new("UIPadding")
	padding.PaddingLeft = UDim.new(0, 10)
	padding.PaddingRight = UDim.new(0, 10)
	padding.Parent = row
	HudStyle.text(row, {
		Size = UDim2.fromOffset(0, 22),
		AutomaticSize = Enum.AutomaticSize.X,
		TextSize = 14,
		FontFace = HudStyle.font(Enum.FontWeight.SemiBold),
		Text = text,
	})
	table.insert(self._feed, { frame = row, expires = os.clock() + FEED_LIFETIME })
	while #self._feed > FEED_LINES do
		table.remove(self._feed, 1).frame:Destroy()
	end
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
	self._areaToken += 1
	local token = self._areaToken
	local banner = self._areaBanner
	banner.Visible = true
	self._areaName.Text = string.upper(name)
	self._areaName.TextTransparency = 1
	self._areaCaption.TextTransparency = 1
	self._areaRule.Size = UDim2.fromOffset(0, 1)
	local info = TweenInfo.new(0.4, Enum.EasingStyle.Quart)
	TweenService:Create(self._areaName, info, { TextTransparency = 0 }):Play()
	TweenService:Create(self._areaCaption, info, { TextTransparency = 0 }):Play()
	TweenService:Create(self._areaRule, info, { Size = UDim2.fromOffset(180, 1) }):Play()
	task.delay(HudConfig.Locations.AnnounceTime, function()
		if self._areaToken ~= token then
			return
		end
		local out = TweenInfo.new(0.6)
		TweenService:Create(self._areaName, out, { TextTransparency = 1 }):Play()
		TweenService:Create(self._areaCaption, out, { TextTransparency = 1 }):Play()
		task.delay(0.6, function()
			if self._areaToken == token then
				banner.Visible = false
			end
		end)
	end)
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
			table.insert(marks, {
				heading = Compass.headingOf(ping.pos - camera.CFrame.Position),
				color = PingColors.forRecord(ping),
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

	-- Status panel sits under the minimap, or in its place in the lobby.
	local status, substatus = self:_statusText(now)
	self._status.Text = status
	self._substatus.Text = substatus
	self._statusPanel.Visible = status ~= ""
	local top = self:_topLeftY()
	self._minimap.frame.Position = UDim2.fromOffset(MARGIN, top)
	self._statusPanel.Position = UDim2.fromOffset(MARGIN, if mapShown then top + MAP_SIZE + 8 else top)
	self._areaLabel.Position = UDim2.fromOffset(MARGIN, top + MAP_SIZE + 62)
	self._statusAccent.BackgroundColor3 = if folder:GetAttribute("RingActive") == true
		then RING_COLOR
		else COLORS.Accent
	self._areaLabel.Visible = mapShown

	-- Counters only in a match and only once the server has published the numbers
	-- (empty boxes with just a caption looked broken in the lobby).
	local squadsLeft = folder:GetAttribute("SquadsLeft")
	local playersLeft = folder:GetAttribute("PlayersLeft")
	self._counters.Visible = inMatch and type(squadsLeft) == "number" and type(playersLeft) == "number"
	self._squadsNumber.Text = tostring(folder:GetAttribute("SquadsLeft") or 0)
	self._playersNumber.Text = tostring(folder:GetAttribute("PlayersLeft") or 0)

	self._hint.Text = self:_hintText()
	local skydive = self._skydive
	if skydive:isActive() then
		local pose = if skydive.landing then "  ·  LANDING" else ""
		local altitude = math.floor(skydive.altitude)
		local speed = math.floor(skydive.speed)
		self._readout.Text = string.format("ALT %d m   ·   %d m/s%s", altitude, speed, pose)
	else
		self._readout.Text = ""
	end
	if character and character:GetAttribute(CharacterAttributes.InShip) == true then
		self._readout.Text = ""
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
