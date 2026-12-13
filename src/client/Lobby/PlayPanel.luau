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

local function fitSize(text: string): number
	-- About 0.6 em per upper-case character; fit 340 px, between 40 and 64.
	return math.clamp(math.floor(340 / (0.6 * math.max(#text, 1))), 40, Type.Display)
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
	Brand.stroke(card, Color.Stroke, 0.2, 1)
	local gradient = Instance.new("UIGradient")
	gradient.Rotation = 20
	gradient.Color = ColorSequence.new(Color.PlateRaised, Color.Plate)
	gradient.Parent = card
	local mark = Brand.mark(card, 150, 1)
	mark.AnchorPoint = Vector2.new(1, 0.5)
	mark.Position = UDim2.new(1, 20, 0.5, 0)
	for _, descendant in mark:GetDescendants() do
		if descendant:IsA("Frame") then
			descendant.BackgroundTransparency = math.max(descendant.BackgroundTransparency, 0.9)
		end
	end
	Brand.frame(card, "TopRule", {
		BackgroundColor3 = Color.Accent,
		Size = UDim2.fromOffset(56, 3),
	})
	self._title = Brand.text(card, "Title", "TRIOS", LobbyStyle.Font.Label, Type.Title, Color.TextPrimary, {
		Position = UDim2.fromOffset(18, 14),
		Size = UDim2.new(1, -80, 0, 34),
	})
	self._sub = Brand.text(card, "Sub", "", LobbyStyle.Font.Heading, Type.Label, Color.TextSecondary, {
		Position = UDim2.fromOffset(18, 52),
		Size = UDim2.new(1, -80, 0, 26),
		TextTruncate = Enum.TextTruncate.AtEnd,
	})
	self._small = Brand.text(card, "Small", "", LobbyStyle.Font.Body, Type.Caption, Color.TextSecondary, {
		Position = UDim2.fromOffset(18, 82),
		Size = UDim2.new(1, -36, 0, 22),
		TextTruncate = Enum.TextTruncate.AtEnd,
	})
	self._lock =
		Brand.text(card, "Lock", "LEADER PICKS", LobbyStyle.Font.Label, Type.Caption, Color.TextDisabled, {
			AnchorPoint = Vector2.new(1, 0),
			Position = UDim2.new(1, -16, 0, 16),
			Size = UDim2.fromOffset(120, 20),
			TextXAlignment = Enum.TextXAlignment.Right,
			Visible = false,
		})
	self._spinner = spinner(card)
	self._spinner.Position = UDim2.new(1, -16, 0, 14)
	card.Activated:Connect(function()
		handlers.onMode()
	end)
	self._card = card

	-- Big button.
	local button = Instance.new("TextButton")
	button.Name = "BigButton"
	button.AutoButtonColor = false
	button.Text = ""
	button.BorderSizePixel = 0
	button.Parent = root
	self._buttonText = Brand.text(button, "Text", "PLAY", LobbyStyle.Font.Label, Type.Display, Color.Ink, {
		Size = UDim2.fromScale(1, 1),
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
	button.MouseButton1Down:Connect(function()
		TweenService:Create(self._press, TweenInfo.new(0.12), { Scale = 0.97 }):Play()
	end)
	button.MouseButton1Up:Connect(function()
		TweenService:Create(self._press, TweenInfo.new(0.12), { Scale = 1 }):Play()
	end)
	button.MouseLeave:Connect(function()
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
	Brand.stroke(chip, Color.Stroke, 0.4, 1)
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
	self._small.Visible = layout.card.h >= 120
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
function PlayPanel:set(view: any, fill: boolean)
	self._kind = view.buttonKind
	self._enabled = view.buttonEnabled
	self._fill = fill
	self._title.Text = view.cardTitle
	self._sub.Text = view.cardSub
	self._small.Text = view.cardSmall
	self._lock.Visible = view.modeLocked
	self._spinner.Visible = view.spinner
	local style = COLORS[view.buttonKind] or COLORS.play
	self._button.BackgroundColor3 = style.fill
	self._button.BackgroundTransparency = if view.buttonEnabled then 0 else 0.5
	self._buttonText.Text = view.buttonText
	self._buttonText.TextSize = fitSize(view.buttonText)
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
	UiKit.sound("Confirm")
	self._press.Scale = 0.97
	TweenService:Create(self._press, TweenInfo.new(0.12), { Scale = 1 }):Play()
end

return PlayPanel
