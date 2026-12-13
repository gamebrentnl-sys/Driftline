--[[
	MatchHud

	The match interface, laid out like the genre does it (our own look):
	  - top centre: match status and ring timer, squads and players left
	  - top right: minimap with the ring, the next ring, the ship path, you and
	    your squad, and the feed under it
	  - centre: short banners (jumpmaster, ring closing, squad eliminated)
	  - bottom centre: controls and the skydive readout (altitude, speed)
	  - full screen at the end: champions or your placement
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local Workspace = game:GetService("Workspace")

local MatchShared = require(ReplicatedStorage.Shared.Match.MatchShared)

local States = MatchShared.States
local PlayerAttributes = MatchShared.PlayerAttributes
local CharacterAttributes = MatchShared.CharacterAttributes

local FONT = Enum.Font.GothamBold
local FONT_LIGHT = Enum.Font.GothamMedium
local ACCENT = Color3.fromRGB(150, 70, 255)
local MAP_PIXELS = 210
local FEED_LINES = 6
local FEED_LIFETIME = 8

local MatchHud = {}
MatchHud.__index = MatchHud

local function label(parent: Instance, name: string, size: UDim2, position: UDim2, textSize: number)
	local text = Instance.new("TextLabel")
	text.Name = name
	text.Size = size
	text.Position = position
	text.BackgroundTransparency = 1
	text.Font = FONT
	text.TextSize = textSize
	text.TextColor3 = Color3.new(1, 1, 1)
	text.TextStrokeTransparency = 0.5
	text.Text = ""
	text.Parent = parent
	return text
end

local function circleFrame(parent: Instance, color: Color3, thickness: number): Frame
	local frame = Instance.new("Frame")
	frame.AnchorPoint = Vector2.new(0.5, 0.5)
	frame.BackgroundTransparency = 1
	frame.Parent = parent
	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0.5, 0)
	corner.Parent = frame
	local stroke = Instance.new("UIStroke")
	stroke.Color = color
	stroke.Thickness = thickness
	stroke.Parent = frame
	return frame
end

local function dot(parent: Instance, color: Color3, size: number): Frame
	local frame = Instance.new("Frame")
	frame.AnchorPoint = Vector2.new(0.5, 0.5)
	frame.Size = UDim2.fromOffset(size, size)
	frame.BackgroundColor3 = color
	frame.BorderSizePixel = 0
	frame.ZIndex = 3
	frame.Parent = parent
	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0.5, 0)
	corner.Parent = frame
	return frame
end

