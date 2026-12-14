--[[
	MenuScene

	Brings the hangar to life on this client while a presentation is on screen:
	  - moves the tagged machinery (crane, inspection arm, fans, radar) and
	    pulses the tower beacons
	  - fills the wall screens with live server information (players here,
	    match state and countdown, the legend roster) and the brand
	  - adds faint dust in the air
	  - recolours the platform ring and the presentation lights per legend

	It does nothing while the menu is closed: setActive(false) stops the
	updates, puts every moved part back and removes the dust, so the hangar
	costs nothing during a match.
]]

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Brand = require(ReplicatedStorage.Shared.Brand.Brand)
local HangarLayout = require(ReplicatedStorage.Shared.Frontend.HangarLayout)
local LegendPresentation = require(ReplicatedStorage.Shared.Frontend.LegendPresentation)
local Legends = require(ReplicatedStorage.Shared.Abilities.Legends)
local MatchShared = require(ReplicatedStorage.Shared.Match.MatchShared)
local FrontendSettings = require(script.Parent.FrontendSettings)

local C = Brand.Colors
local MenuScene = {}

type Mover = { instance: Instance, base: CFrame, phase: number }

local active = false
local movers: { Mover } = {}
local screens: { [string]: { gui: SurfaceGui, labels: { [string]: TextLabel } } } = {}
local dust: BasePart? = nil
local clock = 0
local screenTimer = 0

local function folder(): Instance?
	return Workspace:FindFirstChild(HangarLayout.FolderName)
end

local function pivotOf(instance: Instance): CFrame?
	if instance:IsA("Model") then
		return instance:GetPivot()
	elseif instance:IsA("BasePart") then
		return instance.CFrame
	end
	return nil
end

local function setPivot(instance: Instance, cf: CFrame)
	if instance:IsA("Model") then
		instance:PivotTo(cf)
	elseif instance:IsA("BasePart") then
		instance.CFrame = cf
	end
end

local function collectMovers()
	movers = {}
	for i, instance in CollectionService:GetTagged(HangarLayout.MotionTag) do
		local base = pivotOf(instance)
		if base and instance:IsDescendantOf(Workspace) then
			table.insert(movers, { instance = instance, base = base, phase = i * 1.7 })
		end
	end
end

local function restoreMovers()
	for _, mover in movers do
		if mover.instance.Parent then
			setPivot(mover.instance, mover.base)
			if mover.instance:GetAttribute("Motion") == "Pulse" and mover.instance:IsA("BasePart") then
				mover.instance.Transparency = 0
			end
		end
	end
	movers = {}
end

-- ─── Screens ────────────────────────────────────────────────────────────────

local function screenGui(part: BasePart): SurfaceGui
	local gui = Instance.new("SurfaceGui")
	gui.Name = "DriftlineScreen"
	gui.Face = Enum.NormalId.Front
	gui.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
	gui.PixelsPerStud = 40
	gui.LightInfluence = 0
	gui.Brightness = 1.6
	gui.MaxDistance = 400
	gui.Adornee = part
	gui.ResetOnSpawn = false
	gui.Parent = Players.LocalPlayer:WaitForChild("PlayerGui")
	local backing = Brand.frame(gui, "Backing", {
		Size = UDim2.fromScale(1, 1),
		BackgroundColor3 = C.Ink,
	})
	Brand.padding(backing, 36, 28)
	-- Scanline grid: faint horizontal rules.
	for i = 1, 9 do
		Brand.frame(backing, "Scan", {
			Size = UDim2.new(1, 0, 0, 1),
			Position = UDim2.fromScale(0, i / 10),
			BackgroundColor3 = C.Line,
			BackgroundTransparency = 0.6,
		})
	end
	return gui
end

