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
local UiTheme = require(game:GetService("ReplicatedStorage").Shared.Ui.UiTheme)
local AbilityConfig = require(ReplicatedStorage.Shared.Abilities.AbilityConfig)
local AbilityState = require(ReplicatedStorage.Shared.Abilities.AbilityState)
local GunplayConfig = require(ReplicatedStorage.Shared.Gunplay.GunplayConfig)
local Legends = require(ReplicatedStorage.Shared.Abilities.Legends)
local MatchConfig = require(ReplicatedStorage.Shared.Match.MatchConfig)
local MatchShared = require(ReplicatedStorage.Shared.Match.MatchShared)

local A = MatchShared.PlayerAttributes
local C = MatchShared.CharacterAttributes
local Colors = HudStyle.Colors
local Attr = AbilityConfig.Attr

local CARD_WIDTH, CARD_HEIGHT, GAP = 240, 44, 6
local STEP_NAME = "DriftlineSquadCards"
local DOWNED_ATTRIBUTE = "DriftlineDowned"

local SquadCards = {}
SquadCards.__index = SquadCards

type Card = {
	frame: Frame,
	stripe: Frame,
	name: TextLabel,
	legend: TextLabel,
	distance: TextLabel,
	state: TextLabel,
	healthFill: Frame,
	shieldFill: Frame,
	ult: Frame,
	lastHealth: number,
	lastShield: number,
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
	local frame = HudStyle.panel(parent, { Size = UDim2.fromOffset(CARD_WIDTH, CARD_HEIGHT) })
	local stripe = HudStyle.frame(frame, {
		Size = UDim2.new(0, 4, 1, 0),
		BackgroundColor3 = Colors.Squad[((slot - 1) % #Colors.Squad) + 1],
	})
	local name = HudStyle.text(frame, {
		Position = UDim2.fromOffset(12, 2),
		Size = UDim2.fromOffset(130, 18),
		TextSize = 14,
		TextXAlignment = Enum.TextXAlignment.Left,
		TextTruncate = Enum.TextTruncate.AtEnd,
	})
	local legend = HudStyle.text(frame, {
		Position = UDim2.fromOffset(12, 20),
		Size = UDim2.fromOffset(60, 14),
		TextSize = 11,
		TextColor3 = Colors.TextDim,
		TextXAlignment = Enum.TextXAlignment.Left,
	})
	local distance = HudStyle.text(frame, {
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.new(1, -8, 0, 2),
		Size = UDim2.fromOffset(60, 18),
		TextSize = 14,
		TextXAlignment = Enum.TextXAlignment.Right,
		TextColor3 = Colors.TextDim,
	})
	local state = HudStyle.text(frame, {
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.new(1, -8, 0, 20),
		Size = UDim2.fromOffset(100, 14),
		TextSize = 11,
		TextXAlignment = Enum.TextXAlignment.Right,
		TextColor3 = Colors.Amber,
	})
	local ult = HudStyle.frame(frame, {
		Position = UDim2.fromOffset(78, 24),
		Size = UDim2.fromOffset(6, 6),
		BackgroundColor3 = Colors.Amber,
		Visible = false,
	})
	-- Shield bar over health bar along the bottom of the card.
	local shieldBack = HudStyle.frame(frame, {
		Position = UDim2.fromOffset(92, 25),
		Size = UDim2.fromOffset(CARD_WIDTH - 184, 4),
		BackgroundColor3 = Colors.Empty,
	})
	local shieldFill = HudStyle.frame(shieldBack, { Size = UDim2.fromScale(0, 1) })
	local healthBack = HudStyle.frame(frame, {
		Position = UDim2.fromOffset(92, 31),
		Size = UDim2.fromOffset(CARD_WIDTH - 184, 6),
		BackgroundColor3 = Colors.Empty,
	})
	local healthFill =
		HudStyle.frame(healthBack, { Size = UDim2.fromScale(1, 1), BackgroundColor3 = Colors.Health })
	return {
		frame = frame,
		stripe = stripe,
		name = name,
		legend = legend,
		distance = distance,
		state = state,
		healthFill = healthFill,
		shieldFill = shieldFill,
		ult = ult,
		lastHealth = 1,
		lastShield = 0,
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
		local offset = HudStyle.Layout.VitalsBottom + 90 + (index - 1) * (CARD_HEIGHT + GAP)
		card.frame.Position = UDim2.new(0, HudStyle.Margin, 1, -offset)
		card.name.Text = entry.name

		if not mate then
			card.legend.Text = ""
			card.distance.Text = ""
			card.state.Text = "LEFT"
			card.state.TextColor3 = Colors.TextDim
			card.ult.Visible = false
			card.frame.BackgroundTransparency = 0.75
			continue
		end

		local legend = Legends.get(mate:GetAttribute(Attr.Legend))
		card.legend.Text = if legend then string.upper(legend.displayName) else ""

		local character = mate.Character
		local humanoid = character and character:FindFirstChildOfClass("Humanoid")
		local root = character and character:FindFirstChild("HumanoidRootPart")
		local alive = mate:GetAttribute(A.MatchAlive) == true
		local streamed = humanoid ~= nil and humanoid.Health > 0
		if character and humanoid and streamed then
			card.lastHealth = math.clamp(humanoid.Health / math.max(humanoid.MaxHealth, 1), 0, 1)
			local maxShield = character:GetAttribute("MaxShield") or 0
			card.lastShield = if maxShield > 0
				then math.clamp((character:GetAttribute("Shield") or 0) / maxShield, 0, 1)
				else 0
			card.lastTier = character:GetAttribute("ShieldTier") or 0
		end
		card.healthFill.Size = UDim2.fromScale(card.lastHealth, 1)
		card.shieldFill.Size = UDim2.fromScale(card.lastShield, 1)
		local tierInfo = GunplayConfig.ShieldTiers[card.lastTier]
		card.shieldFill.BackgroundColor3 = if tierInfo then tierInfo.Color else Colors.Health

		if root and root:IsA("BasePart") and myRoot and myRoot:IsA("BasePart") then
			card.distance.Text =
				string.format("%d m", (root.Position - myRoot.Position).Magnitude * metresPerStud)
		else
			card.distance.Text = ""
		end

		local stateText, stateColor = "", Colors.Amber
		if not alive then
			stateText, stateColor = "ELIMINATED", Colors.TextDim
		elseif character and character:GetAttribute(DOWNED_ATTRIBUTE) == true then
			stateText, stateColor = "DOWN", Colors.Red
		elseif character and character:GetAttribute(C.InShip) == true then
			stateText = if mate:GetAttribute(A.Jumpmaster) == true then "JUMPMASTER" else "IN SHIP"
		elseif character and character:GetAttribute(C.Skydiving) == true then
			stateText = "SKYDIVING"
		end
		card.state.Text = stateText
		card.state.TextColor3 = stateColor
		card.ult.Visible = alive and ultReady(mate, now)
		card.frame.BackgroundTransparency = if alive and streamed then HudStyle.PanelTransparency else 0.75
	end
end

function SquadCards:start()
	local gui = HudStyle.screenGui(self._player, "DriftlineSquadCards", UiTheme.Layer.Hud, true)
	HudStyle.hideDuringPresentation(gui)
	self._gui = gui
	RunService:BindToRenderStep(STEP_NAME, Enum.RenderPriority.Last.Value, function()
		self:_update()
	end)
end

return SquadCards
