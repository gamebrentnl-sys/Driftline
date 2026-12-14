--[[
	WeaponPanel

	Bottom right (spec 12, 7.7): the WeaponCard and the WeaponTabs above it.

	WeaponCard: weapon name, fire-mode chip with its toggle key, ammo glyph and
	reserve count, the magazine count in a fixed-width box, and a magazine bar.
	The left edge uses the ammo type colour. States: low ammo (count Warn), empty
	(count DangerText, RELOAD prompt with key chip), reloading (Accent progress
	bar and RELOADING), no reserve ("0" in DangerText), infinite reserve.
	WeaponTabs: one chip per slot; the active one gets an Accent underline.

	Fed each frame by GunplayHud with the info table the gunplay controller sends.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local GunplayConfig = require(ReplicatedStorage.Shared.Gunplay.GunplayConfig)
local UiTheme = require(ReplicatedStorage.Shared.Ui.UiTheme)
local HudRects = require(script.Parent.Parent.Ui.HudRects)
local Icon = require(script.Parent.Parent.Ui.Icon)
local Motion = require(script.Parent.Parent.Ui.Motion)
local Plate = require(script.Parent.Parent.Ui.Plate)

local T = UiTheme.Color

local WeaponPanel = {}
WeaponPanel.__index = WeaponPanel

local function label(parent: Instance, token: string, props: { [string]: any }): TextLabel
	local l = Instance.new("TextLabel")
	l.BackgroundTransparency = 1
	l.BorderSizePixel = 0
	l.TextColor3 = T.TextPrimary
	l.TextStrokeColor3 = T.Ink
	l.TextStrokeTransparency = 0.65
	UiTheme.applyType(l, token)
	for key, value in props do
		(l :: any)[key] = value
	end
	l.Parent = parent
	return l
end

local function keyChip(parent: Instance, key: string, position: UDim2): Frame
	local chip = Plate.new(parent, {
		style = "Chip",
		name = "KeyChip",
		position = position,
		size = UDim2.fromOffset(22, 20),
	})
	label(chip, "KeyCap", { Size = UDim2.fromScale(1, 1), Text = key, TextStrokeTransparency = 1 })
	return chip
end

function WeaponPanel.new(gui: Instance)
	local self = setmetatable({}, WeaponPanel)
	self._lastWeapon = ""
	self._lastAmmoType = ""
	self._reloadPulse = 0
	self._unarmed = false

	local card = Plate.new(gui, { style = "Hud", name = "WeaponCard", cut = true })
	self._card = card
	self._edge = Instance.new("Frame")
	self._edge.Name = "AmmoEdge"
	self._edge.BorderSizePixel = 0
	self._edge.BackgroundColor3 = T.Ammo.Light
	self._edge.Size = UDim2.new(0, 4, 1, 0)
	self._edge.ZIndex = 2
	self._edge.Parent = card

	self._weaponText = label(card, "Heading", {
		Position = UDim2.fromOffset(16, 6),
		Size = UDim2.fromOffset(180, 26),
		TextXAlignment = Enum.TextXAlignment.Left,
		TextTruncate = Enum.TextTruncate.AtEnd,
	})
	-- Fire mode chip and its toggle key.
	self._modeChip = Plate.new(card, {
		style = "Chip",
		name = "ModeChip",
		position = UDim2.fromOffset(16, 36),
		size = UDim2.fromOffset(0, 20),
	})
	self._modeChip.AutomaticSize = Enum.AutomaticSize.X
	local modePadding = Instance.new("UIPadding")
	modePadding.PaddingLeft = UDim.new(0, 8)
	modePadding.PaddingRight = UDim.new(0, 8)
	modePadding.Parent = self._modeChip
	self._modeText = label(self._modeChip, "Caption", {
		Size = UDim2.fromOffset(0, 20),
		AutomaticSize = Enum.AutomaticSize.X,
		TextColor3 = T.Accent,
		TextStrokeTransparency = 1,
	})
	-- The chip and its key sit in one row with a list layout: the key follows the chip's
	-- real width at every scale (an offset from AbsoluteSize is only right at scale 1).
	local modeRow = Instance.new("Frame")
	modeRow.Name = "ModeRow"
	modeRow.BackgroundTransparency = 1
	modeRow.Position = UDim2.fromOffset(16, 36)
	modeRow.Size = UDim2.fromOffset(180, 20)
	modeRow.Parent = card
	local modeList = Instance.new("UIListLayout")
	modeList.FillDirection = Enum.FillDirection.Horizontal
	modeList.VerticalAlignment = Enum.VerticalAlignment.Center
	modeList.SortOrder = Enum.SortOrder.LayoutOrder
	modeList.Padding = UDim.new(0, 6)
	modeList.Parent = modeRow
	self._modeChip.Position = UDim2.new()
	self._modeChip.LayoutOrder = 1
	self._modeChip.Parent = modeRow
	self._modeKey = keyChip(modeRow, "B", UDim2.new())
	self._modeKey.LayoutOrder = 2
	-- RELOAD prompt replaces the fire mode chip when the magazine is empty.
	self._reloadPrompt = Instance.new("Frame")
	self._reloadPrompt.Name = "ReloadPrompt"
	self._reloadPrompt.BackgroundTransparency = 1
	self._reloadPrompt.Position = UDim2.fromOffset(16, 36)
	self._reloadPrompt.Size = UDim2.fromOffset(120, 20)
	self._reloadPrompt.Visible = false
	self._reloadPrompt.Parent = card
	label(self._reloadPrompt, "Label", {
		Size = UDim2.fromOffset(70, 20),
		Text = "RELOAD",
		TextColor3 = T.DangerText,
		TextXAlignment = Enum.TextXAlignment.Left,
	})
	keyChip(self._reloadPrompt, "R", UDim2.fromOffset(76, 0))

	-- Ammo glyph and reserve.
	self._ammoIcon = nil :: GuiObject?
	self._reserveText = label(card, "NumeralS", {
		Position = UDim2.fromOffset(40, 60),
		Size = UDim2.fromOffset(80, 22),
		TextXAlignment = Enum.TextXAlignment.Left,
		TextColor3 = T.TextSecondary,
		Text = "∞",
	})
	-- Magazine count: fixed box sized for "888" so it never jitters.
	self._ammoText = label(card, "NumeralXL", {
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.new(1, -16, 0, 2),
		Size = UDim2.fromOffset(104, 58),
		TextXAlignment = Enum.TextXAlignment.Right,
		TextStrokeTransparency = 0.5,
		Text = "0",
	})
	local sizeLimit = Instance.new("UITextSizeConstraint")
	sizeLimit.MaxTextSize = math.floor(UiTheme.Type.NumeralXL.size * 1.15)
	sizeLimit.Parent = self._ammoText
	-- Magazine bar (3 px) along the bottom; Accent progress while reloading.
	local gauge = Instance.new("Frame")
	gauge.Name = "Gauge"
	gauge.BorderSizePixel = 0
	gauge.BackgroundColor3 = T.Track
	gauge.BackgroundTransparency = 0.35
	gauge.Position = UDim2.new(0, 16, 1, -10)
	gauge.Size = UDim2.new(1, -32, 0, 3)
	gauge.Parent = card
	self._gauge = gauge
	self._gaugeFill = Instance.new("Frame")
	self._gaugeFill.BorderSizePixel = 0
	self._gaugeFill.BackgroundColor3 = T.TextPrimary
	self._gaugeFill.Size = UDim2.fromScale(1, 1)
	self._gaugeFill.Parent = gauge
	self._reloadCaption = label(card, "Caption", {
		AnchorPoint = Vector2.new(1, 1),
		Position = UDim2.new(1, -16, 1, -14),
		Size = UDim2.fromOffset(110, 18),
		TextXAlignment = Enum.TextXAlignment.Right,
		TextColor3 = T.Accent,
		Text = "RELOADING",
		Visible = false,
	})

	-- Tabs above the card: one per slot.
	local tabs = Instance.new("Frame")
	tabs.Name = "WeaponTabs"
	tabs.BackgroundTransparency = 1
	tabs.Parent = gui
	self._tabs = tabs
	local list = Instance.new("UIListLayout")
	list.FillDirection = Enum.FillDirection.Horizontal
	list.HorizontalAlignment = Enum.HorizontalAlignment.Right
	list.VerticalAlignment = Enum.VerticalAlignment.Bottom
	list.SortOrder = Enum.SortOrder.LayoutOrder
	list.Padding = UDim.new(0, UiTheme.Space.S1)
	list.Parent = tabs
	self._slots = {}
	for i, weaponId in GunplayConfig.Loadout do
		local weapon = GunplayConfig.Weapons and GunplayConfig.Weapons[weaponId]
		local name = if weapon and weapon.DisplayName then weapon.DisplayName else string.upper(weaponId)
		local tab = Plate.new(tabs, { style = "Chip", name = weaponId })
		tab.LayoutOrder = i
		tab.AutomaticSize = Enum.AutomaticSize.X
		tab.Size = UDim2.fromOffset(0, 28)
		local padding = Instance.new("UIPadding")
		padding.PaddingLeft = UDim.new(0, 8)
		padding.PaddingRight = UDim.new(0, 8)
		padding.Parent = tab
		local text = label(tab, "Caption", {
			Size = UDim2.fromOffset(0, 28),
			AutomaticSize = Enum.AutomaticSize.X,
			Text = string.format("%d  %s", i, string.upper(name)),
			TextStrokeTransparency = 1,
		})
		local underline = Instance.new("Frame")
		underline.Name = "Underline"
		underline.BorderSizePixel = 0
		underline.BackgroundColor3 = T.Accent
		underline.AnchorPoint = Vector2.new(0, 1)
		underline.Position = UDim2.new(0, -8, 1, 0)
		underline.Size = UDim2.new(1, 16, 0, 2)
		underline.Visible = false
		underline.Parent = tab
		self._slots[i] = { name = name, label = text, underline = underline, frame = tab }
	end

	local function place()
		local cardRect, tabsRect = HudRects.get("WeaponCard"), HudRects.get("WeaponTabs")
		if cardRect then
			HudRects.place(card, cardRect)
			self._cardRect = cardRect
		end
		if tabsRect then
			HudRects.place(tabs, tabsRect)
		end
	end
	place()
	HudRects.Changed:Connect(place)
	return self
end

function WeaponPanel:_setSlotNames(slotNames: { string }?)
	if not slotNames then
		return
	end
	for i, slot in self._slots do
		local name = slotNames[i]
		if name and slot.name ~= name then
			slot.name = name
			slot.label.Text = string.format("%d  %s", i, string.upper(name))
		end
	end
end

function WeaponPanel:_highlight(activeName: string?, activeIndex: number?)
	for i, slot in self._slots do
		local active = if activeIndex then i == activeIndex else slot.name == activeName
		slot.underline.Visible = active
		slot.label.TextColor3 = if active then T.TextPrimary else T.TextSecondary
		slot.frame.BackgroundColor3 = if active then T.PlateRaised else T.Plate
		slot.frame.BackgroundTransparency = if active then 0.15 else 0.5
	end
end

function WeaponPanel:_setAmmoType(ammoType: string?)
	local key = ammoType or "Light"
	if self._lastAmmoType == key then
		return
	end
	self._lastAmmoType = key
	local color = T.Ammo[key] or T.Ammo.Light
	self._edge.BackgroundColor3 = color
	if self._ammoIcon then
		self._ammoIcon:Destroy()
	end
	local icon = Icon.new(self._card, "ammo_" .. string.lower(key), 18, color)
	icon.Position = UDim2.fromOffset(16, 62)
	icon.ZIndex = 3
	self._ammoIcon = icon
	icon.Visible = not self._unarmed
end

-- Fists: no magazine, nothing selected except slot 3.
function WeaponPanel:setUnarmed(slotNames: { string }?)
	self:_setSlotNames(slotNames)
	-- No magazine: the ammo number, glyph, reserve and bar are hidden instead of
	-- showing a dash and an empty track; the chip says what the slot does.
	self._unarmed = true
	self._ammoText.Text = ""
	self._reserveText.Text = ""
	self._gauge.Visible = false
	if self._ammoIcon then
		self._ammoIcon.Visible = false
	end
	self._edge.BackgroundColor3 = T.TextDisabled
	self._lastAmmoType = ""
	self._weaponText.Text = "FISTS"
	self._modeText.Text = "MELEE"
	self._modeChip.Visible = true
	self._modeKey.Visible = false
	self._reloadPrompt.Visible = false
	self._reloadCaption.Visible = false
	self:_highlight(nil, 3)
	self._lastWeapon = "FISTS"
end

function WeaponPanel:update(info)
	self:_setSlotNames(info.slotNames)
	self._unarmed = false
	self._gauge.Visible = true
	if self._ammoIcon then
		self._ammoIcon.Visible = true
	end
	local weapon = GunplayConfig.Weapons and GunplayConfig.Weapons[info.weaponId]
	self:_setAmmoType(weapon and weapon.AmmoType)

	local reloading = info.reloadProgress ~= nil
	local empty = info.ammo == 0
	local lowAmmo = info.ammo <= math.ceil(info.magSize * 0.25)
	local ammoColor = if empty then T.DangerText elseif lowAmmo then T.Warn else T.TextPrimary
	self._ammoText.Text = tostring(info.ammo)
	self._ammoText.TextColor3 = ammoColor

	-- Reserve: infinite shows the sign, no reserve shows 0 in DangerText.
	if info.reserve == nil then
		self._reserveText.Text = "∞"
		self._reserveText.TextColor3 = T.TextSecondary
	else
		self._reserveText.Text = tostring(info.reserve)
		self._reserveText.TextColor3 = if info.reserve <= 0 then T.DangerText else T.TextSecondary
	end

	self._weaponText.Text = string.upper(info.weaponName)
	self._modeText.Text = info.fireMode
	local showReload = empty and not reloading
	self._reloadPrompt.Visible = showReload
	self._modeChip.Visible = not showReload
	self._modeKey.Visible = info.canToggleMode and not showReload

	-- Magazine bar: Accent progress while reloading, ammo fraction otherwise.
	self._reloadCaption.Visible = reloading
	if reloading then
		self._gaugeFill.BackgroundColor3 = T.Accent
		self._gaugeFill.Size = UDim2.fromScale(math.clamp(info.reloadProgress, 0, 1), 1)
	else
		self._gaugeFill.BackgroundColor3 = ammoColor
		self._gaugeFill.Size = UDim2.fromScale(math.clamp(info.ammo / math.max(info.magSize, 1), 0, 1), 1)
	end

	-- One short pulse when the magazine runs empty.
	if showReload and self._reloadPulse == 0 then
		self._reloadPulse = 1
		if not Motion.reduced() and not Motion.reducedFlashes() then
			self._ammoText.TextTransparency = 0.5
			Motion.tween(self._ammoText, TweenInfo.new(0.3), { TextTransparency = 0 })
		end
	elseif not showReload then
		self._reloadPulse = 0
	end

	self:_highlight(info.weaponName)
	if self._lastWeapon ~= info.weaponName then
		self._lastWeapon = info.weaponName
		local rect = self._cardRect
		if rect and not Motion.reduced() then
			self._card.Position = UDim2.fromOffset(rect.x + 12, rect.y)
			Motion.tween(self._card, UiTheme.Motion.Normal, { Position = UDim2.fromOffset(rect.x, rect.y) })
		end
	end
end

return WeaponPanel
