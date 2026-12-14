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
local UiTheme = require(game:GetService("ReplicatedStorage").Shared.Ui.UiTheme)
local HudLayout = require(game:GetService("ReplicatedStorage").Shared.Ui.HudLayout)
local HudRects = require(script.Parent.Parent.Ui.HudRects)
local Icon = require(script.Parent.Parent.Ui.Icon)
local Motion = require(script.Parent.Parent.Ui.Motion)
local Plate = require(script.Parent.Parent.Ui.Plate)
local Toast = require(script.Parent.Parent.Ui.Toast)

local MARK_COUNT = 8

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
	plate: Frame,
	fill: Frame,
	key: Frame,
	big: TextLabel,
	icon: GuiObject?,
	iconId: string?,
	iconSize: number,
	outline: UIStroke,
	readySince: number?,
	wasReady: boolean,
}

local function keyChip(parent: Instance, key: string): Frame
	local chip = Plate.new(parent, {
		style = "Chip",
		name = "KeyChip",
		position = UDim2.fromOffset(3, 3),
		size = UDim2.fromOffset(22, 20),
		zIndex = 6,
	})
	local label = Instance.new("TextLabel")
	label.BackgroundTransparency = 1
	label.Size = UDim2.fromScale(1, 1)
	label.Text = key
	label.TextColor3 = UiTheme.Color.TextPrimary
	label.ZIndex = 7
	UiTheme.applyType(label, "KeyCap")
	label.Parent = chip
	return chip
end

local function buttonHints(player: Player): boolean
	return player:GetAttribute("DL_ButtonHints") ~= false
end

-- A 64 x 64 (or larger) ability plate: cut corner, rising fill, icon, key chip, big text.
local function box(parent: Instance, name: string, size: number, key: string): Box
	local plate =
		Plate.new(parent, { style = "Hud", name = name, size = UDim2.fromOffset(size, size), cut = true })
	local outline = Instance.new("UIStroke")
	outline.Name = "Outline"
	outline.Color = UiTheme.Color.TextDisabled
	outline.Transparency = 0.4
	outline.Thickness = 2
	outline.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	outline.Parent = plate
	-- Fill that rises as the ability charges (cooling-down sweep fallback).
	local fill = Instance.new("Frame")
	fill.Name = "Fill"
	fill.BorderSizePixel = 0
	fill.AnchorPoint = Vector2.new(0, 1)
	fill.Position = UDim2.fromScale(0, 1)
	fill.Size = UDim2.fromScale(1, 0)
	fill.BackgroundColor3 = UiTheme.Color.Accent
	fill.BackgroundTransparency = 0.8
	fill.Parent = plate
	local chip = keyChip(plate, key)
	local big = Instance.new("TextLabel")
	big.Name = "Big"
	big.BackgroundTransparency = 1
	big.AnchorPoint = Vector2.new(0.5, 0.5)
	big.Position = UDim2.fromScale(0.5, 0.5)
	big.Size = UDim2.fromScale(1, 0.6)
	big.TextColor3 = UiTheme.Color.TextPrimary
	big.TextStrokeColor3 = UiTheme.Color.Ink
	big.TextStrokeTransparency = 0.4
	big.ZIndex = 5
	UiTheme.applyType(big, "NumeralS")
	big.Parent = plate
	return {
		plate = plate,
		fill = fill,
		key = chip,
		big = big,
		icon = nil,
		iconId = nil,
		iconSize = math.floor(size * 0.625),
		outline = outline,
		readySince = nil,
		wasReady = false,
	}
end

local function setIcon(b: Box, id: string?, color: Color3)
	if b.iconId ~= id or not b.icon then
		if b.icon then
			b.icon:Destroy()
		end
		local icon = Icon.new(b.plate, id, b.iconSize, color)
		icon.AnchorPoint = Vector2.new(0.5, 0.5)
		icon.Position = UDim2.fromScale(0.5, 0.5)
		icon.ZIndex = 3
		b.icon = icon
		b.iconId = id
	end
	Icon.setColor(b.icon :: GuiObject, color)
