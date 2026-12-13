--[[
	AbilityHud

	The legend and ability part of the HUD (Hud/HudStyle look):
	  - bottom left, above your health: legend name, class tag, passive icon
	    and name
	  - tactical box right of the health bars: original line icon, key, charge
	    pips, the seconds until the next charge, and a fill that rises as it
	    recharges
	  - ultimate box at the bottom centre: icon, key, charge in percent, and a
	    READY state with a soft pulse
	  - a short message when a cast is refused ("Recharging", "No room ...")
	  - Lumen's passive: direction marks around the crosshair
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local AudioEvents = require(ReplicatedStorage.Shared.Audio.AudioEvents)

local HudStyle = require(script.Parent.Parent.Hud.HudStyle)
local Icons = require(script.Parent.Parent.Hud.Icons)

local COLORS = HudStyle.Colors
local LAYOUT = HudStyle.Layout
local MARK_COUNT = 8
local GREY = Color3.fromRGB(110, 118, 132)

local AbilityHud = {}
AbilityHud.__index = AbilityHud

export type View = {
	legendName: string,
	className: string,
	classColor: Color3,
	passiveName: string,
	passiveId: string?,
	tacticalName: string,
	tacticalId: string?,
	tacticalCharges: number,
	tacticalMaxCharges: number,
	tacticalTimeLeft: number,
	tacticalCooldown: number,
	ultimateName: string,
	ultimateId: string?,
	ultimateCharge: number,
	casting: boolean,
	marks: { number }, -- screen angles (radians, 0 = up) for passive direction marks
}

type Box = {
	frame: Frame,
	fill: Frame,
	stroke: UIStroke,
	key: TextLabel,
	big: TextLabel,
	title: TextLabel,
	iconHolder: Frame,
	icon: Frame?,
	iconId: string?,
	readySince: number?,
}

local function box(parent: Instance, name: string, size: number, key: string): Box
	local frame = HudStyle.panel(parent, {
		Name = name,
		AnchorPoint = Vector2.new(0, 1),
		Size = UDim2.fromOffset(size, size),
		ClipsDescendants = true,
	})
	local stroke = frame:FindFirstChildOfClass("UIStroke") :: UIStroke
	stroke.Thickness = 2
	stroke.Transparency = 0.2
	stroke.Color = GREY
	-- Fill that rises as the ability charges.
	local fill = HudStyle.frame(frame, {
		Name = "Fill",
		AnchorPoint = Vector2.new(0, 1),
		Position = UDim2.fromScale(0, 1),
		Size = UDim2.fromScale(1, 0),
		BackgroundColor3 = Color3.new(1, 1, 1),
		BackgroundTransparency = 0.82,
	})
	local iconHolder = HudStyle.frame(frame, {
		Name = "IconHolder",
		BackgroundTransparency = 1,
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.48),
		Size = UDim2.fromOffset(size * 0.56, size * 0.56),
		ZIndex = 2,
	})
	local keyChip = HudStyle.frame(frame, {
		Name = "KeyChip",
		Position = UDim2.fromOffset(3, 3),
		Size = UDim2.fromOffset(16, 16),
		BackgroundColor3 = COLORS.Empty,
		BackgroundTransparency = 0.15,
		ZIndex = 4,
	})
	local keyLabel = HudStyle.text(keyChip, {
		Size = UDim2.fromScale(1, 1),
		TextSize = 12,
		Text = key,
		ZIndex = 4,
	})
	local big = HudStyle.text(frame, {
		Name = "Big",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.48),
		Size = UDim2.new(1, 0, 0, 30),
		TextSize = 26,
		TextStrokeTransparency = 0.4,
		ZIndex = 5,
	})
	local title = HudStyle.text(parent, {
		Name = name .. "Title",
		AnchorPoint = Vector2.new(0.5, 0),
		Size = UDim2.fromOffset(140, 14),
		TextSize = 12,
		FontFace = HudStyle.font(Enum.FontWeight.SemiBold),
		TextColor3 = COLORS.TextDim,
	})
	return {
		frame = frame,
		fill = fill,
		stroke = stroke,
		key = keyLabel,
		big = big,
		title = title,
		iconHolder = iconHolder,
		icon = nil,
		iconId = nil,
		readySince = nil,
	}
