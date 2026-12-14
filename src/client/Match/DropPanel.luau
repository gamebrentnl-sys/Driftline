--[[
	DropPanel

	Bottom-centre panel while you are in the ship or skydiving: your role
	(JUMPMASTER / FOLLOWING <name> / FLYING SOLO), one row per squadmate with their
	state (in ship, linked, solo, landed, out) and the ship countdowns (doors open,
	auto-drop). Key hints stay in MatchHud's hint line.

	Its place and height come from HudLayout ("DropPanel", in the bottom-centre
	stack above the ultimate), so it never covers the ultimate or the toast.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local HudStyle = require(script.Parent.Parent.Hud.HudStyle)
local UiTheme = require(game:GetService("ReplicatedStorage").Shared.Ui.UiTheme)
local MatchConfig = require(ReplicatedStorage.Shared.Match.MatchConfig)
local MatchShared = require(ReplicatedStorage.Shared.Match.MatchShared)
local HudLayout = require(ReplicatedStorage.Shared.Ui.HudLayout)
local HudRects = require(script.Parent.Parent.Ui.HudRects)

local A = MatchShared.PlayerAttributes
local C = MatchShared.CharacterAttributes
local Colors = HudStyle.Colors

local STEP_NAME = "DriftlineDropPanel"
local ROW_HEIGHT = HudLayout.DropPanelRow
local HEADER_HEIGHT = HudLayout.DropPanelHeader
local MAX_ROWS = 2 -- squadmates; your own role is the title

local DropPanel = {}
DropPanel.__index = DropPanel

function DropPanel.new(folder: Folder)
	local self = setmetatable({}, DropPanel)
	self._folder = folder
	self._player = Players.LocalPlayer
	self._rows = {} :: { { stripe: Frame, name: TextLabel, state: TextLabel } }
	return self
end

function DropPanel:_build()
	local gui = HudStyle.screenGui(self._player, "DriftlineDropPanel", UiTheme.Layer.Hud, true)
	HudStyle.hideDuringPresentation(gui)
	self._panel = HudStyle.panel(gui, {
		ClipsDescendants = true,
		Visible = false,
	})
	self._title = HudStyle.text(self._panel, {
		Position = UDim2.fromOffset(12, 0),
		Size = UDim2.new(1, -164, 0, HEADER_HEIGHT),
		TextSize = 20,
		TextTruncate = Enum.TextTruncate.AtEnd,
		TextXAlignment = Enum.TextXAlignment.Left,
		TextColor3 = Colors.Accent,
	})
	self._countdown = HudStyle.text(self._panel, {
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.new(1, -12, 0, 0),
		Size = UDim2.fromOffset(136, HEADER_HEIGHT),
		TextSize = 15,
		TextXAlignment = Enum.TextXAlignment.Right,
		TextColor3 = Colors.Amber,
	})
	for index = 1, MAX_ROWS do
		local top = HEADER_HEIGHT + (index - 1) * ROW_HEIGHT
		local stripe = HudStyle.frame(self._panel, {
			Position = UDim2.fromOffset(12, top + 3),
			Size = UDim2.fromOffset(4, ROW_HEIGHT - 6),
			BackgroundColor3 = Colors.Squad[index],
		})
		local name = HudStyle.text(self._panel, {
			Position = UDim2.fromOffset(24, top),
			Size = UDim2.new(1, -140, 0, ROW_HEIGHT),
			TextSize = 16,
			TextXAlignment = Enum.TextXAlignment.Left,
			TextTruncate = Enum.TextTruncate.AtEnd,
		})
		local state = HudStyle.text(self._panel, {
			AnchorPoint = Vector2.new(1, 0),
			Position = UDim2.new(1, -12, 0, top),
			Size = UDim2.fromOffset(100, ROW_HEIGHT),
			TextSize = 15,
			TextXAlignment = Enum.TextXAlignment.Right,
			TextColor3 = Colors.TextDim,
		})
		self._rows[index] = { stripe = stripe, name = name, state = state }
	end
end

local function stateOf(member: Player, leaderId: number): (string, boolean)
	if member:GetAttribute(A.MatchAlive) ~= true then
		return "OUT", false
	end
	local character = member.Character
	if character and character:GetAttribute(C.InShip) == true then
		return "IN SHIP", true
	end
	if character and character:GetAttribute(C.Skydiving) == true then
		if member:GetAttribute(A.Jumpmaster) == true then
			return "LEADING", true
		end
		local follow = member:GetAttribute(A.FollowLeader) or 0
		return if follow ~= 0 and follow == leaderId then "LINKED" else "SOLO", true
	end
	return "LANDED", true
end

function DropPanel:_update()
	local player = self._player
	local character = player.Character
	local aboard = character ~= nil and character:GetAttribute(C.InShip) == true
	local diving = character ~= nil and character:GetAttribute(C.Skydiving) == true
	local panel = self._panel :: Frame
	if not (aboard or diving) then
		panel.Visible = false
		HudRects.setState({ dropRows = HudRects.Nil })
		return
	end

	local squadId = player:GetAttribute(A.SquadId) or 0
	local members = {}
	local mates = {}
	for _, other in Players:GetPlayers() do
		if squadId ~= 0 and other:GetAttribute(A.SquadId) == squadId then
			table.insert(members, other)
			if other ~= player then
				table.insert(mates, other)
			end
		end
	end
	local function bySlot(a: Player, b: Player)
		return (a:GetAttribute(A.SquadSlot) or 0) < (b:GetAttribute(A.SquadSlot) or 0)
	end
	table.sort(mates, bySlot)
	-- The layout reserves the panel's space (rows = squadmates) and says where it goes.
	HudRects.setState({ dropRows = math.min(#mates, MAX_ROWS) })
	local rect = HudRects.get("DropPanel")
	panel.Visible = rect ~= nil
	if not rect then
		return
	end
	HudRects.place(panel, rect)
	table.sort(members, function(a, b)
		return (a:GetAttribute(A.SquadSlot) or 0) < (b:GetAttribute(A.SquadSlot) or 0)
	end)
	local leaderId = 0
	for _, member in members do
		if member:GetAttribute(A.Jumpmaster) == true then
			leaderId = member.UserId
		end
	end

	local follow = player:GetAttribute(A.FollowLeader) or 0
	local leader = if follow ~= 0 then Players:GetPlayerByUserId(follow) else nil
	if player:GetAttribute(A.Jumpmaster) == true then
		self._title.Text = "JUMPMASTER"
	elseif leader then
		self._title.Text = "FOLLOWING " .. string.upper(leader.DisplayName)
	else
		self._title.Text = "FLYING SOLO"
	end

	for index, row in self._rows do
		local member = mates[index]
		row.stripe.Visible = member ~= nil
		row.stripe.BackgroundColor3 = if member
			then Colors.Squad[math.clamp(member:GetAttribute(A.SquadSlot) or index, 1, #Colors.Squad)]
			else Colors.Squad[index]
		row.name.Text = if member then member.DisplayName else ""
		row.state.Text = if member then (stateOf(member, leaderId)) else ""
	end

	-- Countdowns.
	local now = Workspace:GetServerTimeNow()
	local text = ""
	if aboard then
		local doors = self._folder:GetAttribute("ShipDoorsOpenAt") or 0
		local launch = self._folder:GetAttribute("ShipLaunchTime") or 0
		local duration = self._folder:GetAttribute("ShipDuration") or 0
		local autoDrop = self._folder:GetAttribute("ShipAutoDropAt") or (launch + duration)
		local endsIn = autoDrop - now
		if now < doors then
			text = string.format("DOORS OPEN IN %d", math.ceil(doors - now))
		elseif endsIn > 0 and endsIn <= MatchConfig.Ship.AutoDropWarning then
			text = string.format("AUTO-DROP IN %d", math.ceil(endsIn))
		end
	end
	self._countdown.Text = text
end

function DropPanel:start()
	self:_build()
	RunService:BindToRenderStep(STEP_NAME, Enum.RenderPriority.Last.Value, function()
		self:_update()
	end)
end

return DropPanel