local function buildStatusScreen(part: BasePart)
	local gui = screenGui(part)
	local backing = gui:FindFirstChild("Backing") :: Frame
	local labels = {}
	Brand.text(backing, "Header", "OPERATIONS  ·  STORM COAST RELAY", Brand.Fonts.Heading, 34, C.Cyan, {
		Size = UDim2.new(1, 0, 0, 44),
	})
	labels.State = Brand.text(backing, "State", "", Brand.Fonts.Title, 92, C.White, {
		Size = UDim2.new(1, 0, 0, 110),
		Position = UDim2.fromOffset(0, 70),
	})
	labels.Detail = Brand.text(backing, "Detail", "", Brand.Fonts.Body, 40, C.Muted, {
		Size = UDim2.new(1, 0, 0, 50),
		Position = UDim2.fromOffset(0, 190),
	})
	labels.Players = Brand.text(backing, "Players", "", Brand.Fonts.Heading, 44, C.Text, {
		Size = UDim2.new(1, 0, 0, 56),
		Position = UDim2.new(0, 0, 1, -70),
	})
	Brand.mark(backing, 90).Position = UDim2.new(1, -100, 1, -100)
	screens.Status = { gui = gui, labels = labels }
end

local function buildRosterScreen(part: BasePart)
	local gui = screenGui(part)
	local backing = gui:FindFirstChild("Backing") :: Frame
	Brand.text(backing, "Header", "ACTIVE ROSTER", Brand.Fonts.Heading, 34, C.Amber, {
		Size = UDim2.new(1, 0, 0, 44),
	})
	local row = Brand.frame(backing, "Row", {
		BackgroundTransparency = 1,
		Size = UDim2.new(1, 0, 1, -70),
		Position = UDim2.fromOffset(0, 70),
	})
	Brand.list(row, 30, true)
	for index, id in Legends.order do
		local legend = Legends.get(id)
		if legend then
			local card = Brand.frame(row, id, {
				Size = UDim2.new(1 / #Legends.order, -20, 1, 0),
				BackgroundColor3 = C.Panel,
				LayoutOrder = index,
			})
			Brand.frame(card, "Accent", { Size = UDim2.new(1, 0, 0, 8), BackgroundColor3 = legend.color })
			Brand.roleMark(card, legend.class, 90, legend.color).Position = UDim2.fromOffset(24, 36)
			Brand.text(card, "Name", string.upper(legend.displayName), Brand.Fonts.Title, 54, C.White, {
				Position = UDim2.fromOffset(24, 140),
				Size = UDim2.new(1, -48, 0, 60),
			})
			Brand.text(card, "Class", string.upper(legend.class), Brand.Fonts.Heading, 30, legend.color, {
				Position = UDim2.fromOffset(24, 200),
				Size = UDim2.new(1, -48, 0, 40),
			})
		end
	end
	screens.Roster = { gui = gui, labels = {} }
end

local function buildBrandScreen(part: BasePart)
	local gui = screenGui(part)
	local backing = gui:FindFirstChild("Backing") :: Frame
	for _, child in backing:GetChildren() do
		if child.Name == "Scan" then
			child:Destroy()
		end
	end
	local logo = Brand.logo(backing, 120, true)
	logo.AnchorPoint = Vector2.new(0.5, 0.5)
	logo.Position = UDim2.fromScale(0.5, 0.42)
	screens.Brand = { gui = gui, labels = {} }
end

local function buildScreens()
	for _, part in CollectionService:GetTagged(HangarLayout.ScreenTag) do
		if part:IsA("BasePart") and part:IsDescendantOf(Workspace) then
			local kind = part:GetAttribute("Screen")
			if kind == "Status" then
				buildStatusScreen(part)
			elseif kind == "Roster" then
				buildRosterScreen(part)
			elseif kind == "Brand" then
				buildBrandScreen(part)
			end
		end
	end
end

local function clearScreens()
	for _, screen in screens do
		screen.gui:Destroy()
	end
	screens = {}
end

local function clockText(seconds: number): string
	seconds = math.max(math.ceil(seconds), 0)
	return string.format("%d:%02d", seconds // 60, seconds % 60)
end

-- Live, real values only: what the match folder says right now.
local function updateStatusScreen()
	local screen = screens.Status
	if not screen then
		return
	end
	local labels = screen.labels
	local match = ReplicatedStorage:FindFirstChild(MatchShared.FOLDER_NAME)
	local state = match and match:GetAttribute("State")
	local now = Workspace:GetServerTimeNow()
	if state == MatchShared.States.Waiting then
		local endsAt = match:GetAttribute("StateEndsAt") or 0
		if endsAt > 0 then
			labels.State.Text = "DROP IN " .. clockText(endsAt - now)
			labels.State.TextColor3 = C.Amber
			labels.Detail.Text = "Squads are being formed"
		else
			labels.State.Text = "STANDING BY"
			labels.State.TextColor3 = C.White
			labels.Detail.Text = string.format(
				"Waiting for players  ·  %d of %d needed",
				match:GetAttribute("PlayersInServer") or 0,
				match:GetAttribute("MinPlayers") or 1
			)
		end
	elseif state == MatchShared.States.Dropping or state == MatchShared.States.Playing then
		labels.State.Text = "MATCH LIVE"
		labels.State.TextColor3 = C.Red
		labels.Detail.Text = string.format(
			"%d squads  ·  %d players left",
			match:GetAttribute("SquadsLeft") or 0,
			match:GetAttribute("PlayersLeft") or 0
		)
	elseif state == MatchShared.States.Ending then
		labels.State.Text = "MATCH COMPLETE"
		labels.State.TextColor3 = C.Cyan
		local names = match:GetAttribute("ChampionNames") or ""
		labels.Detail.Text = if names ~= "" then "Champions: " .. names else "No champions this round"
	else
		labels.State.Text = "CONNECTING"
		labels.State.TextColor3 = C.Muted
		labels.Detail.Text = ""
	end
	local count = #Players:GetPlayers()
	labels.Players.Text =
		string.format("%d %s ON THIS SERVER", count, if count == 1 then "PLAYER" else "PLAYERS")
end

-- ─── Dust ───────────────────────────────────────────────────────────────────

local function makeDust()
	if dust or FrontendSettings.reducedCinematics() then
		return
	end
	local p = Instance.new("Part")
	p.Name = "DriftlineMenuDust"
	p.Anchored = true
	p.CanCollide = false
	p.CanQuery = false
	p.CanTouch = false
	p.Transparency = 1
	p.Size = Vector3.new(40, 16, 30)
	p.CFrame = HangarLayout.worldCFrame(CFrame.new(0, 8, 2))
	local emitter = Instance.new("ParticleEmitter")
	emitter.Color = ColorSequence.new(Color3.fromRGB(220, 230, 240))
	emitter.LightEmission = 0.2
	emitter.LightInfluence = 1
	emitter.Size = NumberSequence.new(0.06)
	emitter.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 1),
		NumberSequenceKeypoint.new(0.3, 0.55),
		NumberSequenceKeypoint.new(0.7, 0.55),
		NumberSequenceKeypoint.new(1, 1),
	})
	emitter.Lifetime = NumberRange.new(8, 12)
	emitter.Rate = 14
	emitter.Speed = NumberRange.new(0.1, 0.4)
	emitter.SpreadAngle = Vector2.new(180, 180)
	emitter.Acceleration = Vector3.new(0.05, 0.02, 0)
	emitter.Shape = Enum.ParticleEmitterShape.Box
	emitter.ShapeStyle = Enum.ParticleEmitterShapeStyle.Volume
	emitter.Parent = p
	p.Parent = Workspace.CurrentCamera
	dust = p