local function clock(seconds: number): string
	seconds = math.max(math.ceil(seconds), 0)
	return string.format("%d:%02d", seconds // 60, seconds % 60)
end

function MatchHud.new(folder: Folder, ring: any, drop: any, skydive: any)
	local self = setmetatable({}, MatchHud)
	self._folder = folder
	self._ring = ring
	self._drop = drop
	self._skydive = skydive
	self._player = Players.LocalPlayer
	self._feed = {} :: { { text: TextLabel, expires: number } }
	self:_build()
	return self
end

function MatchHud:_build()
	local gui = Instance.new("ScreenGui")
	gui.Name = "DriftlineMatchHud"
	gui.ResetOnSpawn = false
	gui.IgnoreGuiInset = false
	gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
	self._gui = gui

	-- Top centre
	self._status = label(gui, "Status", UDim2.fromOffset(600, 30), UDim2.new(0.5, -300, 0, 8), 22)
	self._substatus = label(gui, "Substatus", UDim2.fromOffset(600, 22), UDim2.new(0.5, -300, 0, 38), 16)
	self._substatus.Font = FONT_LIGHT

	-- Centre banner
	self._banner = label(gui, "Banner", UDim2.fromOffset(800, 50), UDim2.new(0.5, -400, 0.28, 0), 34)
	self._banner.TextTransparency = 1
	self._banner.TextStrokeTransparency = 1

	-- Bottom centre
	self._hint = label(gui, "Hint", UDim2.fromOffset(700, 24), UDim2.new(0.5, -350, 1, -90), 17)
	self._readout = label(gui, "Readout", UDim2.fromOffset(700, 30), UDim2.new(0.5, -350, 1, -125), 24)

	-- Minimap
	local map = Instance.new("Frame")
	map.Name = "Minimap"
	map.Size = UDim2.fromOffset(MAP_PIXELS, MAP_PIXELS)
	map.Position = UDim2.new(1, -MAP_PIXELS - 16, 0, 16)
	map.BackgroundColor3 = Color3.fromRGB(20, 24, 30)
	map.BackgroundTransparency = 0.25
	map.BorderSizePixel = 0
	map.ClipsDescendants = true
	map.Parent = gui
	local mapStroke = Instance.new("UIStroke")
	mapStroke.Color = Color3.fromRGB(255, 255, 255)
	mapStroke.Transparency = 0.6
	mapStroke.Parent = map
	self._map = map
	self._mapRing = circleFrame(map, ACCENT, 2)
	self._mapNext = circleFrame(map, Color3.new(1, 1, 1), 1)
	local path = Instance.new("Frame")
	path.AnchorPoint = Vector2.new(0.5, 0.5)
	path.BackgroundColor3 = Color3.fromRGB(255, 140, 60)
	path.BackgroundTransparency = 0.3
	path.BorderSizePixel = 0
	path.Parent = map
	self._mapPath = path
	self._mapShip = dot(map, Color3.fromRGB(255, 140, 60), 8)
	self._mapMe = dot(map, Color3.fromRGB(255, 230, 80), 9)
	self._mapMe.ZIndex = 5
	local facing = Instance.new("Frame")
	facing.AnchorPoint = Vector2.new(0.5, 1)
	facing.Size = UDim2.fromOffset(2, 9)
	facing.Position = UDim2.fromScale(0.5, 0.5)
	facing.BackgroundColor3 = Color3.fromRGB(255, 230, 80)
	facing.BorderSizePixel = 0
	facing.ZIndex = 5
	facing.Parent = self._mapMe
	self._mapMates = {} :: { Frame }

	-- Feed (under the minimap)
	local feed = Instance.new("Frame")
	feed.Name = "Feed"
	feed.Size = UDim2.fromOffset(320, FEED_LINES * 20)
	feed.Position = UDim2.new(1, -336, 0, MAP_PIXELS + 26)
	feed.BackgroundTransparency = 1
	feed.Parent = gui
	local layout = Instance.new("UIListLayout")
	layout.HorizontalAlignment = Enum.HorizontalAlignment.Right
	layout.SortOrder = Enum.SortOrder.LayoutOrder
	layout.Parent = feed
	self._feedFrame = feed
	self._feedOrder = 0

	-- End screen
	local ending = Instance.new("Frame")
	ending.Name = "EndScreen"
	ending.Size = UDim2.fromScale(1, 1)
	ending.BackgroundColor3 = Color3.new(0, 0, 0)
	ending.BackgroundTransparency = 0.45
	ending.Visible = false
	ending.ZIndex = 10
	ending.Parent = gui
	self._endTitle = label(ending, "Title", UDim2.new(1, 0, 0, 90), UDim2.fromScale(0, 0.32), 72)
	self._endTitle.ZIndex = 11
	self._endSubtitle = label(ending, "Subtitle", UDim2.new(1, 0, 0, 34), UDim2.new(0, 0, 0.32, 96), 26)
	self._endSubtitle.ZIndex = 11
	self._endSubtitle.Font = FONT_LIGHT
	self._ending = ending

	gui.Parent = self._player:WaitForChild("PlayerGui")
end

function MatchHud:start()
	RunService.RenderStepped:Connect(function()
		self:_step()
	end)
end

function MatchHud:showBanner(text: string, kind: string?)
	local banner = self._banner
	banner.Text = string.upper(text)
	banner.TextColor3 = if kind == "champion"
		then Color3.fromRGB(255, 215, 90)
		elseif kind == "eliminated" then Color3.fromRGB(255, 110, 100)
		elseif kind == "ring" then Color3.fromRGB(205, 170, 255)
		else Color3.new(1, 1, 1)
	banner.TextTransparency = 0
	banner.TextStrokeTransparency = 0.5
	self._bannerToken = (self._bannerToken or 0) + 1
	local token = self._bannerToken
	task.delay(3, function()
		if self._bannerToken == token then
			local info = TweenInfo.new(0.6)
			TweenService:Create(banner, info, { TextTransparency = 1, TextStrokeTransparency = 1 }):Play()
		end
	end)
end

function MatchHud:addFeed(text: string)
	self._feedOrder += 1
	local line = label(self._feedFrame, "Line", UDim2.fromOffset(320, 20), UDim2.new(), 15)
	line.Font = FONT_LIGHT
	line.TextXAlignment = Enum.TextXAlignment.Right
	line.LayoutOrder = self._feedOrder
	line.Text = text
	table.insert(self._feed, { text = line, expires = os.clock() + FEED_LIFETIME })
	while #self._feed > FEED_LINES do
		table.remove(self._feed, 1).text:Destroy()
	end
end

-- ─── Per frame ──────────────────────────────────────────────────────────────

function MatchHud:_ringText(now: number): string
	local folder = self._folder
	if folder:GetAttribute("RingActive") ~= true then
		return ""
	end
	local phase = folder:GetAttribute("RingPhase")
	local round = folder:GetAttribute("RingRound") or 0
	local remaining = (folder:GetAttribute("RingPhaseEnd") or now) - now
	local damage = folder:GetAttribute("RingDamage") or 0
	if phase == "Hidden" then
		return "Ring 1 revealed in " .. clock(remaining)
	elseif phase == "Preview" then
		return string.format("Ring %d closes in %s  ·  %d dmg", round, clock(remaining), damage)
	elseif phase == "Closing" then
		return string.format("Ring %d closing  ·  %s  ·  %d dmg", round, clock(remaining), damage)
	elseif phase == "Closed" then
		return string.format("Final ring  ·  %d dmg", damage)
	end
	return ""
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
	local debugTag = if folder:GetAttribute("Debug") == true then "  [debug: short match]" else ""

	if state == States.Waiting then
		local inServer = folder:GetAttribute("PlayersInServer") or 0
		local needed = folder:GetAttribute("MinPlayers") or 1
		if endsAt > 0 then
			return "Match starts in " .. clock(endsAt - now), "Practise in the lobby" .. debugTag
		end
		local waiting = string.format("Waiting for players (%d/%d)", inServer, needed)
		return waiting, "Practise in the lobby" .. debugTag
	elseif state == States.Dropping or state == States.Playing then
		local alive = self._player:GetAttribute(PlayerAttributes.MatchAlive) == true
		local ringText = self:_ringText(now)
		if not alive and (self._player:GetAttribute(PlayerAttributes.SquadId) or 0) == 0 then
			return "Match in progress", "You'll join the next one  ·  " .. counts
		end
		return if ringText ~= "" then ringText else "Dropping", counts .. debugTag
	elseif state == States.Ending then
		return "Match over", "Back to the lobby in " .. clock(endsAt - now)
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
		return "Following your jumpmaster    [Space] Launch alone"
	end
	if self._skydive:isActive() then
		if self._skydive.followingName then
			return "Following " .. self._skydive.followingName .. "    [X] Break off"
		end
		return "Look down + [W] to dive    Look level to glide"
	end
	return ""
end

function MatchHud:_updateMap()
	local folder = self._folder
	local mapCenter = folder:GetAttribute("MapCenter")
	local mapSize = folder:GetAttribute("MapSize")
	local state = folder:GetAttribute("State")
	local inMatch = state == States.Dropping or state == States.Playing
	self._map.Visible = inMatch and typeof(mapCenter) == "Vector3" and type(mapSize) == "number"
	if not self._map.Visible then
		return
	end
	local center = Vector2.new(mapCenter.X, mapCenter.Z)
	local scale = MAP_PIXELS / mapSize
	local function toMap(world: Vector2): UDim2
		local offset = (world - center) * scale
		return UDim2.fromOffset(MAP_PIXELS / 2 + offset.X, MAP_PIXELS / 2 + offset.Y)
	end
	local function placeCircle(frame: Frame, circle: any)
		frame.Visible = circle ~= nil
		if circle then
			frame.Position = toMap(circle.center)
			frame.Size = UDim2.fromOffset(circle.radius * 2 * scale, circle.radius * 2 * scale)
		end
	end
	placeCircle(self._mapRing, self._ring.current)
	placeCircle(self._mapNext, self._ring.next)

	-- Ship path and ship
	local shipActive = folder:GetAttribute("ShipActive") == true
	local start = folder:GetAttribute("ShipStart")
	local finish = folder:GetAttribute("ShipEnd")
	self._mapPath.Visible = shipActive and typeof(start) == "Vector3" and typeof(finish) == "Vector3"
	self._mapShip.Visible = self._mapPath.Visible
	if self._mapPath.Visible then
		local a = Vector2.new(start.X, start.Z)
		local b = Vector2.new(finish.X, finish.Z)
		local length = (b - a).Magnitude * scale
		self._mapPath.Position = toMap((a + b) / 2)
		self._mapPath.Size = UDim2.fromOffset(length, 2)
		self._mapPath.Rotation = math.deg(math.atan2(b.Y - a.Y, b.X - a.X))
		local shipCFrame = self._drop:shipCFrame(Workspace:GetServerTimeNow())
		if shipCFrame then
			self._mapShip.Position = toMap(Vector2.new(shipCFrame.Position.X, shipCFrame.Position.Z))
		end
	end

	-- Me
	local character = self._player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	self._mapMe.Visible = root ~= nil
	if root and root:IsA("BasePart") then
		self._mapMe.Position = toMap(Vector2.new(root.Position.X, root.Position.Z))
		local look = Workspace.CurrentCamera.CFrame.LookVector
		self._mapMe.Rotation = math.deg(math.atan2(look.X, -look.Z))
	end

	-- Squadmates
	local squadId = self._player:GetAttribute(PlayerAttributes.SquadId) or 0
	local index = 0
	for _, other in Players:GetPlayers() do
		local otherCharacter = other.Character
		local otherRoot = otherCharacter and otherCharacter:FindFirstChild("HumanoidRootPart")
		local mate = other ~= self._player
			and squadId ~= 0
			and other:GetAttribute(PlayerAttributes.SquadId) == squadId
			and other:GetAttribute(PlayerAttributes.MatchAlive) == true
		if mate and otherRoot and otherRoot:IsA("BasePart") then
			index += 1
			local marker = self._mapMates[index]
			if not marker then
				marker = dot(self._map, Color3.fromRGB(90, 200, 255), 8)
				self._mapMates[index] = marker
			end
			marker.Visible = true
			marker.Position = toMap(Vector2.new(otherRoot.Position.X, otherRoot.Position.Z))
		end
	end
	for i = index + 1, #self._mapMates do
		self._mapMates[i].Visible = false
	end
end

function MatchHud:_step()
	local now = Workspace:GetServerTimeNow()
	local status, substatus = self:_statusText(now)
	self._status.Text = status
	self._substatus.Text = substatus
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

	local character = self._player.Character
	if character and character:GetAttribute(CharacterAttributes.InShip) == true then
		self._readout.Text = ""
	end

	self:_updateMap()

	-- Fade old feed lines.
	local clockNow = os.clock()
	for i = #self._feed, 1, -1 do
		local entry = self._feed[i]
		if clockNow > entry.expires then
			entry.text:Destroy()
			table.remove(self._feed, i)
		end
	end

	-- End screen
	local folder = self._folder
	local ending = folder:GetAttribute("State") == States.Ending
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
			self._endTitle.TextColor3 = Color3.new(1, 1, 1)
		else
			self._endTitle.Text = "MATCH OVER"
			self._endTitle.TextColor3 = Color3.new(1, 1, 1)
		end
		local subtitle = if champions ~= "" then "Champions: " .. champions else "No champions this time"
		self._endSubtitle.Text = subtitle
	end
end

return MatchHud
