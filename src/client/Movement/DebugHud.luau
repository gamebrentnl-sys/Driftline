--[[
	DebugHud

	A small readout in the top-left corner showing movement state and speed,
	so you can compare numbers while tuning MovementConfig.
	Turn it off with MovementConfig.ShowDebugHud = false.
]]

local STUDS_TO_METERS = 0.28

local DebugHud = {}
DebugHud.__index = DebugHud

function DebugHud.new(player: Player)
	local self = setmetatable({}, DebugHud)

	local gui = Instance.new("ScreenGui")
	gui.Name = "DriftlineDebugHud"
	gui.ResetOnSpawn = false
	gui.IgnoreGuiInset = false

	local label = Instance.new("TextLabel")
	label.Name = "Readout"
	label.AnchorPoint = Vector2.new(0, 0)
	label.Position = UDim2.fromOffset(12, 12)
	label.Size = UDim2.fromOffset(260, 74)
	label.BackgroundColor3 = Color3.new(0, 0, 0)
	label.BackgroundTransparency = 0.45
	label.BorderSizePixel = 0
	label.TextColor3 = Color3.new(1, 1, 1)
	label.Font = Enum.Font.RobotoMono
	label.TextSize = 16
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
	return self
end

function DebugHud:update(stateLabel: string, horizontalSpeed: number, verticalSpeed: number)
	self._topSpeed = math.max(self._topSpeed * 0.999, horizontalSpeed)
	self._label.Text = string.format(
		"State: %s\nSpeed: %5.1f studs/s (%4.1f m/s)\nPeak:  %5.1f   Vertical: %5.1f",
		stateLabel,
		horizontalSpeed,
		horizontalSpeed * STUDS_TO_METERS,
		self._topSpeed,
		verticalSpeed
	)
end

function DebugHud:destroy()
	self._gui:Destroy()
end

return DebugHud