end

local function removeDust()
	if dust then
		dust:Destroy()
		dust = nil
	end
end

-- ─── Public ─────────────────────────────────────────────────────────────────

function MenuScene.isReady(): boolean
	return folder() ~= nil
end

function MenuScene.setActive(on: boolean)
	if on == active then
		return
	end
	active = on
	if on then
		collectMovers()
		buildScreens()
		makeDust()
		updateStatusScreen()
		MenuScene.setLobbyLook(false)
	else
		restoreMovers()
		clearScreens()
		removeDust()
		MenuScene.setLobbyLook(false)
	end
end

-- Recolours the platform ring and the presentation lights for a legend.
function MenuScene.setLegendLook(legendId: string?)
	local hangar = folder()
	if not hangar then
		return
	end
	local look = LegendPresentation.get(legendId)
	local stage = hangar:FindFirstChild("HeroStage")
	if not stage then
		return
	end
	local ring = stage:FindFirstChild("PlatformRing")
	if ring and ring:IsA("BasePart") then
		ring.Color = look.accent
	end
	local function setLight(name: string, color: Color3)
		local holder = stage:FindFirstChild(name)
		local light = holder and holder:FindFirstChildWhichIsA("Light")
		if light then
			(light :: any).Color = color
		end
	end
	setLight("KeyLight", look.key)
	setLight("RimLight", look.rim)
	setLight("RimLight2", look.rim:Lerp(C.Cyan, 0.5))