end

local function setIcon(b: Box, id: string?, color: Color3)
	if b.iconId ~= id or not b.icon then
		if b.icon then
			b.icon:Destroy()
		end
		local holder = b.iconHolder
		b.icon = Icons.draw(holder, id, holder.Size.X.Offset, color)
		Icons.setZIndex(b.icon :: Frame, 3)
		b.iconId = id
	end
	Icons.setColor(b.icon :: Frame, color)
end

function AbilityHud.new(player: Player)
	local self = setmetatable({}, AbilityHud)
	local gui = HudStyle.screenGui(player, "AbilityHud", 4, true)
	self._gui = gui

	-- Tactical, right of the vitals; ultimate at the bottom centre.
	self._tactical = box(gui, "Tactical", LAYOUT.TacticalSize, "Q")
	self._tactical.frame.Position = UDim2.new(0, LAYOUT.TacticalX, 1, -LAYOUT.AbilityBottom)
	self._tactical.title.Position =
		UDim2.new(0, LAYOUT.TacticalX + LAYOUT.TacticalSize / 2, 1, -LAYOUT.AbilityBottom + 4)
	self._ultimate = box(gui, "Ultimate", LAYOUT.UltimateSize, "Z")
	self._ultimate.frame.Position = UDim2.new(0.5, -LAYOUT.UltimateSize / 2, 1, -LAYOUT.AbilityBottom)
	self._ultimate.title.Position = UDim2.new(0.5, 0, 1, -LAYOUT.AbilityBottom + 4)

	-- Charge pips above the tactical box.
	local pips = HudStyle.frame(gui, {
		Name = "Pips",
		BackgroundTransparency = 1,
		AnchorPoint = Vector2.new(0, 1),
		Position = UDim2.new(0, LAYOUT.TacticalX, 1, -LAYOUT.AbilityBottom - LAYOUT.TacticalSize - 5),
		Size = UDim2.fromOffset(LAYOUT.TacticalSize, 6),
	})
	local layout = Instance.new("UIListLayout")
	layout.FillDirection = Enum.FillDirection.Horizontal
	layout.HorizontalAlignment = Enum.HorizontalAlignment.Center
	layout.Padding = UDim.new(0, 4)
	layout.SortOrder = Enum.SortOrder.LayoutOrder
	layout.Parent = pips
	self._pips = pips
	self._pipCount = 0

	-- Legend block above the health bars.
	local legend = HudStyle.frame(gui, {
		Name = "Legend",
		BackgroundTransparency = 1,
		AnchorPoint = Vector2.new(0, 1),
		Position = UDim2.new(0, HudStyle.Margin, 1, -(LAYOUT.VitalsBottom + 60)),
		Size = UDim2.fromOffset(LAYOUT.VitalsWidth, 44),
	})
	self._legendName = HudStyle.text(legend, {
		Size = UDim2.fromOffset(0, 26),
		AutomaticSize = Enum.AutomaticSize.X,
		TextSize = 24,
		TextXAlignment = Enum.TextXAlignment.Left,
	})
	local classTag = HudStyle.frame(legend, {
		Name = "ClassTag",
		Position = UDim2.fromOffset(0, 28),
		Size = UDim2.fromOffset(0, 16),
		AutomaticSize = Enum.AutomaticSize.X,
		BackgroundTransparency = 0.15,
	})
	local tagPadding = Instance.new("UIPadding")
	tagPadding.PaddingLeft = UDim.new(0, 6)
	tagPadding.PaddingRight = UDim.new(0, 6)
	tagPadding.Parent = classTag
	self._classTag = classTag
	self._className = HudStyle.text(classTag, {
		Size = UDim2.fromOffset(0, 16),
		AutomaticSize = Enum.AutomaticSize.X,
		TextSize = 12,
		TextColor3 = COLORS.Empty,
		TextStrokeTransparency = 1,
	})
	-- Passive: small icon + name, right of the class tag.
	self._passiveIconHolder = HudStyle.frame(legend, {
		Name = "PassiveIcon",
		BackgroundTransparency = 1,
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.new(1, 0, 0, 4),
		Size = UDim2.fromOffset(22, 22),
	})
	self._passiveIcon = nil :: Frame?
	self._passiveId = nil :: string?
	self._passiveName = HudStyle.text(legend, {
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.new(1, -28, 0, 6),
		Size = UDim2.fromOffset(180, 18),
		TextSize = 13,
		FontFace = HudStyle.font(Enum.FontWeight.SemiBold),
		TextColor3 = COLORS.TextDim,
		TextXAlignment = Enum.TextXAlignment.Right,
	})

	self._hint = HudStyle.text(gui, {
		Name = "Hint",
		AnchorPoint = Vector2.new(0.5, 1),
		Position = UDim2.new(0.5, 0, 1, -8),
		Size = UDim2.fromOffset(420, 14),
		TextSize = 11,
		FontFace = HudStyle.font(Enum.FontWeight.SemiBold),
		TextColor3 = COLORS.TextDim,
		TextTransparency = 0.25,
		Text = "Q TACTICAL   ·   Z ULTIMATE   ·   E PICK UP   ·   L LEGENDS",
	})

	local toast = HudStyle.panel(gui, {
		Name = "Toast",
		AnchorPoint = Vector2.new(0.5, 1),
		Position = UDim2.new(0.5, 0, 1, -(LAYOUT.AbilityBottom + LAYOUT.UltimateSize + 36)),
		Size = UDim2.fromOffset(0, 28),
		AutomaticSize = Enum.AutomaticSize.X,
		Visible = false,
	})
	local toastPadding = Instance.new("UIPadding")
	toastPadding.PaddingLeft = UDim.new(0, 14)
	toastPadding.PaddingRight = UDim.new(0, 14)
	toastPadding.Parent = toast
	HudStyle.frame(toast, {
		Position = UDim2.fromOffset(-14, 0),
		Size = UDim2.new(0, 3, 1, 0),
		BackgroundColor3 = COLORS.Red,
	})
	self._toastFrame = toast
	self._toast = HudStyle.text(toast, {
		Size = UDim2.fromOffset(0, 28),
		AutomaticSize = Enum.AutomaticSize.X,
		TextSize = 16,
		TextColor3 = Color3.fromRGB(255, 150, 130),
	})
	self._toastUntil = 0

	-- Direction marks around the crosshair (Lumen's passive), in real pixels.
	local marksGui = HudStyle.screenGui(player, "AbilityMarks", 5, false)
	self._marksGui = marksGui
	self._marks = {}
	for i = 1, MARK_COUNT do
		local mark = HudStyle.frame(marksGui, {
			Name = "Mark" .. i,
			BackgroundTransparency = 1,
			AnchorPoint = Vector2.new(0.5, 0.5),
			Size = UDim2.fromOffset(14, 10),
			Visible = false,
		})
		-- A small chevron pointing outward.
		HudStyle.line(mark, Vector2.new(1, 9), Vector2.new(7, 2), 2, Color3.fromRGB(90, 190, 240))
		HudStyle.line(mark, Vector2.new(13, 9), Vector2.new(7, 2), 2, Color3.fromRGB(90, 190, 240))
		self._marks[i] = mark
	end
	return self
end

function AbilityHud:toast(text: string)
	AudioEvents.emit("ActionDenied", { text = text })
	self._toast.Text = text
	self._toastUntil = os.clock() + 1.6
end

local function setPips(self, count: number, ready: number, color: Color3)
	if self._pipCount ~= count then
		for _, child in self._pips:GetChildren() do
			if child:IsA("Frame") then
				child:Destroy()
			end
		end
		if count > 1 then
			for i = 1, count do
				local slant = HudStyle.slant(self._pips, Vector2.new(16, 6), 25, {
					Name = "Pip" .. i,
					LayoutOrder = i,
				})
				slant:layer(Color3.new(1, 1, 1), 0, 1)
			end
		end
		self._pipCount = count
	end
	for _, child in self._pips:GetChildren() do
		if child:IsA("Frame") then
			local filled = child.LayoutOrder <= ready
			for _, layer in child:GetChildren() do
				if layer:IsA("Frame") then
					layer.BackgroundColor3 = if filled then color else Color3.fromRGB(60, 66, 78)
				end
			end
		end
	end
end

-- Border and fill for a box; pulses briefly when it becomes ready.
local function styleBox(b: Box, ready: boolean, color: Color3, now: number)
	if ready and not b.readySince then
		b.readySince = now
	elseif not ready then
		b.readySince = nil
	end
	local pulse = 0
	if b.readySince and not HudStyle.reducedEffects() then
		local age = now - b.readySince
		pulse = math.max(0, 1 - age / 0.6)
	end
	b.stroke.Color = if ready then color else GREY
	b.stroke.Thickness = 2 + pulse * 2
	b.fill.BackgroundColor3 = color
	b.fill.BackgroundTransparency = if ready then 0.86 - pulse * 0.4 else 0.8
end

function AbilityHud:update(view: View?)
	local shown = view ~= nil and not HudStyle.presentationActive()
	self._gui.Enabled = shown
	self._marksGui.Enabled = shown
	if not view or not shown then
		return
	end
	local now = os.clock()
	self._legendName.Text = string.upper(view.legendName)
	self._className.Text = string.upper(view.className)
	self._classTag.BackgroundColor3 = view.classColor
	self._passiveName.Text = view.passiveName
	if self._passiveId ~= view.passiveId or not self._passiveIcon then
		if self._passiveIcon then
			self._passiveIcon:Destroy()
		end
		self._passiveIcon = Icons.draw(self._passiveIconHolder, view.passiveId, 22, COLORS.Text, 2)
		self._passiveId = view.passiveId
	end

	-- Tactical
	local tac = self._tactical
	tac.title.Text = string.upper(view.tacticalName)
	local tacReady = view.tacticalCharges > 0
	setIcon(tac, view.tacticalId, if tacReady then COLORS.Text else GREY)
	if tacReady then
		tac.big.Text = ""
	else
		tac.big.Text = string.format("%d", math.ceil(view.tacticalTimeLeft))
	end
	tac.iconHolder.Visible = tacReady
	local recharge = if view.tacticalCharges >= view.tacticalMaxCharges
		then 1
		else 1 - view.tacticalTimeLeft / math.max(view.tacticalCooldown, 0.01)
	tac.fill.Size = UDim2.fromScale(1, math.clamp(recharge, 0, 1))
	styleBox(tac, tacReady, view.classColor, now)
	setPips(self, view.tacticalMaxCharges, view.tacticalCharges, view.classColor)

	-- Ultimate
	local ult = self._ultimate
	ult.title.Text = string.upper(view.ultimateName)
	local ultReady = view.ultimateCharge >= 0.999
	setIcon(ult, view.ultimateId, if ultReady then COLORS.Text else GREY)
	if ultReady then
		ult.big.Text = ""
		ult.iconHolder.Visible = true
		ult.title.Text = "READY  ·  " .. string.upper(view.ultimateName)
		ult.title.TextColor3 = view.classColor
	else
		ult.big.Text = string.format("%d%%", math.floor(view.ultimateCharge * 100))
		ult.big.TextSize = 22
		ult.iconHolder.Visible = false
		ult.title.TextColor3 = COLORS.TextDim
	end
	ult.fill.Size = UDim2.fromScale(1, math.clamp(view.ultimateCharge, 0, 1))
	styleBox(ult, ultReady, view.classColor, now)

	self._toastFrame.Visible = now < self._toastUntil

	-- Passive direction marks.
	local camera = Workspace.CurrentCamera
	local center = if camera then camera.ViewportSize / 2 else Vector2.new(400, 300)
	for i, mark in self._marks do
		local angle = view.marks[i]
		if angle then
			mark.Visible = true
			mark.Position = UDim2.fromOffset(center.X + math.sin(angle) * 70, center.Y - math.cos(angle) * 70)
			mark.Rotation = math.deg(angle)
		else
			mark.Visible = false
		end
	end
end

function AbilityHud:destroy()
	self._gui:Destroy()
	self._marksGui:Destroy()
end

return AbilityHud
