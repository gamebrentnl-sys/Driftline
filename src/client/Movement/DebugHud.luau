--[[
	DebugHud

	The developer overlay: movement state and speed (for tuning MovementConfig),
	frame rate, frame time, network ping, graphics quality and HUD scale.

	It is hidden in normal play. Press F3 (HudConfig.Debug.ToggleKey) to show or
	hide it. Allowed in Studio, for the place owner, and for players with the
	boolean attribute "DriftlineDeveloper" (or everyone with
	HudConfig.Debug.AllowEveryone). MovementConfig.ShowDebugHud = false turns
	it off completely.
]]

local Lighting = game:GetService("Lighting")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")

local HudConfig = require(ReplicatedStorage.Shared.Hud.HudConfig)

local STUDS_TO_METERS = 0.28

local DebugHud = {}
DebugHud.__index = DebugHud

local function allowed(player: Player): boolean
	if HudConfig.Debug.AllowEveryone or RunService:IsStudio() then
		return true
	end
	if player:GetAttribute("DriftlineDeveloper") == true then
		return true
	end
	return game.CreatorType == Enum.CreatorType.User and game.CreatorId == player.UserId
end

function DebugHud.new(player: Player)
	local self = setmetatable({}, DebugHud)
	self._player = player

	local gui = Instance.new("ScreenGui")
	gui.Name = "DriftlineDebugHud"
	gui.ResetOnSpawn = false
	gui.IgnoreGuiInset = false
	gui.DisplayOrder = 50
	gui.Enabled = HudConfig.Debug.StartVisible and allowed(player)

	local label = Instance.new("TextLabel")
	label.Name = "Readout"
	label.AnchorPoint = Vector2.new(1, 1)
	label.Position = UDim2.new(1, -12, 1, -160)
	label.Size = UDim2.fromOffset(300, 150)
	label.BackgroundColor3 = Color3.fromRGB(10, 13, 18)
	label.BackgroundTransparency = 0.3
	label.BorderSizePixel = 0
	label.TextColor3 = Color3.fromRGB(216, 233, 255)
	label.FontFace = Font.fromEnum(Enum.Font.RobotoMono)
	label.TextSize = 14
	label.TextXAlignment = Enum.TextXAlignment.Left
	label.TextYAlignment = Enum.TextYAlignment.Top
	label.Text = ""
	label.Parent = gui

	local padding = Instance.new("UIPadding")
	padding.PaddingLeft = UDim.new(0, 8)
	padding.PaddingTop = UDim.new(0, 6)
	padding.Parent = label

	gui.Parent = player:WaitForChild("PlayerGui")

	self._gui = gui
	self._label = label
	self._topSpeed = 0
	self._frames = 0
	self._frameTime = 0
	self._fps = 0
	self._worstFrame = 0
	self._windowStart = os.clock()
	self._connections = {
		RunService.RenderStepped:Connect(function(dt)
			self:_countFrame(dt)
		end),
		UserInputService.InputBegan:Connect(function(input, processed)
			if not processed and input.KeyCode == HudConfig.Debug.ToggleKey and allowed(player) then
				gui.Enabled = not gui.Enabled
			end
		end),
	}
	return self
end

function DebugHud:_countFrame(dt: number)
	self._frames += 1
	self._worstFrame = math.max(self._worstFrame, dt)
	local now = os.clock()
	local window = now - self._windowStart
	if window >= 0.5 then
		self._fps = self._frames / window
		self._frameTime = window / self._frames * 1000
		self._lastWorst = self._worstFrame * 1000
		self._frames = 0
		self._worstFrame = 0
		self._windowStart = now
	end
end

function DebugHud:update(stateLabel: string, horizontalSpeed: number, verticalSpeed: number)
	self._topSpeed = math.max(self._topSpeed * 0.999, horizontalSpeed)
	if not self._gui.Enabled then
		return
	end
	local player = self._player
	local ok, ping = pcall(function()
		return player:GetNetworkPing() * 1000
	end)
	local quality = player:GetAttribute("DriftlineQuality")
		or player:GetAttribute("DriftlineGraphicsTier")
		or Lighting:GetAttribute("DriftlinePreset")
		or "?"
	self._label.Text = string.format(
		"DEV OVERLAY  [%s]\n"
			.. "State: %s\nSpeed: %5.1f studs/s (%4.1f m/s)\nPeak:  %5.1f   Vertical: %5.1f\n"
			.. "FPS:   %5.1f   Frame: %4.1f ms\nWorst: %4.1f ms   Ping: %s\nQuality: %s\n"
			.. "F4 debug labels: %s",
		HudConfig.Debug.ToggleKey.Name,
		stateLabel,
		horizontalSpeed,
		horizontalSpeed * STUDS_TO_METERS,
		self._topSpeed,
		verticalSpeed,
		self._fps,
		self._frameTime,
		self._lastWorst or 0,
		if ok then string.format("%d ms", ping) else "n/a",
		tostring(quality),
		if player:GetAttribute("DL_DebugLabels") == true then "ON" else "off"
	)
end

function DebugHud:destroy()
	for _, connection in self._connections do
		connection:Disconnect()
	end
	self._gui:Destroy()
end

return DebugHud
