--[[
	WeaponPanel

	Bottom right: weapon slots (1 / 2 / 3), the magazine count (large) with the
	reserve next to it, the weapon name, the fire mode chip with its toggle key,
	and a magazine gauge. Low ammo turns amber, empty turns red. Fed each frame
	by GunplayHud with the same info table the gunplay controller sends.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")

local GunplayConfig = require(ReplicatedStorage.Shared.Gunplay.GunplayConfig)
local HudStyle = require(script.Parent.HudStyle)

local COLORS = HudStyle.Colors
local LAYOUT = HudStyle.Layout

local frame = HudStyle.frame
local text = HudStyle.text

local WeaponPanel = {}
WeaponPanel.__index = WeaponPanel

function WeaponPanel.new(gui: Instance)
	local self = setmetatable({}, WeaponPanel)
	self._lastWeapon = ""
	local panel = HudStyle.panel(gui, {
		Name = "Weapon",
		AnchorPoint = Vector2.new(1, 1),
		Position = UDim2.new(1, -HudStyle.Margin, 1, -LAYOUT.AbilityBottom),
		Size = UDim2.fromOffset(300, 84),
	})
	self._panel = panel
	frame(panel, { Size = UDim2.new(0, 3, 1, 0), BackgroundColor3 = COLORS.Amber })
	self._ammoText = text(panel, {
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.new(1, -62, 0, -2),
		Size = UDim2.fromOffset(120, 56),
		TextSize = 54,
		TextXAlignment = Enum.TextXAlignment.Right,
		Text = "0",
	})
	self._reserveText = text(panel, {
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.new(1, -14, 0, 20),
		Size = UDim2.fromOffset(46, 26),
		TextSize = 22,
		FontFace = HudStyle.font(Enum.FontWeight.SemiBold),
		TextColor3 = COLORS.TextDim,
		TextXAlignment = Enum.TextXAlignment.Left,
		Text = "/ ∞",
	})
	self._weaponText = text(panel, {
		Position = UDim2.fromOffset(14, 10),
		Size = UDim2.fromOffset(150, 22),
		TextSize = 19,
		TextXAlignment = Enum.TextXAlignment.Left,
		Text = "",
	})
	-- Fire mode chip.
	local mode = frame(panel, {
		Position = UDim2.fromOffset(14, 36),
		Size = UDim2.fromOffset(0, 18),
		AutomaticSize = Enum.AutomaticSize.X,
		BackgroundColor3 = COLORS.PanelLight,
		BackgroundTransparency = 0.1,
	})
	local modePadding = Instance.new("UIPadding")
	modePadding.PaddingLeft = UDim.new(0, 6)
	modePadding.PaddingRight = UDim.new(0, 6)
	modePadding.Parent = mode
	self._modeText = text(mode, {
		Size = UDim2.fromOffset(0, 18),
		AutomaticSize = Enum.AutomaticSize.X,
		TextSize = 13,
		FontFace = HudStyle.font(Enum.FontWeight.SemiBold),
		TextColor3 = COLORS.Accent,
		Text = "",
	})
	-- Magazine gauge along the bottom edge.
	local gauge = frame(panel, {
		Position = UDim2.new(0, 14, 1, -14),
		Size = UDim2.new(1, -28, 0, 4),
		BackgroundColor3 = COLORS.Empty,
		BackgroundTransparency = 0.2,
	})
	self._gaugeFill = frame(gauge, { Size = UDim2.fromScale(1, 1), BackgroundColor3 = COLORS.Text })

	-- Weapon slots above the panel (1 / 2 / 3).
	local slots = frame(gui, {
		Name = "WeaponSlots",
		BackgroundTransparency = 1,
		AnchorPoint = Vector2.new(1, 1),
		Position = UDim2.new(1, -HudStyle.Margin, 1, -LAYOUT.AbilityBottom - 90),
		Size = UDim2.fromOffset(300, 22),
	})
	local list = Instance.new("UIListLayout")
	list.FillDirection = Enum.FillDirection.Horizontal
	list.HorizontalAlignment = Enum.HorizontalAlignment.Right
	list.SortOrder = Enum.SortOrder.LayoutOrder
	list.Padding = UDim.new(0, 4)
	list.Parent = slots
	self._slots = {}
	for i, weaponId in GunplayConfig.Loadout do
		local weapon = GunplayConfig.Weapons and GunplayConfig.Weapons[weaponId]
		local name = if weapon and weapon.DisplayName then weapon.DisplayName else string.upper(weaponId)
		local slot = frame(slots, {
			Name = weaponId,
			LayoutOrder = i,
			Size = UDim2.fromOffset(0, 22),
			AutomaticSize = Enum.AutomaticSize.X,
			BackgroundColor3 = COLORS.Panel,
			BackgroundTransparency = 0.5,
		})
		local padding = Instance.new("UIPadding")
		padding.PaddingLeft = UDim.new(0, 8)
		padding.PaddingRight = UDim.new(0, 8)
		padding.Parent = slot
		local label = text(slot, {
			Size = UDim2.fromOffset(0, 22),
			AutomaticSize = Enum.AutomaticSize.X,
			TextSize = 13,
			FontFace = HudStyle.font(Enum.FontWeight.SemiBold),
			Text = string.format("%d  %s", i, name),
		})
		local underline = frame(slot, {
			AnchorPoint = Vector2.new(0, 1),
			Position = UDim2.new(0, -8, 1, 0),
			Size = UDim2.new(1, 16, 0, 2),
			BackgroundColor3 = COLORS.Amber,
			Visible = false,
		})
		self._slots[i] = { name = name, label = label, underline = underline, frame = slot }
	end
	return self
end

-- Fists: no magazine, nothing selected except slot 3.
function WeaponPanel:setUnarmed(slotNames: { string }?)
	self._ammoText.Text = "-"
	self._ammoText.TextColor3 = COLORS.TextDim
	self._reserveText.Text = ""
	self._gaugeFill.Size = UDim2.fromScale(0, 1)
	self._weaponText.Text = "FISTS"
	self._modeText.Text = ""
	for i, slot in self._slots do
		if slotNames and slotNames[i] then
			slot.name = slotNames[i]
			slot.label.Text = string.format("%d  %s", i, slotNames[i])
		end
		local active = i == 3
		slot.underline.Visible = active
		slot.label.TextColor3 = if active then COLORS.Text else COLORS.TextDim
		slot.frame.BackgroundTransparency = if active then 0.3 else 0.6
	end
	self._lastWeapon = "FISTS"
end

function WeaponPanel:update(info)
	if info.slotNames then
		for i, slot in self._slots do
			local name = info.slotNames[i]
			if name and slot.name ~= name then
				slot.name = name
				slot.label.Text = string.format("%d  %s", i, name)
			end
		end
	end
	self._reserveText.Text = if info.reserve then "/ " .. tostring(info.reserve) else "/ ∞"
	local lowAmmo = info.ammo <= math.ceil(info.magSize * 0.25)
	local ammoColor = if info.ammo == 0 then COLORS.Red elseif lowAmmo then COLORS.Amber else COLORS.Text
	self._ammoText.Text = tostring(info.ammo)
	self._ammoText.TextColor3 = ammoColor
	self._gaugeFill.Size = UDim2.fromScale(math.clamp(info.ammo / math.max(info.magSize, 1), 0, 1), 1)
	self._gaugeFill.BackgroundColor3 = ammoColor
	self._weaponText.Text = info.weaponName
	self._modeText.Text = info.fireMode .. (if info.canToggleMode then "   [B]" else "")
	for _, slot in self._slots do
		local active = slot.name == info.weaponName
		slot.underline.Visible = active
		slot.label.TextColor3 = if active then COLORS.Text else COLORS.TextDim
		slot.frame.BackgroundTransparency = if active then 0.3 else 0.6
	end
	if self._lastWeapon ~= info.weaponName then
		self._lastWeapon = info.weaponName
		self._panel.Position = UDim2.new(1, -HudStyle.Margin + 12, 1, -LAYOUT.AbilityBottom)
		TweenService:Create(self._panel, TweenInfo.new(0.25, Enum.EasingStyle.Quart), {
			Position = UDim2.new(1, -HudStyle.Margin, 1, -LAYOUT.AbilityBottom),
		}):Play()
	end
end

return WeaponPanel
