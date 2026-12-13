--[[
	LobbySquadPanel

	The lobby squad panel (key J, gamepad D-pad right) while the match state is
	Waiting: your squad, kick buttons for the leader, a Leave squad button, the
	Fill toggle, and the other players with an Invite button. Incoming invites
	show as a toast with Accept / Decline for MatchConfig.Squads.InviteExpiry s.
	The server decides everything; this only sends requests.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")

local HudStyle = require(script.Parent.Parent.Hud.HudStyle)
local UiTheme = require(game:GetService("ReplicatedStorage").Shared.Ui.UiTheme)
local MatchConfig = require(ReplicatedStorage.Shared.Match.MatchConfig)
local MatchShared = require(ReplicatedStorage.Shared.Match.MatchShared)

local A = MatchShared.PlayerAttributes
local R = MatchShared.Requests
local Colors = HudStyle.Colors

local ROW = 30

local LobbySquadPanel = {}
LobbySquadPanel.__index = LobbySquadPanel

function LobbySquadPanel.new(folder: Folder, remote: RemoteEvent)
	local self = setmetatable({}, LobbySquadPanel)
	LobbySquadPanel.current = self -- the lobby's SQUAD button toggles it until LB-D replaces the panel
	self._folder = folder
	self._remote = remote
	self._player = Players.LocalPlayer
	self._open = false
	self._signature = ""
	self._invites = {} :: { { from: number, expiresAt: number } }
	return self
end

local function button(
	parent: Instance,
	text: string,
	position: UDim2,
	size: UDim2,
	color: Color3?
): TextButton
	local b = Instance.new("TextButton")
	b.AutoButtonColor = true
	b.BorderSizePixel = 0
	b.BackgroundColor3 = Colors.PanelLight
	b.FontFace = HudStyle.font()
	b.TextSize = 14
	b.TextColor3 = color or Colors.Text
	b.Text = text
	b.Position = position
	b.Size = size
	b.Parent = parent
	return b
end

function LobbySquadPanel:_build()
	local gui = HudStyle.screenGui(self._player, "DriftlineLobbySquad", UiTheme.Layer.Overlay + 10, true)
	HudStyle.hideDuringPresentation(gui)
	self._gui = gui
	self._panel = HudStyle.panel(gui, {
		AnchorPoint = Vector2.new(1, 0.5),
		Position = UDim2.new(1, -36, 0.5, 0),
		Size = UDim2.fromOffset(300, 420),
		Visible = false,
	})
	HudStyle.text(self._panel, {
		Position = UDim2.fromOffset(14, 8),
		Size = UDim2.new(1, -28, 0, 24),
		Text = "SQUAD",
		TextSize = 20,
		TextColor3 = Colors.Accent,
		TextXAlignment = Enum.TextXAlignment.Left,
	})
	self._list = HudStyle.frame(self._panel, {
		Position = UDim2.fromOffset(14, 40),
		Size = UDim2.new(1, -28, 1, -110),
		BackgroundTransparency = 1,
	})
	self._fill = button(self._panel, "", UDim2.new(0, 14, 1, -60), UDim2.fromOffset(130, 28))
	self._fill.Activated:Connect(function()
		self._remote:FireServer(R.SetFill, self._player:GetAttribute(A.FillSquad) == false)
	end)
	self._leave =
		button(self._panel, "LEAVE SQUAD", UDim2.new(1, -144, 1, -60), UDim2.fromOffset(130, 28), Colors.Red)
	self._leave.Activated:Connect(function()
		self._remote:FireServer(R.LeaveSquad)
	end)
	HudStyle.text(self._panel, {
		AnchorPoint = Vector2.new(0, 1),
		Position = UDim2.new(0, 14, 1, -8),
		Size = UDim2.new(1, -28, 0, 18),
		Text = "[J] close",
		TextSize = 13,
		TextColor3 = Colors.TextDim,
		TextXAlignment = Enum.TextXAlignment.Left,
	})

	-- Invite toast.
	self._toast = HudStyle.panel(gui, {
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.new(0.5, 0, 0, 140),
		Size = UDim2.fromOffset(420, 46),
		Visible = false,
	})
	self._toastText = HudStyle.text(self._toast, {
		Position = UDim2.fromOffset(12, 0),
		Size = UDim2.new(1, -180, 1, 0),
		TextSize = 15,
		TextXAlignment = Enum.TextXAlignment.Left,
		TextTruncate = Enum.TextTruncate.AtEnd,
	})
	self._accept =
		button(self._toast, "Accept", UDim2.new(1, -164, 0.5, -14), UDim2.fromOffset(74, 28), Colors.Accent)
	self._decline = button(self._toast, "Decline", UDim2.new(1, -82, 0.5, -14), UDim2.fromOffset(74, 28))
	self._accept.Activated:Connect(function()
		local invite = self._invites[1]
		if invite then
			self._remote:FireServer(R.AcceptInvite, invite.from)
			table.remove(self._invites, 1)
		end
	end)
	self._decline.Activated:Connect(function()
		local invite = self._invites[1]
		if invite then
			self._remote:FireServer(R.DeclineInvite, invite.from)
			table.remove(self._invites, 1)
		end
	end)
end

-- An invite arrived from the server.
function LobbySquadPanel:onInvite(fromUserId: number)
	table.insert(
		self._invites,
		{ from = fromUserId, expiresAt = Workspace:GetServerTimeNow() + MatchConfig.Squads.InviteExpiry }
	)
end

function LobbySquadPanel:_squadMembers(): { Player }
	local id = self._player:GetAttribute(A.LobbySquadId) or 0
	if id == 0 then
		return { self._player }
	end
	local list = {}
	for _, other in Players:GetPlayers() do
		if other:GetAttribute(A.LobbySquadId) == id then
			table.insert(list, other)
		end
	end
	return list
end

function LobbySquadPanel:_rebuild()
	local members = self:_squadMembers()
	local inSquad = {}
	for _, member in members do
		inSquad[member] = true
	end
	local iAmLeader = self._player:GetAttribute(A.LobbySquadLeader) == true
	local full = #members >= MatchConfig.SquadSize

	local parts = { tostring(iAmLeader), tostring(full), tostring(self._player:GetAttribute(A.FillSquad)) }
	for _, other in Players:GetPlayers() do
		table.insert(
			parts,
			other.UserId
				.. ":"
				.. tostring(inSquad[other] == true)
				.. tostring(other:GetAttribute(A.LobbySquadLeader))
		)
	end
	local signature = table.concat(parts, "|")
	if signature == self._signature then
		return
	end
	self._signature = signature

	for _, child in self._list:GetChildren() do
		child:Destroy()
	end
	local y = 0
	local function label(text: string, color: Color3?)
		HudStyle.text(self._list, {
			Position = UDim2.fromOffset(0, y),
			Size = UDim2.new(1, 0, 0, 20),
			Text = text,
			TextSize = 13,
			TextColor3 = color or Colors.TextDim,
			TextXAlignment = Enum.TextXAlignment.Left,
		})
		y += 22
	end
	label("YOUR SQUAD")
	for _, member in members do
		HudStyle.text(self._list, {
			Position = UDim2.fromOffset(6, y),
			Size = UDim2.new(1, -70, 0, ROW),
			Text = member.DisplayName
				.. (if member:GetAttribute(A.LobbySquadLeader) == true then "  ★" else ""),
			TextSize = 16,
			TextXAlignment = Enum.TextXAlignment.Left,
			TextTruncate = Enum.TextTruncate.AtEnd,
		})
		if iAmLeader and member ~= self._player then
			local kick =
				button(self._list, "Kick", UDim2.new(1, -60, 0, y + 2), UDim2.fromOffset(56, ROW - 4))
			kick.Activated:Connect(function()
				self._remote:FireServer(R.Kick, member.UserId)
			end)
		end
		y += ROW
	end
	y += 8
	label("PLAYERS IN THE LOBBY")
	for _, other in Players:GetPlayers() do
		if not inSquad[other] then
			HudStyle.text(self._list, {
				Position = UDim2.fromOffset(6, y),
				Size = UDim2.new(1, -70, 0, ROW),
				Text = other.DisplayName,
				TextSize = 16,
				TextXAlignment = Enum.TextXAlignment.Left,
				TextTruncate = Enum.TextTruncate.AtEnd,
			})
			if not full then
				local invite = button(
					self._list,
					"Invite",
					UDim2.new(1, -60, 0, y + 2),
					UDim2.fromOffset(56, ROW - 4),
					Colors.Accent
				)
				invite.Activated:Connect(function()
					self._remote:FireServer(R.Invite, other.UserId)
				end)
			end
			y += ROW
		end
	end
	self._fill.Text = if self._player:GetAttribute(A.FillSquad) == false then "FILL: OFF" else "FILL: ON"
	self._leave.Visible = #members > 1
end

function LobbySquadPanel:_update()
	local waiting = self._folder:GetAttribute("State") == MatchShared.States.Waiting
	local now = Workspace:GetServerTimeNow()
	for i = #self._invites, 1, -1 do
		if self._invites[i].expiresAt <= now then
			table.remove(self._invites, i)
		end
	end
	local panel = self._panel :: Frame
	panel.Visible = self._open and waiting
	local invite = self._invites[1]
	local toast = self._toast :: Frame
	toast.Visible = waiting and invite ~= nil
	if invite then
		local from = Players:GetPlayerByUserId(invite.from)
		self._toastText.Text = (if from then from.DisplayName else "Someone") .. " invites you to squad up"
	end
	if panel.Visible then
		self:_rebuild()
	end
end

function LobbySquadPanel:toggle()
	self._open = not self._open
	self._signature = ""
end

function LobbySquadPanel:start()
	self:_build()
	UserInputService.InputBegan:Connect(function(input, processed)
		if processed then
			return
		end
		local keys = MatchConfig.Squads
		if input.KeyCode == keys.LobbyPanelKey or input.KeyCode == keys.LobbyPanelGamepad then
			self._open = not self._open
			self._signature = ""
		end
	end)
	task.spawn(function()
		while true do
			self:_update()
			task.wait(0.25)
		end
	end)
end

return LobbySquadPanel
