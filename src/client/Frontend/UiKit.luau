--[[
	UiKit

	Small interactive pieces for the frontend screens, in the Brand style:
	angular nav buttons with an accent bar and corner ticks on focus, tabs,
	stat rows, and optional UI sounds from the audio system (silent until the
	sound thread's assets exist).
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")

local Brand = require(ReplicatedStorage.Shared.Brand.Brand)
local FrontendSettings = require(script.Parent.FrontendSettings)

local C = Brand.Colors
local UiKit = {}

-- Optional audio modules (owned by the sound thread). Missing = silent.
local function optional(path: { string }): any
	local node: Instance? = ReplicatedStorage:FindFirstChild("Shared")
	for _, name in path do
		node = node and node:FindFirstChild(name)
	end
	if node and node:IsA("ModuleScript") then
		local ok, module = pcall(require, node)
		if ok then
			return module
		end
	end
	return nil
end

local uiSounds = nil
local music = nil
local looked = false

local function audio()
	if not looked then
		looked = true
		uiSounds = optional({ "Audio", "UiSounds" })
		music = optional({ "Audio", "Music" })
	end
end

function UiKit.sound(name: string)
	audio()
	if uiSounds and type(uiSounds.play) == "function" then
		pcall(uiSounds.play, name)
	end
end

function UiKit.music(name: string?)
	audio()
	if not music then
		return
	end
	if name then
		if type(music.play) == "function" then
			pcall(music.play, name)
		end
	elseif type(music.stop) == "function" then
		pcall(music.stop)
	end
end

function UiKit.tween(object: Instance, info: TweenInfo, goal: { [string]: any })
	if FrontendSettings.reducedMotion() then
		for key, value in goal do
			(object :: any)[key] = value
		end
		return
	end
	TweenService:Create(object, info, goal):Play()
end

--[[
	A navigation button: dark slab, upper-case label, a cyan bar on the left
	that grows on hover/selection, ticks around it while focused. `sub` is an
	optional small caption under the label.
]]
function UiKit.navButton(
	parent: Instance,
	label: string,
	sub: string?,
	order: number,
	width: number?
): TextButton
	local height = if sub then 62 else 48
	local button = Instance.new("TextButton")
	button.Name = label
	button.AutoButtonColor = false
	button.Text = ""
	button.Size = UDim2.fromOffset(width or 300, height)
	button.BackgroundColor3 = C.Panel
	button.BackgroundTransparency = 0.25
	button.BorderSizePixel = 0
	button.LayoutOrder = order
	local selection = Instance.new("Frame") -- the default selection box is replaced by our ticks
	selection.BackgroundTransparency = 1
	button.SelectionImageObject = selection
	button.Parent = parent

	local accent = Brand.frame(button, "Accent", {
		Size = UDim2.new(0, 3, 1, 0),
		BackgroundColor3 = C.Cyan,
		BackgroundTransparency = 0.4,
	})
	local text = Brand.text(button, "Label", string.upper(label), Brand.Fonts.Title, 24, C.Text, {
		Position = UDim2.fromOffset(20, if sub then 8 else 0),
		Size = UDim2.new(1, -28, 0, if sub then 30 else height),
	})
	if sub then
		Brand.text(button, "Sub", sub, Brand.Fonts.Body, 14, C.Muted, {
			Position = UDim2.fromOffset(20, 36),
			Size = UDim2.new(1, -28, 0, 18),
		})
	end
	local ticks = Brand.ticks(button, C.Cyan, 8)
	ticks.Visible = false

	local function focus(on: boolean)
		ticks.Visible = on
		UiKit.tween(accent, Brand.Motion.Fast, {
			Size = if on then UDim2.new(0, 6, 1, 0) else UDim2.new(0, 3, 1, 0),
			BackgroundTransparency = if on then 0 else 0.4,
		})
		UiKit.tween(button, Brand.Motion.Fast, { BackgroundTransparency = if on then 0.05 else 0.25 })
		text.TextColor3 = if on then C.White else C.Text
		if on then
			UiKit.sound("Hover")
		end
	end
	button.MouseEnter:Connect(function()
		focus(true)
	end)
	button.MouseLeave:Connect(function()
		focus(false)
	end)
	button.SelectionGained:Connect(function()
		focus(true)
	end)
	button.SelectionLost:Connect(function()
		focus(false)
	end)
	return button
end

-- Marks a button as the chosen one (stays lit).
function UiKit.setChosen(button: GuiButton, chosen: boolean, color: Color3?)
	local accent = button:FindFirstChild("Accent") :: Frame?
	if accent then
		accent.BackgroundColor3 = if chosen then (color or C.Amber) else C.Cyan
		accent.BackgroundTransparency = if chosen then 0 else 0.4
	end
end

-- A label: value row for stat tables.
function UiKit.statRow(parent: Instance, label: string, value: string, order: number, bar: number?): Frame
	local row = Brand.frame(parent, label, {
		BackgroundTransparency = 1,
		Size = UDim2.new(1, 0, 0, if bar then 34 else 24),
		LayoutOrder = order,
	})
	Brand.text(row, "Label", string.upper(label), Brand.Fonts.Heading, 14, C.Muted, {
		Size = UDim2.new(0.5, 0, 0, 22),
	})
	Brand.text(row, "Value", value, Brand.Fonts.Title, 17, C.White, {
		Size = UDim2.new(0.5, 0, 0, 22),
		Position = UDim2.fromScale(0.5, 0),
		TextXAlignment = Enum.TextXAlignment.Right,
	})
	if bar then
		local track = Brand.frame(row, "Track", {
			Size = UDim2.new(1, 0, 0, 3),
			Position = UDim2.fromOffset(0, 26),
			BackgroundColor3 = C.Line,
		})
		Brand.frame(track, "Fill", {
			Size = UDim2.fromScale(math.clamp(bar, 0, 1), 1),
			BackgroundColor3 = C.Cyan,
		})
	end
	return row
end

-- A slanted panel: dark fill, thin border, cut top-right corner.
function UiKit.panel(parent: Instance, name: string, size: UDim2, position: UDim2): Frame
	local panel = Brand.frame(parent, name, {
		Size = size,
		Position = position,
		BackgroundColor3 = C.Panel,
		BackgroundTransparency = 0.12,
		ClipsDescendants = false,
	})
	Brand.stroke(panel, C.Line, 0.2, 1)
	Brand.frame(panel, "TopRule", {
		Size = UDim2.fromOffset(46, 3),
		Position = UDim2.fromOffset(0, -1),
		BackgroundColor3 = C.Cyan,
	})
	return panel
end

return UiKit