end

local RING_SEGMENTS = 40

-- A charge ring around the ultimate plate: 40 short frames, lit clockwise from 12 o'clock.
-- (Path2D would be smoother but its arc API is unverified; this is the spec's fallback.)
-- Sized and placed in _place from the Ultimate rect.
local function buildRing(parent: Instance): { Frame }
	local segments = {}
	for i = 1, RING_SEGMENTS do
		local angle = (i - 0.5) / RING_SEGMENTS * 2 * math.pi
		local segment = Instance.new("Frame")
		segment.Name = "Ring" .. i
		segment.BorderSizePixel = 0
		segment.AnchorPoint = Vector2.new(0.5, 0.5)
		segment.Rotation = math.deg(angle)
		segment.BackgroundColor3 = UiTheme.Color.Track
		segment.BackgroundTransparency = 0.3
		segment.Parent = parent
		segments[i] = segment
	end
	return segments
end

function AbilityHud.new(player: Player)
	local self = setmetatable({}, AbilityHud)
	self._player = player
	local gui = HudStyle.screenGui(player, "AbilityHud", UiTheme.Layer.Hud, true)
	self._gui = gui

	-- Portrait: passive icon, class edge, armor tier pips.
	self._portrait = Plate.new(gui, { style = "Hud", name = "Portrait", cut = true })
	self._portraitEdge = Instance.new("Frame")
	self._portraitEdge.Name = "ClassEdge"
	self._portraitEdge.BorderSizePixel = 0
	self._portraitEdge.AnchorPoint = Vector2.new(0, 1)
	self._portraitEdge.Position = UDim2.fromScale(0, 1)
	self._portraitEdge.Size = UDim2.new(1, 0, 0, 3)
	self._portraitEdge.Parent = self._portrait
	self._portraitIcon = nil :: GuiObject?
	self._passiveId = nil :: string?
	self._tierPips = {} :: { GuiObject }
	for i = 1, 5 do
		local pip = Icon.new(self._portrait, "tier_pip", 8, UiTheme.Color.TextDisabled)
		pip.Position = UDim2.new(0.5, (i - 3) * 10 - 4, 1, -14)
		pip.ZIndex = 4
		pip.Visible = false
		self._tierPips[i] = pip
	end

	-- Name row: legend name, class tag, display name. A list layout places the three
	-- next to each other, so no position is ever derived from a measured text width
	-- (TextBounds and AbsoluteSize are screen pixels, offsets are canvas pixels: mixing
	-- them put the tag on top of the name at every scale other than 1).
	self._nameRow = Instance.new("Frame")
	self._nameRow.Name = "NameRow"
	self._nameRow.BackgroundTransparency = 1
	self._nameRow.Parent = gui
	local rowList = Instance.new("UIListLayout")
	rowList.FillDirection = Enum.FillDirection.Horizontal
	rowList.VerticalAlignment = Enum.VerticalAlignment.Center
	rowList.SortOrder = Enum.SortOrder.LayoutOrder
	rowList.Padding = UDim.new(0, UiTheme.Space.S2)
	rowList.Parent = self._nameRow
	self._legendName = Instance.new("TextLabel")
	self._legendName.BackgroundTransparency = 1
	self._legendName.Size = UDim2.fromOffset(0, 22)
	self._legendName.AutomaticSize = Enum.AutomaticSize.X
	self._legendName.TextXAlignment = Enum.TextXAlignment.Left
	self._legendName.TextColor3 = UiTheme.Color.TextPrimary
	self._legendName.TextStrokeColor3 = UiTheme.Color.Ink
	self._legendName.TextStrokeTransparency = 0.65
	UiTheme.applyType(self._legendName, "Heading")
	self._legendName.LayoutOrder = 1
	self._legendName.Parent = self._nameRow
	self._classTag = Plate.new(self._nameRow, { style = "Chip", name = "ClassTag" })
	self._classTag.LayoutOrder = 2
	self._classTag.AutomaticSize = Enum.AutomaticSize.X
	self._classTag.Size = UDim2.fromOffset(0, 18)
	local tagPadding = Instance.new("UIPadding")
	tagPadding.PaddingLeft = UDim.new(0, 6)
	tagPadding.PaddingRight = UDim.new(0, 6)
	tagPadding.Parent = self._classTag
	self._className = Instance.new("TextLabel")
	self._className.BackgroundTransparency = 1
	self._className.AutomaticSize = Enum.AutomaticSize.X
	self._className.Size = UDim2.fromOffset(0, 18)
	self._className.TextColor3 = UiTheme.Color.Ink
	UiTheme.applyType(self._className, "Caption")
	self._className.Parent = self._classTag
	self._displayName = Instance.new("TextLabel")
	self._displayName.BackgroundTransparency = 1
	self._displayName.LayoutOrder = 3
	self._displayName.Size = UDim2.fromOffset(100, 22)
	self._displayName.TextXAlignment = Enum.TextXAlignment.Left
	self._displayName.TextTruncate = Enum.TextTruncate.AtEnd
	self._displayName.TextColor3 = UiTheme.Color.TextSecondary
	self._displayName.Text = player.DisplayName
	UiTheme.applyType(self._displayName, "BodySmall")
	self._displayName.Parent = self._nameRow

	-- Tactical and ultimate.
	self._tactical = box(gui, "Tactical", 64, "Q")
	self._ultimate = box(gui, "Ultimate", 80, "Z")
	self._ultimateRing = buildRing(gui)
	self._ultimateRingHolder = nil
	self._ultimateText = Instance.new("TextLabel")
	self._ultimateText.Name = "UltimateText"
	self._ultimateText.BackgroundTransparency = 1
	self._ultimateText.TextColor3 = UiTheme.Color.TextPrimary
	self._ultimateText.TextStrokeColor3 = UiTheme.Color.Ink
	self._ultimateText.TextStrokeTransparency = 0.4
	UiTheme.applyType(self._ultimateText, "NumeralM")
	self._ultimateText.Parent = gui

	-- Charge pips above the tactical plate.
	local pips = Instance.new("Frame")
	pips.Name = "Pips"
	pips.BackgroundTransparency = 1
	pips.AnchorPoint = Vector2.new(0, 1)
	pips.Size = UDim2.fromOffset(64, 4)
	pips.Parent = gui
	local layout = Instance.new("UIListLayout")
	layout.FillDirection = Enum.FillDirection.Horizontal
	layout.HorizontalAlignment = Enum.HorizontalAlignment.Left
	layout.Padding = UDim.new(0, 4)
	layout.SortOrder = Enum.SortOrder.LayoutOrder
	layout.Parent = pips
	self._pips = pips
	self._pipCount = 0

	self:_place()
	HudRects.Changed:Connect(function()
		self:_place()
	end)

	-- Direction marks around the crosshair (Lumen's passive), in real pixels.
	local marksGui = HudStyle.screenGui(player, "AbilityMarks", UiTheme.Layer.HudFront, false)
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

-- Positions everything from the HudLayout rects.
function AbilityHud:_place()
	local portrait, nameRow, tactical, ultimate, ultimateLabel =
		HudRects.get("Portrait"),
		HudRects.get("NameRow"),
		HudRects.get("Tactical"),
		HudRects.get("Ultimate"),
		HudRects.get("UltimateLabel")
	if not (portrait and nameRow and tactical and ultimate and ultimateLabel) then
		return
	end
	HudRects.place(self._portrait, portrait)
	HudRects.place(self._nameRow, nameRow)
	self._nameRowWidth = nameRow.w
	self._tactical.plate.Position = UDim2.fromOffset(tactical.x, tactical.y)
	self._tactical.plate.Size = UDim2.fromOffset(tactical.w, tactical.h)
	self._ultimate.plate.Position = UDim2.fromOffset(ultimate.x, ultimate.y)
	self._ultimate.plate.Size = UDim2.fromOffset(ultimate.w, ultimate.h)
	self._pips.Position = UDim2.fromOffset(tactical.x, tactical.y - 8)
	-- The ring stays inside the space HudLayout keeps free around the plate.
	local cx, cy = ultimate.x + ultimate.w / 2, ultimate.y + ultimate.h / 2
	local radius = ultimate.w / 2 + HudLayout.UltimateRingGap
	local length = 2 * math.pi * radius / RING_SEGMENTS - 1.5
	for i, segment in self._ultimateRing do
		local angle = (i - 0.5) / RING_SEGMENTS * 2 * math.pi
		segment.Size = UDim2.fromOffset(3, length)
		segment.Position = UDim2.fromOffset(cx + math.sin(angle) * radius, cy - math.cos(angle) * radius)
	end
	HudRects.place(self._ultimateText, ultimateLabel)
end

function AbilityHud:toast(text: string)
	AudioEvents.emit("ActionDenied", { text = text })
	Toast.show(text, "danger")
	-- A refused cast also shakes the tactical plate a little (4 px, 0.18 s).
	if not Motion.reduced() then
		local plate = self._tactical.plate
		local base = plate.Position
		task.spawn(function()
			local started = os.clock()
			while os.clock() - started < 0.18 do
				local k = (os.clock() - started) / 0.18
				plate.Position = base + UDim2.fromOffset(math.sin(k * 6 * math.pi) * 4 * (1 - k), 0)
				task.wait()
			end
			plate.Position = base
		end)
	end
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
				local pip = Instance.new("Frame")
				pip.Name = "Pip" .. i
				pip.BorderSizePixel = 0
				pip.LayoutOrder = i
				pip.Size = UDim2.fromOffset(10, 4)
				pip.Parent = self._pips
			end
		end
		self._pipCount = count
	end
	for _, child in self._pips:GetChildren() do
		if child:IsA("Frame") then
			child.BackgroundColor3 = if child.LayoutOrder <= ready then color else UiTheme.Color.Track
		end
	end
end

-- Outline and fill for a plate; flashes once white when it becomes ready.
local function styleBox(b: Box, ready: boolean, color: Color3, now: number)
	if ready and not b.wasReady then
		b.readySince = now
	end
	b.wasReady = ready
	local flash = 0
	if b.readySince and not Motion.reduced() then
		flash = math.max(0, 1 - (now - b.readySince) / 0.3)
	end
	b.outline.Color = if flash > 0
		then Color3.new(1, 1, 1)
		else if ready then color else UiTheme.Color.TextDisabled
	b.outline.Thickness = 2 + flash * 2
	b.outline.Transparency = if ready then 0.1 else 0.5
	b.fill.BackgroundColor3 = color
	b.fill.BackgroundTransparency = if ready then 0.88 else 0.8
end

function AbilityHud:update(view: View?)
	local shown = view ~= nil
	self._gui.Enabled = shown
	self._marksGui.Enabled = shown
	if not view or not shown then
		self._ultimateText.Visible = false
		return
	end
	local now = os.clock()
	local hints = buttonHints(self._player)
	self._tactical.key.Visible = hints
	self._ultimate.key.Visible = hints

	-- Portrait, name row.
	self._legendName.Text = string.upper(view.legendName)
	self._className.Text = string.upper(view.className)
	self._classTag.BackgroundColor3 = view.classColor
	self._portraitEdge.BackgroundColor3 = view.classColor
	self._displayName.Text = self._player.DisplayName
	-- The player name takes what is left of the row after the name and the tag, and
	-- hides when that is too little. Measured sizes are screen pixels, so they are
	-- converted to canvas pixels with the row's own measured width.
	local rowPixels = self._nameRow.AbsoluteSize.X
	local rowWidth = self._nameRowWidth or 300
	if rowPixels > 0 then
		local toCanvas = rowWidth / rowPixels
		local used = (self._legendName.AbsoluteSize.X + self._classTag.AbsoluteSize.X) * toCanvas
		local room = math.floor(rowWidth - used - 2 * UiTheme.Space.S2)
		self._displayName.Visible = room >= 60
		self._displayName.Size = UDim2.fromOffset(math.max(room, 0), 22)
	end
	if self._passiveId ~= view.passiveId or not self._portraitIcon then
		if self._portraitIcon then
			self._portraitIcon:Destroy()
		end
		local icon = Icon.new(self._portrait, view.passiveId, 40, UiTheme.Color.TextPrimary)
		icon.AnchorPoint = Vector2.new(0.5, 0.5)
		icon.Position = UDim2.new(0.5, 0, 0.5, -6)
		icon.ZIndex = 3
		self._portraitIcon = icon
		self._passiveId = view.passiveId
	end
	local character = self._player.Character
	local tier = if character then character:GetAttribute("ShieldTier") or 0 else 0
	local tierColor = UiTheme.Color.ShieldTier[tier] or UiTheme.Color.TextDisabled
	for i, pip in self._tierPips do
		pip.Visible = i <= tier
		Icon.setColor(pip, tierColor)
	end

	-- Tactical
	local tac = self._tactical
	local tacReady = view.tacticalCharges > 0
	setIcon(tac, view.tacticalId, if tacReady then UiTheme.Color.TextPrimary else UiTheme.Color.TextDisabled)
	tac.big.Text = if tacReady then "" else string.format("%d", math.ceil(view.tacticalTimeLeft))
	local recharge = if view.tacticalCharges >= view.tacticalMaxCharges
		then 1
		else 1 - view.tacticalTimeLeft / math.max(view.tacticalCooldown, 0.01)
	tac.fill.Size = UDim2.fromScale(1, math.clamp(recharge, 0, 1))
	styleBox(tac, tacReady, UiTheme.Color.Accent, now)
	setPips(self, view.tacticalMaxCharges, view.tacticalCharges, UiTheme.Color.Accent)

	-- Ultimate
	local ult = self._ultimate
	local ultReady = view.ultimateCharge >= 0.999
	setIcon(ult, view.ultimateId, if ultReady then UiTheme.Color.TextPrimary else UiTheme.Color.TextDisabled)
	ult.big.Text = ""
	ult.fill.Size = UDim2.fromScale(1, 0)
	styleBox(ult, ultReady, UiTheme.Color.Accent, now)
	self._ultimateText.Visible = true
	if view.casting then
		self._ultimateText.Text = "ACTIVE"
		UiTheme.applyType(self._ultimateText, "Label")
		self._ultimateText.TextColor3 = UiTheme.Color.Accent
		ult.outline.Color = UiTheme.Color.Accent
		ult.outline.Transparency = 0
	elseif ultReady then
		self._ultimateText.Text = "READY"
		UiTheme.applyType(self._ultimateText, "Label")
		self._ultimateText.TextColor3 = UiTheme.Color.Accent
	else
		self._ultimateText.Text = string.format("%d%%", math.floor(view.ultimateCharge * 100))
		UiTheme.applyType(self._ultimateText, "NumeralM")
		self._ultimateText.TextColor3 = UiTheme.Color.TextPrimary
	end
	-- Ring: lit clockwise to the charge; solid and gently pulsing when ready (<= 30 % change).
	local lit = math.floor(math.clamp(view.ultimateCharge, 0, 1) * RING_SEGMENTS + 0.5)
	local pulse = 0
	if ultReady and not Motion.reduced() and not Motion.reducedFlashes() then
		pulse = 0.15 + 0.15 * math.sin(now * (2 * math.pi / 1.2))
	end
	for i, segment in self._ultimateRing do
		if i <= lit then
			segment.BackgroundColor3 = UiTheme.Color.Accent
			segment.BackgroundTransparency = pulse
		else
			segment.BackgroundColor3 = UiTheme.Color.Track
			segment.BackgroundTransparency = 0.3
		end
	end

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
