--[[
	DownedClient

	Client side of knockdowns: reads the attributes DownedService writes and
	turns them into movement rules, camera feel and audio events. The HUD itself
	is DownedHud; the dead player's camera is Spectate.

	  - Downed: crawl (MovementModifiers.lock), no jump/slide/crouch/sprint, lower camera
	    and tighter field of view. Gunplay holsters itself on DriftlineDowned.
	  - Reviving (or holding a banner/beacon prompt): rooted in place (speed 0).
	  - Emits audio events (Downed, BleedHeartbeat, ReviveStart/Loop/Complete, PodFall/PodLand).
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local AudioEvents = require(ReplicatedStorage.Shared.Audio.AudioEvents)
local DownedConfig = require(ReplicatedStorage.Shared.Downed.DownedConfig)
local DownedShared = require(ReplicatedStorage.Shared.Downed.DownedShared)
local MovementModifiers = require(ReplicatedStorage.Shared.MovementModifiers)

local A = DownedShared.CharacterAttributes
local EVENTS = DownedShared.AudioEvents

local DownedClient = {}
DownedClient.__index = DownedClient

function DownedClient.new(player: Player)
	local self = setmetatable({}, DownedClient)
	self.player = player
	self._wasDowned = false
	self._wasReviving = false
	self._wasInPod = false
	self._fov = nil :: number?
	self._heartbeatAt = 0
	return self
end

local function lockFor(character: Model?): MovementModifiers.Lock?
	if not character then
		return nil
	end
	local config = DownedConfig.Crawl
	if character:GetAttribute(A.Downed) == true then
		return {
			speedMultiplier = config.SpeedMultiplier,
			jumpBlocked = true,
			slideBlocked = true,
			crouchBlocked = true,
			sprintBlocked = true,
		}
	end
	if character:GetAttribute(A.Reviving) == true or character:GetAttribute(A.InPod) == true then
		return {
			speedMultiplier = 0,
			jumpBlocked = true,
			slideBlocked = true,
			crouchBlocked = true,
			sprintBlocked = true,
		}
	end
	return nil
end

function DownedClient:_step(dt: number)
	local character = self.player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	MovementModifiers.lock = lockFor(character)

	local downed = character ~= nil and character:GetAttribute(A.Downed) == true
	local reviving = character ~= nil and character:GetAttribute(A.Reviving) == true
	local inPod = character ~= nil and character:GetAttribute(A.InPod) == true

	if downed ~= self._wasDowned then
		self._wasDowned = downed
		if downed then
			AudioEvents.emit(EVENTS.Downed, {})
		end
	end
	if reviving ~= self._wasReviving then
		self._wasReviving = reviving
		AudioEvents.emit(if reviving then EVENTS.ReviveStart else EVENTS.ReviveComplete, {})
	end
	if inPod ~= self._wasInPod then
		self._wasInPod = inPod
		AudioEvents.emit(if inPod then EVENTS.PodFall else EVENTS.PodLand, {})
	end
	if downed then
		local now = os.clock()
		local endsAt = character and character:GetAttribute(A.DownEndsAt)
		local left = if type(endsAt) == "number" then endsAt - Workspace:GetServerTimeNow() else 99
		-- The heartbeat speeds up as the bleedout runs low.
		local gap = math.clamp(left / 30, 0.45, 1.2)
		if now - self._heartbeatAt >= gap then
			self._heartbeatAt = now
			AudioEvents.emit(EVENTS.BleedHeartbeat, { secondsLeft = left })
		end
	end

	-- Camera: a bit lower and tighter while crawling.
	local camera = Workspace.CurrentCamera
	if camera then
		if downed and humanoid then
			if not self._fov then
				self._fov = camera.FieldOfView
			end
			local target = (self._fov :: number) - DownedConfig.Crawl.FovTightenDegrees
			camera.FieldOfView += (target - camera.FieldOfView) * math.clamp(dt * 6, 0, 1)
			humanoid.CameraOffset = Vector3.new(0, DownedConfig.Crawl.CameraHeightOffset, 0)
		elseif self._fov then
			camera.FieldOfView = self._fov
			self._fov = nil
			if humanoid then
				humanoid.CameraOffset = Vector3.zero
			end
		end
	end
end

function DownedClient:start()
	RunService:BindToRenderStep("DriftlineDownedClient", Enum.RenderPriority.Camera.Value + 5, function(dt)
		self:_step(dt)
	end)
end

return DownedClient
