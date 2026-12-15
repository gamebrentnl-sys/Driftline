--[[
	PlayPanel

	The bottom-left stack of the lobby (spec 11, 6.5): mode card, big button and the fill chip.
	Everything it shows comes from LobbyView.derive (pure, tested); this file only draws it.

	  local panel = PlayPanel.new(parent, { onPress = fn(kind), onMode = fn(), onFill = fn(on) })
	  panel:layout(layout)
	  panel:set(view, fill)          -- a LobbyView.View
	  panel:step(dt)                 -- spinner
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")

local Brand = require(ReplicatedStorage.Shared.Brand.Brand)
local FrontendSettings = require(script.Parent.Parent.Frontend.FrontendSettings)
local UiKit = require(script.Parent.Parent.Frontend.UiKit)
local LobbyStyle = require(script.Parent.LobbyStyle)

local Color = LobbyStyle.Color
local Type = LobbyStyle.Type

local PlayPanel = {}
PlayPanel.__index = PlayPanel

local SPIN_SECONDS = 0.9

-- Three arc segments that turn together.
local function spinner(parent: Instance): Frame
	local holder = Brand.frame(parent, "Spinner", {
		BackgroundTransparency = 1,
		AnchorPoint = Vector2.new(1, 0),
		Size = UDim2.fromOffset(34, 34),
		Visible = false,
	})
	for index = 0, 2 do
		local arm = Brand.frame(holder, "Arm", {
			BackgroundTransparency = 1,
			Size = UDim2.fromScale(1, 1),
			Rotation = index * 120,
		})
		Brand.frame(arm, "Segment", {
			BackgroundColor3 = Color.Accent,
			AnchorPoint = Vector2.new(0.5, 0),
			Position = UDim2.fromScale(0.5, 0),
			Size = UDim2.fromOffset(5, 12),
		})
	end
	return holder
end

local Art = require(script.Parent.LobbyArt)
local function feedback(button)
	local rim = Brand.stroke(button, Color.Accent, 0.68, 1)
	local function on()
		if not button.Active then
			return
		end
		rim.Transparency = 0
		rim.Thickness = 2
		UiKit.sound("Hover")
	end
	local function off()
		rim.Transparency = 0.68
		rim.Thickness = 1
	end
	button.MouseEnter:Connect(on)
	button.MouseLeave:Connect(off)
	button.SelectionGained:Connect(on)
	button.SelectionLost:Connect(off)
end

function PlayPanel.new(
	parent: Instance,
	handlers: { onPress: (string) -> (), onMode: () -> (), onFill: (boolean) -> () }
)
	local self = setmetatable({}, PlayPanel)
	self._handlers = handlers
	self._kind = "play"
	self._enabled = true
	self._spin = 0
	self._fill = true

	local root = Brand.frame(parent, "PlayPanel", { BackgroundTransparency = 1 })
	self.frame = root

	-- Mode card.
	local card = Instance.new("TextButton")
	card.Name = "ModeCard"
	card.AutoButtonColor = false
	card.Text = ""
	card.BorderSizePixel = 0
	card.BackgroundColor3 = Color.Plate
	card.BackgroundTransparency = 0.08
	card.ClipsDescendants = true
	card.Parent = root
	feedback(card)
	self._coast = Art.paint(card, false, 1)
	Art.shade(card, 2)
	Brand.frame(card, "Edge", { BackgroundColor3 = Color.Accent, Size = UDim2.new(0, 4, 1, 0), ZIndex = 3 })
	self._eyebrow =
		Brand.text(card, "Eyebrow", "DEPLOYMENT  /  01", LobbyStyle.Font.Label, 13, Color.Accent, {
			Position = UDim2.fromOffset(20, 9),
			Size = UDim2.new(1, -38, 0, 18),
			ZIndex = 3,
		})
	self._title = Brand.text(card, "Title", "TRIOS", LobbyStyle.Font.Label, 36, Color.White, {
		Position = UDim2.fromOffset(19, 30),
		Size = UDim2.new(1, -38, 0, 37),
		ZIndex = 3,
		TextTruncate = Enum.TextTruncate.AtEnd,
	})
	self._sub = Brand.text(card, "Sub", "", LobbyStyle.Font.Heading, 16, Color.TextSecondary, {
		Position = UDim2.fromOffset(20, 70),
		Size = UDim2.new(1, -32, 0, 23),
		ZIndex = 3,
		TextTruncate = Enum.TextTruncate.AtEnd,
	})
	self._small = Brand.text(card, "Small", "", LobbyStyle.Font.Label, 14, Color.TextPrimary, {
		Position = UDim2.fromOffset(20, 96),
		Size = UDim2.new(1, -30, 0, 22),
		ZIndex = 3,
		TextTruncate = Enum.TextTruncate.AtEnd,
	})
	self._change = Brand.text(card, "Change", "CHANGE MODE   >", LobbyStyle.Font.Label, 16, Color.Accent, {
		Position = UDim2.new(0, 18, 1, -37),
		Size = UDim2.fromOffset(150, 28),
		ZIndex = 3,
	})
	self._lock = Brand.text(card, "Lock", "LEADER PICKS", LobbyStyle.Font.Label, 15, Color.TextPrimary, {
		Position = UDim2.new(0, 18, 1, -35),
		Size = UDim2.fromOffset(160, 25),
		ZIndex = 3,
	})
	self._spinner = spinner(card)
	self._spinner.ZIndex = 4
	self._spinner.Position = UDim2.new(1, -16, 0, 14)
	card.Activated:Connect(function()
		if self._canPick then
			handlers.onMode()
		end
	end)
	self._card = card

	-- Big button.
	local button = Instance.new("TextButton")
	button.Name = "BigButton"
	button.AutoButtonColor = false
	button.Text = ""
	button.BorderSizePixel = 0
	button.Parent = root
	self._glow = Art.ramp(button, Color3.fromRGB(255, 211, 105), Color3.fromRGB(221, 151, 34), 8)
	Brand.stroke(button, Color3.fromRGB(255, 225, 148), 0.24, 2)
	self._rails = Brand.frame(button, "Speed", { BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1) })
	for i = 0, 2 do
		Brand.frame(self._rails, "Stripe", {
			BackgroundColor3 = Color.Ink,
			BackgroundTransparency = 0.78 + i * 0.06,
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.new(1, -26 - 11 * i, 0.5, 0),
			Size = UDim2.new(0, 6, 0.46, 0),
			Rotation = 21,
		})
	end
	self._buttonText = Brand.text(button, "Text", "PLAY", LobbyStyle.Font.Label, Type.Display, Color.Ink, {
		Size = UDim2.fromScale(1, 1),
		TextXAlignment = Enum.TextXAlignment.Center,
	})
	Brand.text(button, "Arrow", "▶", LobbyStyle.Font.Label, 31, Color.Ink, {
		Position = UDim2.fromOffset(30, 0),
		Size = UDim2.new(0, 40, 1, 0),
		TextXAlignment = Enum.TextXAlignment.Center,
	})
	self._bar = Brand.frame(button, "Bar", {
		BackgroundColor3 = Color.Danger,
		AnchorPoint = Vector2.new(0, 1),
		Position = UDim2.fromScale(0, 1),
		Size = UDim2.new(1, 0, 0, 6),
		Visible = false,
	})
	self._press = Instance.new("UIScale")
	self._press.Parent = button
	button.MouseEnter:Connect(function()
		if self._enabled then
			self._glow.Rotation = 165
			UiKit.sound("Hover")
		end
	end)
	button.MouseButton1Down:Connect(function()
		if not self._enabled or FrontendSettings.reducedMotion() then
			return
		end
		TweenService:Create(self._press, TweenInfo.new(0.12), { Scale = 0.97 }):Play()
	end)
	button.MouseButton1Up:Connect(function()
		TweenService:Create(self._press, TweenInfo.new(0.12), { Scale = 1 }):Play()
	end)
	button.MouseLeave:Connect(function()
		self._glow.Rotation = 12
		self._press.Scale = 1
	end)
	button.Activated:Connect(function()
		if self._enabled then
			handlers.onPress(self._kind)
		end
	end)
	self._button = button

	-- Fill chip, or the dimmed hint when the squad is not ready.
	local chip = Instance.new("TextButton")
	chip.Name = "FillChip"
	chip.AutoButtonColor = false
	chip.Text = ""
	chip.BorderSizePixel = 0
	chip.BackgroundColor3 = Color.Plate
	chip.BackgroundTransparency = 0.25
	chip.Parent = root
	feedback(chip)
	local box = Brand.frame(chip, "Box", {
		BackgroundTransparency = 1,
		AnchorPoint = Vector2.new(0, 0.5),
		Position = UDim2.new(0, 12, 0.5, 0),
		Size = UDim2.fromOffset(18, 18),
	})
	Brand.stroke(box, Color.TextSecondary, 0, 2)
	self._tick = Brand.frame(box, "Tick", {
		BackgroundColor3 = Color.Accent,
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromOffset(10, 10),
	})
	Brand.text(chip, "Label", "Fill teammates", LobbyStyle.Font.Body, Type.BodySmall, Color.TextPrimary, {
		Position = UDim2.fromOffset(40, 0),
		Size = UDim2.new(1, -48, 1, 0),
	})
	self._state = Brand.text(chip, "State", "ON", LobbyStyle.Font.Label, 16, Color.Accent, {
		Position = UDim2.new(1, -62, 0, 0),
		Size = UDim2.new(0, 48, 1, 0),
		TextXAlignment = Enum.TextXAlignment.Right,
	})
	chip.Activated:Connect(function()
		handlers.onFill(not self._fill)
	end)
	self._chip = chip
	self._caption =
		Brand.text(root, "Caption", "", LobbyStyle.Font.Body, Type.BodySmall, Color.TextDisabled, {
			Visible = false,
		})
	return self
end

function PlayPanel:layout(layout: any)
	local play = layout.play
	LobbyStyle.place(self.frame, play)
	local function relative(rect: any)
		return { x = rect.x - play.x, y = rect.y - play.y, w = rect.w, h = rect.h }
	end
	LobbyStyle.place(self._card, relative(layout.card))
	LobbyStyle.place(self._button, relative(layout.button))
	LobbyStyle.place(self._chip, relative(layout.chip))
	LobbyStyle.place(self._caption, relative(layout.chip))
	self._width = layout.button.w
	self._short = layout.card.h < 120
	self._eyebrow.Visible = not self._short
	self._title.TextSize = if self._short then 25 else 36
	self._title.Position = UDim2.fromOffset(19, if self._short then 7 else 30)
	self._sub.Position = UDim2.fromOffset(20, if self._short then 42 else 70)
	self._change.Position = UDim2.new(0, 18, 1, -35)
	self._small.Position = UDim2.fromOffset(20, if self._short then 65 else 96)
end

local COLORS = {
	play = { fill = Color.Warn, text = Color.Ink, bar = false },
	enter = { fill = Color.Warn, text = Color.Ink, bar = false },
	ready = { fill = Color.Plate, text = Color.Accent, bar = false, outline = Color.Accent },
	unready = { fill = Color.PlateRaised, text = Color.TextPrimary, bar = true },
	cancel = { fill = Color.PlateRaised, text = Color.TextPrimary, bar = true },
	disabled = { fill = Color.PlateRaised, text = Color.TextSecondary, bar = false },
}

-- Draws a LobbyView.View.
function PlayPanel:set(view: any, fill: boolean, canPick: boolean, modeId: string)
	self._canPick = canPick
	self._card.Active = canPick
	self._card.Selectable = canPick
	self._change.Visible = canPick
	self._state.Text = if fill then "ON" else "OFF"
	self._state.TextColor3 = if fill then Color.Accent else Color.TextSecondary
	local yard = modeId == "ProvingYard"
	if yard and not self._yard then
		self._yard = Art.paint(self._card, true, 1)
	end
	self._coast.Visible = not yard
	if self._yard then
		self._yard.Visible = yard
	end
	self._small.Visible = view.spinner or (view.modeLocked and not self._short)
	self._glow.Enabled = view.buttonKind == "play" or view.buttonKind == "enter"
	self._rails.Visible = self._glow.Enabled
	self._button.Selectable = view.buttonEnabled
	self._kind = view.buttonKind
	self._enabled = view.buttonEnabled
	self._fill = fill
	self._eyebrow.Text = if yard then "TRAINING  /  01" else "DEPLOYMENT  /  01"
	self._title.Text = if yard then "PRACTICE RANGE" else view.cardTitle
	self._sub.Text = view.cardSub
	self._small.Text = view.cardSmall
	self._lock.Visible = view.modeLocked and not view.spinner
	self._spinner.Visible = view.spinner
	local style = COLORS[view.buttonKind] or COLORS.play
	self._button.BackgroundColor3 = style.fill
	self._button.BackgroundTransparency = if view.buttonEnabled then 0 else 0.5
	self._buttonText.Text = view.buttonText
	self._buttonText.TextSize =
		math.min(52, math.floor(((self._width or 300) - 52) / (0.62 * math.max(#view.buttonText, 1))))
	self._buttonText.TextColor3 = style.text
	self._buttonText.TextTransparency = if view.buttonEnabled then 0 else 0.4
	self._bar.Visible = style.bar
	local outline = self._button:FindFirstChildOfClass("UIStroke")
	if style.outline then
		if not outline then
			outline = Brand.stroke(self._button, style.outline, 0, 2)
		end
		outline.Color = style.outline
		outline.Enabled = true
	elseif outline then
		outline.Enabled = false
	end
	self._chip.Visible = view.showFill and view.caption == ""
	self._tick.Visible = fill
	self._caption.Visible = view.caption ~= ""
	self._caption.Text = view.caption
	if view.spinner and FrontendSettings.reducedMotion() then
		self._spinner.Rotation = 0
	end
end

function PlayPanel:step(dt: number)
	if self._spinner.Visible and not FrontendSettings.reducedMotion() then
		self._spin = (self._spin + dt / SPIN_SECONDS) % 1
		self._spinner.Rotation = self._spin * 360
	end
end

-- Plays the button as pressed (keyboard / gamepad shortcut).
function PlayPanel:flash()
	if not self._enabled or FrontendSettings.reducedMotion() then
		return
	end
	UiKit.sound("Confirm")
	self._press.Scale = 0.97
	TweenService:Create(self._press, TweenInfo.new(0.12), { Scale = 1 }):Play()
end

return PlayPanel
