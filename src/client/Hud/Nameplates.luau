--[[
	Nameplates

	A billboard over each living squadmate: a slot-colour chevron and their name,
	visible through walls (AlwaysOnTop). The name hides beyond NameHideMeters, the
	chevron stays so far mates are still findable; distance text appears beyond
	DistanceShowMeters. The plate fades near the crosshair so it never blocks aim.
	Enemies get no plate, and Roblox's own overhead names are turned off on every
	character (done here on the client so it also covers dummies and late joiners).
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local HudStyle = require(script.Parent.HudStyle)
local Icon = require(script.Parent.Parent.Ui.Icon)
local UiTheme = require(ReplicatedStorage.Shared.Ui.UiTheme)
local MatchConfig = require(ReplicatedStorage.Shared.Match.MatchConfig)
local MatchShared = require(ReplicatedStorage.Shared.Match.MatchShared)

local A = MatchShared.PlayerAttributes
local C = MatchShared.CharacterAttributes
local Colors = HudStyle.Colors -- squad slot colours
local STEP_NAME = "DriftlineNameplates"
local GUI_NAME = "DriftlineNameplate"
local CROSSHAIR_FADE_PIXELS = 60
local DOWNED_ATTRIBUTE = "DriftlineDowned"

local Nameplates = {}
Nameplates.__index = Nameplates

type Plate =
	{ gui: BillboardGui, chevron: GuiObject, name: TextLabel, distance: TextLabel, adornee: Instance }

function Nameplates.new(folder: Folder)
	local self = setmetatable({}, Nameplates)
	self._folder = folder
	self._player = Players.LocalPlayer
	self._plates = {} :: { [Player]: Plate }
	return self
end

function Nameplates:_build(mate: Player, adornee: Instance): Plate
	local config = MatchConfig.Nameplates
	local gui = Instance.new("BillboardGui")
	gui.Name = GUI_NAME
	gui.AlwaysOnTop = true
	gui.LightInfluence = 0
	gui.MaxDistance = config.MaxDistanceStuds
	gui.Size = UDim2.fromOffset(160, 58)
	gui.StudsOffsetWorldSpace = Vector3.new(0, 2.6, 0)
	gui.ResetOnSpawn = false
	gui.Adornee = adornee
	local slot = mate:GetAttribute(A.SquadSlot) or 1
	local color = Colors.Squad[((slot - 1) % #Colors.Squad) + 1]
	local chevron = Icon.new(gui, "caret_down", 16, color)
	chevron.AnchorPoint = Vector2.new(0.5, 1)
	chevron.Position = UDim2.fromScale(0.5, 1)
	local name = HudStyle.text(gui, {
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.fromScale(0.5, 0),
		Size = UDim2.new(1, 0, 0, 20),
		Text = string.upper(mate.DisplayName),
		TextColor3 = color,
	})
	UiTheme.applyType(name, "Caption")
	name.TextStrokeColor3 = UiTheme.Color.Ink
	name.TextStrokeTransparency = 0.3
	local distance = HudStyle.text(gui, {
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.new(0.5, 0, 0, 18),
		Size = UDim2.fromOffset(100, 20),
		TextColor3 = UiTheme.Color.TextPrimary,
	})
	UiTheme.applyType(distance, "NumeralS")
	distance.TextStrokeColor3 = UiTheme.Color.Ink
	distance.TextStrokeTransparency = 0.3
	gui.Parent = self._player:WaitForChild("PlayerGui")
	return { gui = gui, chevron = chevron, name = name, distance = distance, adornee = adornee }
end

function Nameplates:_remove(mate: Player)
	local plate = self._plates[mate]
	if plate then
		plate.gui:Destroy()
		self._plates[mate] = nil
	end
end

-- Roblox's default overhead names are off for everyone.
local function hideDefaultNames()
	for _, other in Players:GetPlayers() do
		local humanoid = other.Character and other.Character:FindFirstChildOfClass("Humanoid")
		if humanoid and humanoid.DisplayDistanceType ~= Enum.HumanoidDisplayDistanceType.None then
			humanoid.DisplayDistanceType = Enum.HumanoidDisplayDistanceType.None
		end
	end
end

function Nameplates:_update()
	hideDefaultNames()
	local camera = Workspace.CurrentCamera
	local squadId = self._player:GetAttribute(A.SquadId) or 0
	local state = self._folder:GetAttribute("State")
	local active = squadId ~= 0
		and (state == MatchShared.States.Dropping or state == MatchShared.States.Playing)
	local myCharacter = self._player.Character
	local myRoot = myCharacter and myCharacter:FindFirstChild("HumanoidRootPart")
	local config = MatchConfig.Nameplates
	local viewport = if camera then camera.ViewportSize else Vector2.zero

	for _, mate in Players:GetPlayers() do
		local character = mate.Character
		local head = character
			and (character:FindFirstChild("Head") or character:FindFirstChild("HumanoidRootPart"))
		local wanted = active
			and camera ~= nil
			and mate ~= self._player
			and mate:GetAttribute(A.SquadId) == squadId
			and mate:GetAttribute(A.MatchAlive) == true
			and head ~= nil
			-- Nobody sees plates for squadmates riding the ship with them.
			and not (myCharacter and myCharacter:GetAttribute(C.InShip) == true)
		if not wanted then
			self:_remove(mate)
			continue
		end
		local plate = self._plates[mate]
		if plate and plate.adornee ~= head then
			self:_remove(mate)
			plate = nil
		end
		if not plate then
			plate = self:_build(mate, head :: Instance)
			self._plates[mate] = plate
		end
		local meters = 0
		if myRoot and head and myRoot:IsA("BasePart") and head:IsA("BasePart") then
			meters = (head.Position - myRoot.Position).Magnitude * MatchConfig.MetersPerStud
		end
		plate.name.Visible = meters <= config.NameHideMeters
		plate.distance.Visible = meters > config.DistanceShowMeters
		plate.distance.Text = string.format("%d m", meters)
		local downed = character ~= nil and character:GetAttribute(DOWNED_ATTRIBUTE) == true
		Icon.setColor(plate.chevron, if downed then UiTheme.Color.Danger else plate.name.TextColor3)

		-- Fade near the crosshair.
		local transparency = 0
		if camera and head and head:IsA("BasePart") then
			local screen, onScreen = camera:WorldToViewportPoint(head.Position + Vector3.new(0, 2.6, 0))
			if
				onScreen
				and (Vector2.new(screen.X, screen.Y) - viewport / 2).Magnitude < CROSSHAIR_FADE_PIXELS
			then
				transparency = 0.6
			end
		end
		Icon.setTransparency(plate.chevron, transparency)
		plate.name.TextTransparency = transparency
		plate.distance.TextTransparency = transparency
	end
	for mate in self._plates do
		if mate.Parent ~= Players then
			self:_remove(mate)
		end
	end
end

function Nameplates:start()
	RunService:BindToRenderStep(STEP_NAME, Enum.RenderPriority.Last.Value, function()
		self:_update()
	end)
end

return Nameplates
