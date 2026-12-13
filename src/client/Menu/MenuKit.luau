--[[
	MenuKit

	Menu widgets in the Driftline style (built on Hud/HudStyle): angular buttons,
	tabs, toggles, sliders and option pickers. Every widget is a real
	GuiButton, so mouse, touch and gamepad selection (Roblox's built-in UI
	navigation) all work. Hover and click sounds come from the audio thread's
	Shared.Audio.UiSounds when it exists; without it the menus are silent.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")

local HudStyle = require(script.Parent.Parent.Hud.HudStyle)

local COLORS = HudStyle.Colors

local MenuKit = {}

-- Optional UI sounds (another system; may not exist yet).
local uiSounds = nil
do
	local shared = ReplicatedStorage:FindFirstChild("Shared")
	local audio = shared and shared:FindFirstChild("Audio")
	local module = audio and audio:FindFirstChild("UiSounds")
	if module and module:IsA("ModuleScript") then
		local ok, result = pcall(require, module)
		if ok and type(result) == "table" and type(result.play) == "function" then
			uiSounds = result
		end
	end
end

function MenuKit.sound(name: string)
	if uiSounds then
		pcall(uiSounds.play, name)
	end
end

local FAST = TweenInfo.new(0.12, Enum.EasingStyle.Quad)

-- An angular button: dark body, thin border, accent bar on the left that
-- grows on hover / selection.
function MenuKit.button(parent: Instance, label: string, props: { [string]: any }?): TextButton
	local button = Instance.new("TextButton")
	button.AutoButtonColor = false
	button.BorderSizePixel = 0
	button.BackgroundColor3 = COLORS.PanelLight
	button.BackgroundTransparency = 0.25
	button.Size = UDim2.fromOffset(200, 38)
	button.Text = ""
	button.Selectable = true
	local stroke = Instance.new("UIStroke")
	stroke.Color = COLORS.Line
	stroke.Transparency = 0.8
	stroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	stroke.Parent = button
	local bar = HudStyle.frame(button, {
		Name = "Bar",
		Size = UDim2.new(0, 3, 1, 0),
		BackgroundColor3 = COLORS.Accent,
	})
	HudStyle.text(button, {
		Name = "Label",
		Position = UDim2.fromOffset(16, 0),
		Size = UDim2.new(1, -24, 1, 0),
		TextSize = 16,
		Text = string.upper(label),
		TextXAlignment = Enum.TextXAlignment.Left,
	})
	if props then
		for key, value in props do
			(button :: any)[key] = value
		end
	end
	local function setHot(hot: boolean)
		TweenService:Create(button, FAST, { BackgroundTransparency = if hot then 0.05 else 0.25 }):Play()
		TweenService:Create(bar, FAST, { Size = UDim2.new(0, if hot then 6 else 3, 1, 0) }):Play()
		stroke.Transparency = if hot then 0.45 else 0.8
	end
	button.MouseEnter:Connect(function()
		setHot(true)
		MenuKit.sound("Hover")
	end)
	button.MouseLeave:Connect(function()
		setHot(false)
	end)
	button.SelectionGained:Connect(function()
		setHot(true)
		MenuKit.sound("Hover")
	end)
	button.SelectionLost:Connect(function()
		setHot(false)
	end)
	button.Activated:Connect(function()
		MenuKit.sound("Select")
	end)
	button.Parent = parent
	return button
end

function MenuKit.setButtonLabel(button: TextButton, label: string)
	local text = button:FindFirstChild("Label")
	if text and text:IsA("TextLabel") then
		text.Text = string.upper(label)
	end
end

function MenuKit.setButtonAccent(button: TextButton, color: Color3)
	local bar = button:FindFirstChild("Bar")
	if bar and bar:IsA("Frame") then
		bar.BackgroundColor3 = color
	end
end

-- A vertical list layout with padding.
function MenuKit.list(parent: Instance, padding: number, horizontal: boolean?): UIListLayout
	local layout = Instance.new("UIListLayout")
	layout.Padding = UDim.new(0, padding)
	layout.SortOrder = Enum.SortOrder.LayoutOrder
	if horizontal then
		layout.FillDirection = Enum.FillDirection.Horizontal
	end
	layout.Parent = parent
	return layout
end

function MenuKit.padding(parent: Instance, x: number, y: number?)
	local p = Instance.new("UIPadding")
	p.PaddingLeft = UDim.new(0, x)
	p.PaddingRight = UDim.new(0, x)
	p.PaddingTop = UDim.new(0, y or x)
	p.PaddingBottom = UDim.new(0, y or x)
	p.Parent = parent
	return p
end

-- A section heading with a thin rule.
function MenuKit.heading(parent: Instance, label: string, order: number): Frame
	local row = HudStyle.frame(parent, {
		Name = "Heading",
		BackgroundTransparency = 1,
		Size = UDim2.new(1, 0, 0, 30),
		LayoutOrder = order,
	})
	HudStyle.text(row, {
		Size = UDim2.new(1, 0, 0, 22),
		Position = UDim2.fromOffset(0, 4),
		TextSize = 14,
		Text = string.upper(label),
		TextColor3 = COLORS.Accent,
		TextXAlignment = Enum.TextXAlignment.Left,
	})
	HudStyle.frame(row, {
		AnchorPoint = Vector2.new(0, 1),
		Position = UDim2.fromScale(0, 1),
		Size = UDim2.new(1, 0, 0, 1),
		BackgroundColor3 = COLORS.Line,
		BackgroundTransparency = 0.8,
	})
	return row
end

-- A setting row: label on the left, control area on the right.
local function row(parent: Instance, label: string, description: string?, order: number): (Frame, Frame)
	local frame = HudStyle.frame(parent, {
		Name = label,
		BackgroundColor3 = COLORS.Panel,
		BackgroundTransparency = 0.5,
		Size = UDim2.new(1, 0, 0, if description then 52 else 40),
		LayoutOrder = order,
	})
	HudStyle.text(frame, {
		Position = UDim2.fromOffset(14, if description then 6 else 0),
		Size = UDim2.new(0.55, -14, 0, if description then 22 else 40),
		TextSize = 16,
		FontFace = HudStyle.font(Enum.FontWeight.SemiBold),
		Text = label,
		TextXAlignment = Enum.TextXAlignment.Left,
	})
	if description then
		HudStyle.text(frame, {
			Position = UDim2.fromOffset(14, 27),
			Size = UDim2.new(0.55, -14, 0, 18),
			TextSize = 12,
			FontFace = HudStyle.font(Enum.FontWeight.Regular),
			Text = description,
			TextColor3 = COLORS.TextDim,
			TextXAlignment = Enum.TextXAlignment.Left,
			TextTruncate = Enum.TextTruncate.AtEnd,
		})
	end
	local control = HudStyle.frame(frame, {
		Name = "Control",
		BackgroundTransparency = 1,
		AnchorPoint = Vector2.new(1, 0.5),
		Position = UDim2.new(1, -12, 0.5, 0),
		Size = UDim2.new(0.42, 0, 0, 28),
	})
	return frame, control
end

--[[
	Option picker: "<  value  >". options are display strings; onChange gets
	the new index. Returns a setter for the shown index.
]]
function MenuKit.picker(
	parent: Instance,
	label: string,
	description: string?,
	order: number,
	options: { string },
	index: number,
	onChange: (number) -> ()
): (number) -> ()
	local _, control = row(parent, label, description, order)
	local current = index
	local value = HudStyle.text(control, {
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.fromScale(0.5, 0),
		Size = UDim2.new(1, -72, 1, 0),
		TextSize = 15,
	})
	local function show()
		value.Text = string.upper(options[current] or "")
	end
	local function step(delta: number)
		current = (current - 1 + delta) % #options + 1
		show()
		MenuKit.sound("Tab")
		onChange(current)
	end
	for _, side in { -1, 1 } do
		local arrow = Instance.new("TextButton")
		arrow.AutoButtonColor = true
		arrow.BorderSizePixel = 0
		arrow.BackgroundColor3 = COLORS.PanelLight
		arrow.BackgroundTransparency = 0.2
		arrow.AnchorPoint = Vector2.new(if side < 0 then 0 else 1, 0)
		arrow.Position = UDim2.fromScale(if side < 0 then 0 else 1, 0)
		arrow.Size = UDim2.fromOffset(32, 28)
		arrow.FontFace = HudStyle.font()
		arrow.TextSize = 16
		arrow.TextColor3 = COLORS.Text
		arrow.Text = if side < 0 then "<" else ">"
		arrow.Parent = control
		arrow.Activated:Connect(function()
			step(side)
		end)
	end
	show()
	return function(newIndex: number)
		current = newIndex
		show()
	end
end

function MenuKit.toggle(
	parent: Instance,
	label: string,
	description: string?,
	order: number,
	value: boolean,
	onChange: (boolean) -> ()
): (boolean) -> ()
	local set = MenuKit.picker(
		parent,
		label,
		description,
		order,
		{ "Off", "On" },
		if value then 2 else 1,
		function(i)
			onChange(i == 2)
		end
	)
	return function(newValue: boolean)
		set(if newValue then 2 else 1)
	end
end

--[[
	Slider between min and max with a step. Drag with mouse/touch; the arrow
	buttons step it (gamepad friendly). format turns the value into text.
]]
function MenuKit.slider(
	parent: Instance,
	label: string,
	description: string?,
	order: number,
	range: { min: number, max: number, step: number },
	value: number,
	format: (number) -> string,
	onChange: (number) -> ()
): (number) -> ()
	local _, control = row(parent, label, description, order)
	local current = value
	local track = Instance.new("TextButton")
	track.Name = "Track"
	track.AutoButtonColor = false
	track.Text = ""
	track.BorderSizePixel = 0
	track.BackgroundColor3 = COLORS.Empty
	track.BackgroundTransparency = 0.1
	track.AnchorPoint = Vector2.new(0, 0.5)
	track.Position = UDim2.new(0, 34, 0.5, 0)
	track.Size = UDim2.new(1, -132, 0, 8)
	track.Selectable = false
	track.Parent = control
	local fill = HudStyle.frame(track, { Size = UDim2.fromScale(0, 1), BackgroundColor3 = COLORS.Accent })
	local knob = HudStyle.frame(track, {
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0, 0.5),
		Size = UDim2.fromOffset(6, 18),
		BackgroundColor3 = COLORS.Text,
	})
	local readout = HudStyle.text(control, {
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.new(1, -34, 0, 0),
		Size = UDim2.fromOffset(60, 28),
		TextSize = 15,
		TextXAlignment = Enum.TextXAlignment.Right,
	})
	local function show()
		local t = (current - range.min) / (range.max - range.min)
		fill.Size = UDim2.fromScale(t, 1)
		knob.Position = UDim2.fromScale(t, 0.5)
		readout.Text = format(current)
	end
	local function set(newValue: number, notify: boolean)
		newValue = math.clamp(
			math.floor((newValue - range.min) / range.step + 0.5) * range.step + range.min,
			range.min,
			range.max
		)
		if newValue ~= current then
			current = newValue
			show()
			if notify then
				onChange(current)
			end
		end
	end
	local dragging = false
	local function fromX(x: number)
		local t = math.clamp((x - track.AbsolutePosition.X) / math.max(track.AbsoluteSize.X, 1), 0, 1)
		set(range.min + t * (range.max - range.min), true)
	end
	track.InputBegan:Connect(function(input)
		if
			input.UserInputType == Enum.UserInputType.MouseButton1
			or input.UserInputType == Enum.UserInputType.Touch
		then
			dragging = true
			fromX(input.Position.X)
		end
	end)
	track.InputChanged:Connect(function(input)
		if
			dragging
			and (
				input.UserInputType == Enum.UserInputType.MouseMovement
				or input.UserInputType == Enum.UserInputType.Touch
			)
		then
			fromX(input.Position.X)
		end
	end)
	track.InputEnded:Connect(function(input)
		if
			input.UserInputType == Enum.UserInputType.MouseButton1
			or input.UserInputType == Enum.UserInputType.Touch
		then
			dragging = false
			MenuKit.sound("Slider")
		end
	end)
	for _, side in { -1, 1 } do
		local arrow = Instance.new("TextButton")
		arrow.AutoButtonColor = true
		arrow.BorderSizePixel = 0
		arrow.BackgroundColor3 = COLORS.PanelLight
		arrow.BackgroundTransparency = 0.2
		arrow.AnchorPoint = Vector2.new(if side < 0 then 0 else 1, 0)
		arrow.Position = UDim2.fromScale(if side < 0 then 0 else 1, 0)
		arrow.Size = UDim2.fromOffset(28, 28)
		arrow.FontFace = HudStyle.font()
		arrow.TextSize = 16
		arrow.TextColor3 = COLORS.Text
		arrow.Text = if side < 0 then "-" else "+"
		arrow.Parent = control
		arrow.Activated:Connect(function()
			set(current + side * range.step, true)
			MenuKit.sound("Slider")
		end)
	end
	show()
	return function(newValue: number)
		set(newValue, false)
	end
end

return MenuKit
