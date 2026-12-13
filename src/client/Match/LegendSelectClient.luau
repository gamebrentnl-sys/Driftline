--[[
	LegendSelectClient

	The legend select overlay while the match state is LegendSelect: a top bar with
	your squad in pick order (current picker highlighted, countdown, jumpmaster mark
	on the last slot) and a bottom strip with the legends. Legends your squad has
	already taken are greyed with the taker's name. Click a legend (or press
	Enter / gamepad A on the hovered one) on your turn to lock it in; the server
	decides, this only shows and asks.

	The Stage shows the hovered legend, then the squad lineup during the reveal.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")

local HudStyle = require(script.Parent.Parent.Hud.HudStyle)
local UiTheme = require(game:GetService("ReplicatedStorage").Shared.Ui.UiTheme)
local Legends = require(ReplicatedStorage.Shared.Abilities.Legends)
local MatchShared = require(ReplicatedStorage.Shared.Match.MatchShared)
local Stage = require(script.Parent.Parent.Frontend.Stage)

local States = MatchShared.States
local A = MatchShared.PlayerAttributes
local Colors = HudStyle.Colors

local STEP_NAME = "DriftlineLegendSelect"

local LegendSelectClient = {}
LegendSelectClient.__index = LegendSelectClient

function LegendSelectClient.new(folder: Folder, remote: RemoteEvent)
	local self = setmetatable({}, LegendSelectClient)
	self._folder = folder
	self._remote = remote
	self._player = Players.LocalPlayer
	self._gui = nil :: ScreenGui?
	self._cards = {} :: { [string]: { button: TextButton, taker: TextLabel, stroke: UIStroke } }
	self._slots = {} :: { { frame: Frame, name: TextLabel, mark: TextLabel } }
	self._timer = nil :: TextLabel?
	self._hovered = nil :: string?
	self._shotKey = ""
	return self
end

-- Keeps the 3D stage in step: the hovered (or current) legend, then the squad lineup.
function LegendSelectClient:_updateStage(squad: { Player })
	if not Stage.isReady() then
		return
	end
	local key, name, args
	if self._folder:GetAttribute("LegendReveal") == true then
		key, name = "lineup", "Lineup"
		args = { players = squad, pose = "Braced" }
	else
		local legendId = self._hovered or self._player:GetAttribute("Legend")
		key, name = "legend:" .. tostring(legendId), "Legend"
		args = { legendId = legendId }
	end
	if key ~= self._shotKey then
		self._shotKey = key
		pcall(Stage.show, name, args)
	end
end

-- Squadmates (including you) in pick order.
function LegendSelectClient:_squad(): { Player }
	local squadId = self._player:GetAttribute(A.SquadId) or 0
	local list = {}
	if squadId ~= 0 then
		for _, other in Players:GetPlayers() do
			if other:GetAttribute(A.SquadId) == squadId then
				table.insert(list, other)
			end
		end
	end
	table.sort(list, function(a, b)
		return (a:GetAttribute(A.PickOrder) or 0) < (b:GetAttribute(A.PickOrder) or 0)
	end)
	return list
end

function LegendSelectClient:_build()
	local gui = HudStyle.screenGui(self._player, "DriftlineLegendSelect", UiTheme.Layer.Modal, true)
	self._gui = gui

	-- Top bar: three slots + countdown.
	local bar = HudStyle.panel(gui, {
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.new(0.5, 0, 0, 40),
		Size = UDim2.fromOffset(600, 84),
	})
	HudStyle.text(bar, {
		Position = UDim2.fromOffset(16, 6),
		Size = UDim2.fromOffset(300, 20),
		Text = "CHOOSE YOUR LEGEND",
		TextSize = 16,
		TextColor3 = Colors.TextDim,
		TextXAlignment = Enum.TextXAlignment.Left,
	})
	self._timer = HudStyle.text(bar, {
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.new(1, -16, 0, 2),
		Size = UDim2.fromOffset(120, 28),
		TextSize = 26,
		TextColor3 = Colors.Accent,
		TextXAlignment = Enum.TextXAlignment.Right,
	})
	for index = 1, 3 do
		local frame = HudStyle.frame(bar, {
			Position = UDim2.fromOffset(16 + (index - 1) * 190, 34),
			Size = UDim2.fromOffset(180, 40),
			BackgroundColor3 = Colors.Empty,
			BackgroundTransparency = 0.3,
		})
		local stripe = HudStyle.frame(frame, {
			Size = UDim2.fromOffset(5, 40),
			BackgroundColor3 = Colors.Squad[index],
		})
		stripe.Name = "Stripe"
		local name = HudStyle.text(frame, {
			Position = UDim2.fromOffset(14, 0),
			Size = UDim2.new(1, -44, 1, 0),
			TextSize = 16,
			TextXAlignment = Enum.TextXAlignment.Left,
			TextTruncate = Enum.TextTruncate.AtEnd,
		})
		local mark = HudStyle.text(frame, {
			AnchorPoint = Vector2.new(1, 0),
			Position = UDim2.new(1, -6, 0, 0),
			Size = UDim2.fromOffset(30, 40),
			TextSize = 12,
			TextColor3 = Colors.Amber,
			Text = "",
		})
		self._slots[index] = { frame = frame, name = name, mark = mark }
	end

	-- Bottom strip: one card per legend.
	local strip = HudStyle.frame(gui, {
		AnchorPoint = Vector2.new(0.5, 1),
		Position = UDim2.new(0.5, 0, 1, -60),
		Size = UDim2.fromOffset(#Legends.order * 236, 150),
		BackgroundTransparency = 1,
	})
	for index, id in Legends.order do
		local def = Legends.get(id) :: any
		local button = Instance.new("TextButton")
		button.AutoButtonColor = false
		button.Text = ""
		button.BorderSizePixel = 0
		button.BackgroundColor3 = Colors.Panel
		button.BackgroundTransparency = HudStyle.PanelTransparency
		button.Position = UDim2.fromOffset((index - 1) * 236, 0)
		button.Size = UDim2.fromOffset(224, 150)
		button.Parent = strip
		local stroke = Instance.new("UIStroke")
		stroke.Color = def.color
		stroke.Thickness = 2
		stroke.Transparency = 0.6
		stroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
		stroke.Parent = button
		HudStyle.text(button, {
			Position = UDim2.fromOffset(14, 10),
			Size = UDim2.new(1, -28, 0, 30),
			Text = string.upper(def.displayName),
			TextSize = 26,
			TextColor3 = def.color,
			TextXAlignment = Enum.TextXAlignment.Left,
		})
		HudStyle.text(button, {
			Position = UDim2.fromOffset(14, 40),
			Size = UDim2.new(1, -28, 0, 18),
			Text = string.upper(def.class),
			TextSize = 14,
			TextColor3 = Colors.TextDim,
			TextXAlignment = Enum.TextXAlignment.Left,
		})
		HudStyle.text(button, {
			Position = UDim2.fromOffset(14, 66),
			Size = UDim2.new(1, -28, 0, 60),
			Text = string.format("%s\n%s\n%s", def.passive.name, def.tactical.name, def.ultimate.name),
			TextSize = 14,
			TextColor3 = Colors.Text,
			TextXAlignment = Enum.TextXAlignment.Left,
			TextYAlignment = Enum.TextYAlignment.Top,
		})
		local taker = HudStyle.text(button, {
			AnchorPoint = Vector2.new(0, 1),
			Position = UDim2.new(0, 14, 1, -6),
			Size = UDim2.new(1, -28, 0, 18),
			TextSize = 13,
			TextColor3 = Colors.Amber,
			TextXAlignment = Enum.TextXAlignment.Left,
		})
		button.MouseEnter:Connect(function()
			self._hovered = id
		end)
		button.Activated:Connect(function()
			self:_lock(id)
		end)
		self._cards[id] = { button = button, taker = taker, stroke = stroke }
	end
end

function LegendSelectClient:_myTurn(): boolean
	return (self._player:GetAttribute(A.PickTurnEndsAt) or 0) > 0
		and self._player:GetAttribute(A.PickLocked) ~= true
end

function LegendSelectClient:_lock(id: string)
	if self:_myTurn() then
		self._remote:FireServer(MatchShared.Requests.PickLegend, id)
	end
end

function LegendSelectClient:_refresh()
	local now = Workspace:GetServerTimeNow()
	local squad = self:_squad()
	local takenBy: { [string]: Player } = {}
	local current: Player? = nil
	local earliest = math.huge
	for index, member in squad do
		local legend = member:GetAttribute("Legend")
		if member:GetAttribute(A.PickLocked) == true and type(legend) == "string" then
			takenBy[legend] = member
		end
		local endsAt = member:GetAttribute(A.PickTurnEndsAt) or 0
		if endsAt > 0 and endsAt < earliest then
			earliest = endsAt
			current = member
		end
		local slot = self._slots[index]
		if slot then
			slot.name.Text = member.DisplayName
			slot.mark.Text = ""
		end
	end
	for index = #squad + 1, 3 do
		self._slots[index].name.Text = ""
		self._slots[index].mark.Text = ""
	end
	for index = 1, 3 do
		local slot = self._slots[index]
		local member = squad[index]
		local isCurrent = member ~= nil and member == current
		slot.frame.BackgroundTransparency = if isCurrent then 0 else 0.3
		slot.frame.BackgroundColor3 = if isCurrent then Colors.PanelLight else Colors.Empty
		slot.name.TextColor3 = if member and member:GetAttribute(A.PickLocked) == true
			then Colors.Text
			elseif isCurrent then Colors.Accent
			else Colors.TextDim
	end
	-- The last slot leads the drop.
	local last = squad[#squad]
	if last and #squad > 0 then
		self._slots[#squad].mark.Text = "LEAD"
	end

	self:_updateStage(squad)
	if self._timer then
		self._timer.Text = if current then string.format("%d", math.max(0, math.ceil(earliest - now))) else ""
	end

	local myTurn = self:_myTurn()
	for id, card in self._cards do
		local taker = takenBy[id]
		card.taker.Text = if taker then taker.DisplayName else ""
		card.button.BackgroundTransparency = if taker then 0.8 else HudStyle.PanelTransparency
		card.stroke.Transparency = if taker then 0.9 elseif myTurn and self._hovered == id then 0 else 0.6
	end
end

function LegendSelectClient:_show(visible: boolean)
	if visible and not self._gui then
		self:_build()
		RunService:BindToRenderStep(STEP_NAME, Enum.RenderPriority.Last.Value, function()
			self:_refresh()
		end)
	elseif not visible and self._gui then
		RunService:UnbindFromRenderStep(STEP_NAME)
		self._shotKey = ""
		self._gui:Destroy()
		self._gui = nil
		self._cards = {}
		self._slots = {}
	end
end

function LegendSelectClient:start()
	local function update()
		local selecting = self._folder:GetAttribute("State") == States.LegendSelect
			and (self._player:GetAttribute(A.SquadId) or 0) ~= 0
		self:_show(selecting)
	end
	self._folder:GetAttributeChangedSignal("State"):Connect(update)
	self._player:GetAttributeChangedSignal(A.SquadId):Connect(update)
	update()

	-- Enter / gamepad A locks the hovered legend.
	UserInputService.InputBegan:Connect(function(input, processed)
		if processed or not self._gui or not self._hovered then
			return
		end
		if input.KeyCode == Enum.KeyCode.Return or input.KeyCode == Enum.KeyCode.ButtonA then
			self:_lock(self._hovered)
		end
	end)
end

return LegendSelectClient
