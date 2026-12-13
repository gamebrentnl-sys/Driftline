--[[
	Spectate

	While you are out of the fight but your squad is not, the camera follows a
	standing squadmate. Left/Right arrows (or the gamepad bumpers) switch between
	them. A dead player whose banner can still be used sees the banner timer.

	Starts when MatchAlive is false and a squadmate is standing during a match;
	stops when you are respawned, your squad is out or the match ends. The squads
	spec reuses this module.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")

local DownedShared = require(ReplicatedStorage.Shared.Downed.DownedShared)
local MatchShared = require(ReplicatedStorage.Shared.Match.MatchShared)

local PA = DownedShared.PlayerAttributes

local Spectate = {}
Spectate.__index = Spectate

function Spectate.new(player: Player, hud: any)
	local self = setmetatable({}, Spectate)
	self.player = player
	self.hud = hud
	self._index = 1
	self._active = false
	return self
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
	if not inMatch or alive or squad == 0 then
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

	if #targets > 0 then
		self._index = math.clamp(self._index, 1, #targets)
		local character = targets[self._index].Character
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
			self._index += 1
			if self._index > #self:_targets() then
				self._index = 1
			end
		elseif key == Enum.KeyCode.Left or key == Enum.KeyCode.ButtonL1 then
			self._index -= 1
			if self._index < 1 then
				self._index = math.max(#self:_targets(), 1)
			end
		end
	end)
	local accumulator = 0
	RunService.Heartbeat:Connect(function(dt)
		accumulator += dt
		if accumulator >= 0.25 then
			accumulator = 0
			self:_step()
		end
	end)
end

return Spectate
