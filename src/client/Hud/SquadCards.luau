--[[
	SquadCards

	One card per squadmate (not you), bottom-left above your vitals: slot colour
	stripe, name, shield cells and health from the replicated character data,
	distance in metres, an ultimate-ready pip and the state (in ship, skydiving,
	jumpmaster, downed, eliminated, left). Shown only in a match with a squad.
	When a character is not streamed in, the last known values show dimmed.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local HudStyle = require(script.Parent.HudStyle)
local HudRects = require(script.Parent.Parent.Ui.HudRects)
local Icon = require(script.Parent.Parent.Ui.Icon)
local Plate = require(script.Parent.Parent.Ui.Plate)
local UiScale = require(script.Parent.Parent.Ui.UiScale)
local UiTheme = require(game:GetService("ReplicatedStorage").Shared.Ui.UiTheme)
local AbilityConfig = require(ReplicatedStorage.Shared.Abilities.AbilityConfig)
local AbilityState = require(ReplicatedStorage.Shared.Abilities.AbilityState)
local Legends = require(ReplicatedStorage.Shared.Abilities.Legends)
local MatchConfig = require(ReplicatedStorage.Shared.Match.MatchConfig)
local MatchShared = require(ReplicatedStorage.Shared.Match.MatchShared)

local A = MatchShared.PlayerAttributes
local C = MatchShared.CharacterAttributes
local Colors = HudStyle.Colors
local Attr = AbilityConfig.Attr

local CARD_WIDTH, CARD_HEIGHT, GAP = 280, 46, 8
local STEP_NAME = "DriftlineSquadCards"
local DOWNED_ATTRIBUTE = "DriftlineDowned"

local SquadCards = {}
SquadCards.__index = SquadCards

type Card = {
	frame: Frame,
	name: TextLabel,
	distance: TextLabel,
	stateIcon: GuiObject?,
	stateIconId: string?,
	stateText: TextLabel,
	shieldRow: Frame,
	shieldCells: { Frame },
	healthFill: Frame,
	ult: GuiObject,
	lastHealth: number,
	lastShield: number,
	lastMaxShield: number,
	lastTier: number,
}

function SquadCards.new(folder: Folder)
	local self = setmetatable({}, SquadCards)
	self._folder = folder
	self._player = Players.LocalPlayer
	self._cards = {} :: { [number]: Card } -- by userId
	self._known = {} :: { [number]: any } -- every squadmate seen this match, by userId
	self._gui = nil :: ScreenGui?
	return self
end

function SquadCards:_newCard(parent: Instance, slot: number): Card
	local frame = Plate.new(parent, {
		style = "Hud",
		name = "Card",
		size = UDim2.fromOffset(CARD_WIDTH, CARD_HEIGHT),
		edge = Colors.Squad[((slot - 1) % #Colors.Squad) + 1],
	})
	local name = HudStyle.text(frame, {
		Position = UDim2.fromOffset(12, 2),
		Size = UDim2.fromOffset(150, 22),
		TextXAlignment = Enum.TextXAlignment.Left,
		TextTruncate = Enum.TextTruncate.AtEnd,
	})
	UiTheme.applyType(name, "Body")
	name.TextStrokeTransparency = 0.6
	local distance = HudStyle.text(frame, {
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.new(1, -30, 0, 3),
		Size = UDim2.fromOffset(56, 20),
		TextXAlignment = Enum.TextXAlignment.Right,
		TextColor3 = Colors.TextDim,
	})
	UiTheme.applyType(distance, "Caption")
	local stateText = HudStyle.text(frame, {
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.new(1, -8, 0, 24),
		Size = UDim2.fromOffset(76, 18),
		TextXAlignment = Enum.TextXAlignment.Right,
		TextColor3 = Colors.Amber,
	})
	UiTheme.applyType(stateText, "Caption")
	local ult = Icon.new(frame, "ult_ready", 10, UiTheme.Color.Accent)
	ult.Position = UDim2.new(1, -92, 0, 29)
	ult.Visible = false
	ult.ZIndex = 3
	-- Mini shield cells (6 px tall) over a 4 px health bar, 200 wide.
	local shieldRow = HudStyle.frame(frame, {
		Name = "ShieldRow",
		BackgroundTransparency = 1,
		Position = UDim2.fromOffset(12, 27),
		Size = UDim2.fromOffset(200, 6),
	})
	local healthBack = HudStyle.frame(frame, {
		Position = UDim2.fromOffset(12, 36),
		Size = UDim2.fromOffset(200, 4),
		BackgroundColor3 = UiTheme.Color.Track,
		BackgroundTransparency = 0.35,
	})
	local healthFill =
		HudStyle.frame(healthBack, { Size = UDim2.fromScale(1, 1), BackgroundColor3 = Colors.Health })
	return {
		frame = frame,
		name = name,
		distance = distance,
		stateIcon = nil,
		stateIconId = nil,
		stateText = stateText,
		shieldRow = shieldRow,
		shieldCells = {},
		healthFill = healthFill,
		ult = ult,
		lastHealth = 1,
		lastShield = 0,
		lastMaxShield = 0,
		lastTier = 0,
	}
end

type Mate = { userId: number, name: string, slot: number, player: Player? }

-- Current squadmates, plus mates who left the server (their card stays, greyed, "LEFT").
function SquadCards:_mates(): { Mate }
	local squadId = self._player:GetAttribute(A.SquadId) or 0
	if squadId == 0 then
		self._known = {}
		return {}
	end
	local seen = {}
	for _, other in Players:GetPlayers() do
		if other ~= self._player and other:GetAttribute(A.SquadId) == squadId then
			seen[other.UserId] = true
			self._known[other.UserId] = {
				userId = other.UserId,
				name = other.DisplayName,
				slot = other:GetAttribute(A.SquadSlot) or 0,
				player = other,
			}
		end
	end
	local list = {}
	for userId, mate in self._known do
		if not seen[userId] then
			mate.player = nil
		end
		table.insert(list, mate)
	end
	table.sort(list, function(a, b)
		if a.slot ~= b.slot then
			return a.slot < b.slot
		end
		return a.userId < b.userId
	end)
	return list
end

local function ultReady(mate: Player, now: number): boolean
	local legend = Legends.get(mate:GetAttribute(Attr.Legend))
	if not legend then
		return false
	end
	local base = mate:GetAttribute(Attr.UltBase) or 0
	local stamp = mate:GetAttribute(Attr.UltStamp) or now
	return AbilityState.ultAt(base, stamp, legend.ultimate.chargeTime or 1, now) >= 1
end

function SquadCards:_update()
	local gui = self._gui :: ScreenGui
	local inMatch = (self._player:GetAttribute(A.SquadId) or 0) ~= 0
		and self._folder:GetAttribute("State") ~= MatchShared.States.Waiting
		and self._folder:GetAttribute("State") ~= MatchShared.States.Ending
	if not inMatch then
		self._known = {}
	end
	local mates = if inMatch then self:_mates() else {}

	-- Drop cards of players who are no longer squadmates.
	local present = {}
	for _, mate in mates do
		present[mate.userId] = true
	end
	for userId, card in self._cards do
		if not present[userId] then
			card.frame:Destroy()
			self._cards[userId] = nil
		end
	end

	local myCharacter = self._player.Character
	local myRoot = myCharacter and myCharacter:FindFirstChild("HumanoidRootPart")
	local now = Workspace:GetServerTimeNow()
	local metresPerStud = MatchConfig.MetersPerStud
	for index, entry in mates do
		local mate = entry.player
		local card = self._cards[entry.userId]
		if not card then
			card = self:_newCard(gui, entry.slot ~= 0 and entry.slot or index)
			self._cards[entry.userId] = card
		end
		-- Stacked upwards from the portrait: mate 1 sits closest to your own block.
		local block = HudRects.get("SquadCards")
		if block then
			local y = block.y + block.h - index * CARD_HEIGHT - (index - 1) * GAP
			card.frame.Position = UDim2.fromOffset(block.x, y)
		end
		card.name.Text = entry.name
		card.distance.Visible = UiScale.preset() ~= "Compact"

		if not mate then
			card.distance.Text = ""
			self:_setState(card, "disconnected", "LEFT", Colors.TextDim)
			card.ult.Visible = false
			card.frame.BackgroundTransparency = 0.6
			continue
		end

		local character = mate.Character
		local humanoid = character and character:FindFirstChildOfClass("Humanoid")
		local root = character and character:FindFirstChild("HumanoidRootPart")
		local alive = mate:GetAttribute(A.MatchAlive) == true
		local streamed = humanoid ~= nil and humanoid.Health > 0
		if character and humanoid and streamed then
			card.lastHealth = math.clamp(humanoid.Health / math.max(humanoid.MaxHealth, 1), 0, 1)
			card.lastMaxShield = character:GetAttribute("MaxShield") or 0
			card.lastShield = character:GetAttribute("Shield") or 0
			card.lastTier = character:GetAttribute("ShieldTier") or 0
		end
		card.healthFill.Size = UDim2.fromScale(card.lastHealth, 1)
		card.healthFill.BackgroundColor3 = if card.lastHealth <= 0.3
			then UiTheme.Color.Danger
			else Colors.Health
		self:_setShield(card, card.lastShield, card.lastMaxShield, card.lastTier)

		if root and root:IsA("BasePart") and myRoot and myRoot:IsA("BasePart") then
			card.distance.Text =
				string.format("%d m", (root.Position - myRoot.Position).Magnitude * metresPerStud)
		else
			card.distance.Text = ""
		end

		local stateText, stateColor, stateIcon = "", Colors.Amber, nil
		local downed = false
		if not alive then
			stateText, stateColor, stateIcon = "ELIMINATED", Colors.TextDim, "skull_squad"
		elseif character and character:GetAttribute(DOWNED_ATTRIBUTE) == true then
			stateText, stateColor, stateIcon = "DOWN", UiTheme.Color.DangerText, "downed"
			downed = true
		elseif character and character:GetAttribute(C.InShip) == true then
			if mate:GetAttribute(A.Jumpmaster) == true then
				stateText, stateIcon = "JUMPMASTER", "jumpmaster"
			else
				stateText, stateIcon = "IN SHIP", "dropship"
			end
		elseif character and character:GetAttribute(C.Skydiving) == true then
			stateText, stateIcon = "SKYDIVING", nil
		end
		self:_setState(card, stateIcon, stateText, stateColor)
		-- Downed: the card tints Danger; eliminated: half opacity.
		card.frame.BackgroundColor3 = if downed
			then UiTheme.Color.Danger:Lerp(UiTheme.Color.Plate, 0.7)
			else UiTheme.Color.Plate
		card.ult.Visible = alive and ultReady(mate, now)
		card.frame.BackgroundTransparency = if not alive
			then 0.6
			elseif streamed then HudStyle.PanelTransparency
			else 0.5
	end
	HudRects.setState({ squadCount = #mates })
end

-- State text plus a small 16 px state icon (hidden when the state has none).
function SquadCards:_setState(card: Card, iconId: string?, text: string, color: Color3)
	card.stateText.Text = text
	card.stateText.TextColor3 = color
	if card.stateIconId ~= iconId then
		if card.stateIcon then
			card.stateIcon:Destroy()
			card.stateIcon = nil
		end
		card.stateIconId = iconId
		if iconId then
			local icon = Icon.new(card.frame, iconId, 16, color)
			icon.AnchorPoint = Vector2.new(1, 0)
			icon.Position = UDim2.new(1, -8, 0, 5)
			icon.ZIndex = 3
			card.stateIcon = icon
		end
	end
	if card.stateIcon then
		Icon.setColor(card.stateIcon, color)
	end
end

-- Mini shield cells: one per 25 points of capacity, filled in tier colour.
function SquadCards:_setShield(card: Card, shield: number, maxShield: number, tier: number)
	local cells = math.ceil(maxShield / 25)
	if #card.shieldCells ~= cells then
		for _, cell in card.shieldCells do
			cell:Destroy()
		end
		card.shieldCells = {}
		local gap = 2
		local width = if cells > 0 then (200 - gap * (cells - 1)) / cells else 0
		for i = 1, cells do
			local cell = HudStyle.frame(card.shieldRow, {
				Name = "Cell" .. i,
				Position = UDim2.fromOffset((i - 1) * (width + gap), 0),
				Size = UDim2.fromOffset(width, 6),
				BackgroundColor3 = UiTheme.Color.Track,
				BackgroundTransparency = 0.35,
			})
			local fill = HudStyle.frame(cell, { Name = "Fill", Size = UDim2.fromScale(0, 1) })
			local outline = Instance.new("UIStroke")
			outline.Thickness = 1
			outline.Transparency = 0.6
			outline.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
			outline.Parent = cell
			card.shieldCells[i] = cell
		end
	end
	local color = UiTheme.Color.ShieldTier[tier] or Colors.Health
	for i, cell in card.shieldCells do
		local amount = math.clamp(shield - (i - 1) * 25, 0, 25) / 25
		local fill = cell:FindFirstChild("Fill") :: Frame
		fill.Size = UDim2.fromScale(amount, 1)
		fill.BackgroundColor3 = color
		local outline = cell:FindFirstChildOfClass("UIStroke") :: UIStroke
		outline.Color = color
	end
end

function SquadCards:start()
	local gui = HudStyle.screenGui(self._player, "DriftlineSquadCards", UiTheme.Layer.Hud, true)
	self._gui = gui
	RunService:BindToRenderStep(STEP_NAME, Enum.RenderPriority.Last.Value, function()
		self:_update()
	end)
end

return SquadCards