end

-- The lobby shot: its lights on, the single-hero presentation lights off, and the lobby
-- pedestals visible (they are hidden locally in every other shot).
function MenuScene.setLobbyLook(on: boolean)
	local hangar = folder()
	if not hangar then
		return
	end
	local rig = hangar:FindFirstChild(HangarLayout.LobbyRigName)
	if rig then
		for _, descendant in rig:GetDescendants() do
			if descendant:IsA("Light") then
				descendant.Enabled = on
				if
					on
					and ReplicatedStorage:GetAttribute("KestrelArtReview") == true
					and game:GetService("RunService"):IsStudio()
				then
					local key = descendant.Parent.Name == "LobbyKey"
					descendant.Color = if key
						then Color3.fromRGB(255, 243, 229)
						else Color3.fromRGB(218, 228, 240)
					descendant.Brightness = if key then 3.2 else 1.24
				end
			elseif descendant:IsA("BasePart") and descendant:GetAttribute("LobbyOnly") == true then
				descendant.LocalTransparencyModifier = if on then 0 else 1
			end
		end
	end
	local stage = hangar:FindFirstChild("HeroStage")
	if stage then
		for _, name in { "KeyLight", "FillLight", "RimLight", "RimLight2" } do
			local holder = stage:FindFirstChild(name)
			local light = holder and holder:FindFirstChildWhichIsA("Light")
			if light then
				light.Enabled = not on
			end
		end
	end
end

function MenuScene.step(dt: number)
	if not active then
		return
	end
	clock += dt
	local still = FrontendSettings.reducedMotion()
	for _, mover in movers do
		local instance = mover.instance
		if not instance.Parent then
			continue
		end
		local kind = instance:GetAttribute("Motion")
		local axis = instance:GetAttribute("Axis")
		axis = if typeof(axis) == "Vector3" then axis else Vector3.yAxis
		local t = clock + mover.phase
		if kind == "Pulse" and instance:IsA("BasePart") then
			-- Warning beacons blink even with reduced motion, but softly with reduced flashes.
			local period = instance:GetAttribute("Period") or 1.6
			local on = (t % period) < period * 0.35
			local off = if FrontendSettings.reducedFlashes() then 0.4 else 0.9
			instance.Transparency = if on then 0 else off
		elseif not still then
			if kind == "Spin" then
				local speed = math.rad(instance:GetAttribute("Speed") or 20)
				setPivot(instance, mover.base * CFrame.fromAxisAngle(axis, t * speed))
			elseif kind == "Swing" then
				local range = math.rad(instance:GetAttribute("Range") or 20)
				local period = instance:GetAttribute("Period") or 10
				setPivot(
					instance,
					mover.base * CFrame.fromAxisAngle(axis, math.sin(t * 2 * math.pi / period) * range)
				)
			elseif kind == "Slide" then
				local range = instance:GetAttribute("Range") or 5
				local period = instance:GetAttribute("Period") or 30
				setPivot(
					instance,
					mover.base
						+ mover.base:VectorToWorldSpace(axis) * math.sin(t * 2 * math.pi / period) * range
				)
			end
		end
	end
	screenTimer -= dt
	if screenTimer <= 0 then
		screenTimer = 0.5
		updateStatusScreen()
	end
end

return MenuScene
