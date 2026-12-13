--[[
	Toast

	One short centred message above the ultimate: "RECHARGING", "NO ROOM TO
	DEPLOY", "INVENTORY FULL". One at a time; the same text again restarts the
	hold instead of stacking. Enter 0.12 s, hold 1.6 s, exit 0.22 s.
	Danger toasts (refusals) get a Danger edge, info toasts an Accent edge.
	Spec: docs/specs/hud-interface.md 7.6.
]]

local Players = game:GetService("Players")

local UiTheme = require(game:GetService("ReplicatedStorage").Shared.Ui.UiTheme)
local HudLayout = require(game:GetService("ReplicatedStorage").Shared.Ui.HudLayout)
local HudStyle = require(script.Parent.Parent.Hud.HudStyle)
local HudVisibility = require(script.Parent.HudVisibility)
local Motion = require(script.Parent.Motion)
local Plate = require(script.Parent.Plate)
local SafeArea = require(script.Parent.SafeArea)
local UiScale = require(script.Parent.UiScale)

local Toast = {}

Toast.EnterTime = 0.12
Toast.HoldTime = 1.6
Toast.ExitTime = 0.22

local gui: ScreenGui? = nil
local plate: Frame? = nil
local label: TextLabel? = nil
local edge: Frame? = nil
local token = 0
local lastText = ""

local function place()
	if not plate then
		return
	end
	local canvas = UiScale.canvas()
	local rects = HudLayout.compute(canvas, SafeArea.get(), UiScale.preset(), { inMatch = true })
	local r = rects.Toast
	plate.Position = UDim2.fromOffset(r.x + r.w / 2, r.y + r.h / 2)
end

local function build()
	if gui then
		return
	end
	local player = Players.LocalPlayer
	gui = HudStyle.screenGui(player, "DriftlineToast", UiTheme.Layer.Toasts, true)
	HudVisibility.register(gui, UiTheme.Layer.Toasts)
	plate = Plate.new(gui, {
		style = "Hud",
		name = "Toast",
		anchor = Vector2.new(0.5, 0.5),
		size = UDim2.fromOffset(0, 32),
		edge = UiTheme.Color.Accent,
	})
	plate.AutomaticSize = Enum.AutomaticSize.X
	plate.Visible = false
	edge = plate:FindFirstChild("Edge") :: Frame
	local padding = Instance.new("UIPadding")
	padding.PaddingLeft = UDim.new(0, 18)
	padding.PaddingRight = UDim.new(0, 16)
	padding.Parent = plate
	label = Instance.new("TextLabel")
	label.BackgroundTransparency = 1
	label.AutomaticSize = Enum.AutomaticSize.X
	label.Size = UDim2.fromOffset(0, 32)
	label.TextColor3 = UiTheme.Color.TextPrimary
	UiTheme.applyType(label, "Label")
	label.Parent = plate
	place()
	UiScale.Changed:Connect(place)
	SafeArea.start()
	SafeArea.Changed:Connect(place)
end

-- kind: "danger" (refusal, default) or "info".
function Toast.show(text: string, kind: string?)
	build()
	local p, l, e = plate :: Frame, label :: TextLabel, edge :: Frame
	local sameText = text == lastText and p.Visible
	lastText = text
	token += 1
	local mine = token
	l.Text = string.upper(text)
	e.BackgroundColor3 = if kind == "info" then UiTheme.Color.Accent else UiTheme.Color.Danger
	p.Visible = true
	local base = p:GetAttribute("PlateBase") or 0.2
	local shown = Plate.transparency(base)
	if not sameText then
		p.BackgroundTransparency = 1
		l.TextTransparency = 1
		Motion.tween(p, UiTheme.Motion.Fast, { BackgroundTransparency = shown })
		Motion.tween(l, UiTheme.Motion.Fast, { TextTransparency = 0 })
	end
	task.delay(Toast.EnterTime + Toast.HoldTime, function()
		if token ~= mine then
			return
		end
		local out = TweenInfo.new(Toast.ExitTime, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
		Motion.tween(p, out, { BackgroundTransparency = 1 })
		Motion.tween(l, out, { TextTransparency = 1 })
		task.delay(Toast.ExitTime, function()
			if token == mine then
				p.Visible = false
				lastText = ""
			end
		end)
	end)
end

return Toast
