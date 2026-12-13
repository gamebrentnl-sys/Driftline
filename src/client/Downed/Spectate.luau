--[[
	Spectate

	While you are out of the fight but your squad is not, the camera follows a
	standing squadmate. Left/Right arrows (or the gamepad bumpers) switch between
	them. A dead player whose banner can still be used sees the banner timer.

	Starts when MatchAlive is false and a squadmate is standing during a match;
	stops when you are respawned, your squad is out or the match ends. The squads
	spec reuses this module: the server (server/Match/Spectate) owns who you watch
	(player attributes Spectating / SpectateTarget, plus ReplicationFocus so the area
	streams in). Arrows / bumpers ask the server for the next mate; holding
	Backspace / gamepad B leaves the match.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")

local DownedShared = require(ReplicatedStorage.Shared.Downed.DownedShared)
local MatchConfig = require(ReplicatedStorage.Shared.Match.MatchConfig)
local MatchShared = require(ReplicatedStorage.Shared.Match.MatchShared)
local HudStyle = require(script.Parent.Parent.Hud.HudStyle)
local UiTheme = require(game:GetService("ReplicatedStorage").Shared.Ui.UiTheme)

local PA = DownedShared.PlayerAttributes

local Spectate = {}
Spectate.__index = Spectate

function Spectate.new(player: Player, hud: any)
	local self = setmetatable({}, Spectate)
	self.player = player
	self.hud = hud
	self._index = 1
	self._active = false
	self._holdStart = nil :: number?
	self._gui = nil :: ScreenGui?
	self._title = nil :: TextLabel?
	self._ring = nil :: Frame?
	self._remote = nil :: RemoteEvent?
	return self
end

function Spectate:_request(...)
	if not self._remote then
		local folder = MatchShared.waitForFolder()
		self._remote = folder:WaitForChild(MatchShared.REMOTE_NAME) :: RemoteEvent
	end
	(self._remote :: RemoteEvent):FireServer(...)
end

function Spectate:_ensureGui()
	if self._gui then
		return
	end
	local gui = HudStyle.screenGui(self.player, "DriftlineSpectate", UiTheme.Layer.HudFront, true)
	HudStyle.hideDuringPresentation(gui)
	self._gui = gui
	self._title = HudStyle.text(gui, {
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.new(0.5, 0, 0, 48),
		Size = UDim2.fromOffset(500, 34),
		TextSize = 26,
	})
	HudStyle.text(gui, {
		AnchorPoint = Vector2.new(0.5, 1),
		Position = UDim2.new(0.5, 0, 1, -60),
		Size = UDim2.fromOffset(700, 22),
		TextSize = 16,
		TextColor3 = HudStyle.Colors.TextDim,
		Text = "[<] [>] or [LB] [RB] switch    Hold [Backspace] / [B] leave match",
	})
	local back = HudStyle.frame(gui, {
		AnchorPoint = Vector2.new(0.5, 1),
		Position = UDim2.new(0.5, 0, 1, -36),
		Size = UDim2.fromOffset(240, 6),
		BackgroundColor3 = HudStyle.Colors.Empty,
		Visible = false,
	})
	back.Name = "HoldBack"
	self._ring =
		HudStyle.frame(back, { Size = UDim2.fromScale(0, 1), BackgroundColor3 = HudStyle.Colors.Red })
end

function Spectate:_showGui(visible: boolean, target: Player?)
	if visible then
		self:_ensureGui()
	end
	if not self._gui then
		return
	end
	self._gui.Enabled = visible
	if visible and self._title then
		local slot = if target then target:GetAttribute(MatchShared.PlayerAttributes.SquadSlot) or 1 else 1
		self._title.TextColor3 = HudStyle.Colors.Squad[((slot - 1) % #HudStyle.Colors.Squad) + 1]
		self._title.Text = if target
			then "SPECTATING · " .. string.upper(target.DisplayName)
			else "WAITING FOR RESPAWN"
	end
end

local function squadOf(player: Player): number
	local id = player:GetAttribute("SquadId")
	return if type(id) == "number" then id else 0
end

-- Squadmates with a living character that is not downed.
function Spectate:_targets(): { Player }
	local list = {}
	local mySquad = squadOf(self.player)
	if mySquad == 0 then
		return list
	end
	for _, other in Players:GetPlayers() do
		local character = other.Character
		local humanoid = character and character:FindFirstChildOfClass("Humanoid")
		if
			other ~= self.player
			and squadOf(other) == mySquad
			and other:GetAttribute(MatchShared.PlayerAttributes.MatchAlive) == true
			and humanoid
			and humanoid.Health > 0
		then
			table.insert(list, other)
		end
	end
	table.sort(list, function(a, b)
		return a.UserId < b.UserId
	end)
	return list
end

function Spectate:_stop()
	if not self._active then
		return
	end
	self._active = false
	self._holdStart = nil
	self:_showGui(false, nil)
	self.hud:setDeadLine(nil)
	local camera = Workspace.CurrentCamera
	local humanoid = self.player.Character and self.player.Character:FindFirstChildOfClass("Humanoid")
	if camera and humanoid and humanoid.Health > 0 then
		camera.CameraSubject = humanoid
	end
end

function Spectate:_step()
	local folder = MatchShared.waitForFolder()
	local state = folder:GetAttribute("State")
	local inMatch = state == MatchShared.States.Dropping or state == MatchShared.States.Playing
	local alive = self.player:GetAttribute(MatchShared.PlayerAttributes.MatchAlive) == true
	local squad = squadOf(self.player)
	if
		not inMatch
		or alive
		or squad == 0
		or self.player:GetAttribute(MatchShared.PlayerAttributes.Spectating) ~= true
	then
		self:_stop()
		return
	end
	local targets = self:_targets()
	local waiting = self.player:GetAttribute(PA.AwaitingRespawn) == true
	if #targets == 0 and not waiting then
		self:_stop()
		return
	end
	self._active = true

	if waiting then
		local endsAt = self.player:GetAttribute(PA.BannerEndsAt)
		local now = Workspace:GetServerTimeNow()
		if type(endsAt) == "number" and endsAt > now and endsAt ~= math.huge then
			self.hud:setDeadLine(string.format("Banner window %d s", math.ceil(endsAt - now)))
		else
			self.hud:setDeadLine("A squadmate is bringing you back")
		end
	else
		self.hud:setDeadLine(nil)
	end

	local watched: Player? = nil
	local targetId = self.player:GetAttribute(MatchShared.PlayerAttributes.SpectateTarget)
	for _, candidate in targets do
		if candidate.UserId == targetId then
			watched = candidate
		end
	end
	if not watched and #targets > 0 then
		watched = targets[1]
	end
	self:_showGui(true, watched)
	if watched then
		local character = watched.Character
		local humanoid = character and character:FindFirstChildOfClass("Humanoid")
		local camera = Workspace.CurrentCamera
		if camera and humanoid and camera.CameraSubject ~= humanoid then
			camera.CameraSubject = humanoid
			camera.CameraType = Enum.CameraType.Custom
		end
	end
end

function Spectate:start()
	UserInputService.InputBegan:Connect(function(input, processed)
		if processed or not self._active then
			return
		end
		local key = input.KeyCode
		if key == Enum.KeyCode.Right or key == Enum.KeyCode.ButtonR1 then
			self:_request(MatchShared.Requests.SpectateNext, 1)
		elseif key == Enum.KeyCode.Left or key == Enum.KeyCode.ButtonL1 then
			self:_request(MatchShared.Requests.SpectateNext, -1)
		elseif key == Enum.KeyCode.Backspace or key == Enum.KeyCode.ButtonB then
			self._holdStart = os.clock()
		end
	end)
	UserInputService.InputEnded:Connect(function(input)
		local key = input.KeyCode
		if key == Enum.KeyCode.Backspace or key == Enum.KeyCode.ButtonB then
			self._holdStart = nil
		end
	end)
	local accumulator = 0
	RunService.Heartbeat:Connect(function(dt)
		-- Leave-match hold ring.
		local holdTime = MatchConfig.Spectate.LeaveHoldTime
		local ring = self._ring
		if ring and ring.Parent then
			local held = if self._holdStart then (os.clock() - self._holdStart) / holdTime else 0
			ring.Parent.Visible = self._active and held > 0
			ring.Size = UDim2.fromScale(math.clamp(held, 0, 1), 1)
			if self._holdStart and held >= 1 then
				self._holdStart = nil
				self:_request(MatchShared.Requests.LeaveMatch)
			end
		end
		accumulator += dt
		if accumulator >= 0.25 then
			accumulator = 0
			self:_step()
		end
	end)
end

return Spectate
