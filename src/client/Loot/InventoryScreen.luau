--[[
	InventoryScreen

	Tab (gamepad D-pad down) opens your inventory: the backpack slots on the left, weapons,
	armor and backpack on the right, with Use / Drop / Equip for the selected entry. Click
	based (no dragging). Death boxes use the same screen later (part E).

	While open it frees the mouse (Modal button), sets DL_MenuOpen / DL_InventoryOpen and
	LootClient.inventoryOpen so movement and the gun ignore input.
]]

local GuiService = game:GetService("GuiService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")

local GunplayConfig = require(ReplicatedStorage.Shared.Gunplay.GunplayConfig)
local InventoryMath = require(ReplicatedStorage.Shared.Loot.InventoryMath)
local ItemCatalog = require(ReplicatedStorage.Shared.Loot.ItemCatalog)
local LootConfig = require(ReplicatedStorage.Shared.Loot.LootConfig)
local HudStyle = require(script.Parent.Parent.Hud.HudStyle)
local UiTheme = require(game:GetService("ReplicatedStorage").Shared.Ui.UiTheme)
local MenuKit = require(script.Parent.Parent.Menu.MenuKit)
local LootClient = require(script.Parent.LootClient)

local COLORS = HudStyle.Colors

local InventoryScreen = {}
InventoryScreen.__index = InventoryScreen

type Selection = { kind: string, index: number }? -- "slot" | "weapon" | "armor"

function InventoryScreen.new(player: Player)
	local self = setmetatable({}, InventoryScreen)
	self._player = player
	self._loot = LootClient.get()
	self._selection = nil :: Selection
	self:_build()
	self._boxId = nil :: number?
	self._loot.changed:Connect(function()
		if self._gui.Enabled then
			self:_refresh()
		end
	end)
	-- The box list arrives with LootNear (also right after every BoxTake), twice a second.
	task.spawn(function()
		while true do
			task.wait(0.25)
			if self._gui.Enabled and self._boxId then
				self:_refreshBox()
			end
		end
	end)
	return self
end

function InventoryScreen:_build()
	local gui = HudStyle.screenGui(self._player, "LootInventory", UiTheme.Layer.Overlay + 1, true)
	gui.Enabled = false
	self._gui = gui

	HudStyle.frame(gui, {
		Name = "Backdrop",
		Size = UDim2.fromScale(1, 1),
		BackgroundColor3 = Color3.fromRGB(6, 9, 14),
		BackgroundTransparency = 0.4,
		Active = true,
	})
	local window = HudStyle.frame(gui, {
		Name = "Window",
		BackgroundTransparency = 1,
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromOffset(1000, 600),
	})
	self._sheet = HudStyle.frame(window, {
		Name = "PracticeSheet",
		Position = UDim2.fromOffset(-24, -20),
		Size = UDim2.new(1, 48, 1, 40),
		BackgroundColor3 = Color3.fromRGB(19, 25, 30),
		BackgroundTransparency = 0.06,
		ZIndex = 0,
		Visible = false,
	})
	self._heading = HudStyle.text(window, {
		Size = UDim2.fromOffset(650, 40),
		TextSize = 30,
		Text = "INVENTORY",
		TextXAlignment = Enum.TextXAlignment.Left,
		FontFace = HudStyle.font(Enum.FontWeight.Heavy),
	})
	HudStyle.frame(window, {
		Position = UDim2.fromOffset(0, 40),
		Size = UDim2.fromOffset(34, 3),
		BackgroundColor3 = COLORS.Amber,
	})
	local close = MenuKit.button(window, "Close [Tab]", {
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.new(1, 0, 0, 2),
		Size = UDim2.fromOffset(150, 36),
		Modal = true,
	})
	MenuKit.setButtonAccent(close, COLORS.Red)
	close.Activated:Connect(function()
		self:close()
	end)

	-- Left: backpack slots.
	self._slotHeader = HudStyle.text(window, {
		Position = UDim2.fromOffset(0, 62),
		Size = UDim2.fromOffset(430, 22),
		TextSize = 18,
		TextColor3 = COLORS.TextDim,
		TextXAlignment = Enum.TextXAlignment.Left,
		Text = "BACKPACK",
	})
	local slots = Instance.new("ScrollingFrame")
	slots.BackgroundTransparency = 1
	slots.BorderSizePixel = 0
	slots.Position = UDim2.fromOffset(0, 90)
	slots.Size = UDim2.fromOffset(430, 500)
	slots.CanvasSize = UDim2.fromOffset(0, 0)
	slots.AutomaticCanvasSize = Enum.AutomaticSize.Y
	slots.ScrollBarThickness = 4
	slots.Parent = window
	MenuKit.list(slots, 4)
	self._slots = slots

	-- Right: equipment and actions.
	local right = HudStyle.frame(window, {
		BackgroundTransparency = 1,
		Position = UDim2.fromOffset(470, 62),
		Size = UDim2.fromOffset(530, 530),
	})
	self._right = right
	HudStyle.text(right, {
		Size = UDim2.fromOffset(300, 22),
		TextSize = 18,
		TextColor3 = COLORS.TextDim,
		TextXAlignment = Enum.TextXAlignment.Left,
		Text = "EQUIPMENT",
	})
	self._weaponButtons = {}
	for i = 1, LootConfig.Inventory.WeaponSlots do
		local button = MenuKit.button(right, "", {
			Position = UDim2.fromOffset(0, 28 + (i - 1) * 44),
			Size = UDim2.fromOffset(520, 40),
		})
		button.Activated:Connect(function()
			self:_select("weapon", i)
		end)
		self._weaponButtons[i] = button
	end
	self._armorButton = MenuKit.button(right, "", {
		Position = UDim2.fromOffset(0, 28 + 2 * 44),
		Size = UDim2.fromOffset(520, 40),
	})
	self._armorButton.Activated:Connect(function()
		self:_select("armor", 1)
	end)
	self._bagLabel = HudStyle.text(right, {
		Position = UDim2.fromOffset(0, 28 + 3 * 44 + 4),
		Size = UDim2.fromOffset(520, 24),
		TextSize = 17,
		TextColor3 = COLORS.TextDim,
		TextXAlignment = Enum.TextXAlignment.Left,
		Text = "",
	})

	self._detail = HudStyle.text(right, {
		Position = UDim2.fromOffset(0, 230),
		Size = UDim2.fromOffset(520, 60),
		TextSize = 20,
		TextXAlignment = Enum.TextXAlignment.Left,
		TextYAlignment = Enum.TextYAlignment.Top,
		TextWrapped = true,
		Text = "Select an item.",
	})
	local actions = HudStyle.frame(right, {
		BackgroundTransparency = 1,
		Position = UDim2.fromOffset(0, 300),
		Size = UDim2.fromOffset(520, 40),
	})
	MenuKit.list(actions, 8, true)
	self._useButton = MenuKit.button(actions, "Use", { Size = UDim2.fromOffset(120, 38), LayoutOrder = 1 })
	self._equipButton =
		MenuKit.button(actions, "Equip", { Size = UDim2.fromOffset(120, 38), LayoutOrder = 2 })
	self._dropOneButton =
		MenuKit.button(actions, "Drop 1", { Size = UDim2.fromOffset(120, 38), LayoutOrder = 3 })
	self._dropAllButton =
		MenuKit.button(actions, "Drop all", { Size = UDim2.fromOffset(130, 38), LayoutOrder = 4 })
	self._useButton.Activated:Connect(function()
		self:_act("use")
	end)
	self._equipButton.Activated:Connect(function()
		self:_act("equip")
	end)
	self._dropOneButton.Activated:Connect(function()
		self:_act("drop1")
	end)
	self._dropAllButton.Activated:Connect(function()
		self:_act("dropAll")
	end)
	-- Death box list (shown instead of the help text while a box is open).
	local box = HudStyle.frame(right, {
		Name = "Box",
		BackgroundTransparency = 1,
		Position = UDim2.fromOffset(0, 350),
		Size = UDim2.fromOffset(520, 180),
		Visible = false,
	})
	self._boxPanel = box
	self._boxHeader = HudStyle.text(box, {
		Size = UDim2.fromOffset(300, 22),
		TextSize = 18,
		TextColor3 = COLORS.TextDim,
		TextXAlignment = Enum.TextXAlignment.Left,
		Text = "BOX",
	})
	self._takeAll = MenuKit.button(box, "Take all", {
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.fromScale(1, 0),
		Size = UDim2.fromOffset(130, 30),
	})
	self._takeAll.Activated:Connect(function()
		self:_takeAllFromBox()
	end)
	local boxList = Instance.new("ScrollingFrame")
	boxList.BackgroundTransparency = 1
	boxList.BorderSizePixel = 0
	boxList.Position = UDim2.fromOffset(0, 34)
	boxList.Size = UDim2.fromOffset(520, 146)
	boxList.AutomaticCanvasSize = Enum.AutomaticSize.Y
	boxList.CanvasSize = UDim2.fromOffset(0, 0)
	boxList.ScrollBarThickness = 4
	boxList.Parent = box
	MenuKit.list(boxList, 3)
	self._boxList = boxList
	self._helpText = HudStyle.text(right, {
		Position = UDim2.fromOffset(0, 360),
		Size = UDim2.fromOffset(520, 80),
		TextSize = 15,
		TextColor3 = COLORS.TextDim,
		TextXAlignment = Enum.TextXAlignment.Left,
		TextYAlignment = Enum.TextYAlignment.Top,
		TextWrapped = true,
		Text = "F picks up the item you look at (hold to swap armor). Keys 4-7 use Patch, Field kit, Cell, Battery. 1 and 2 switch weapon, 3 fists.",
	})
end

-- The open death box, if it is still around (it expires or empties).
function InventoryScreen:_openBoxEntry(): any?
	if not self._boxId then
		return nil
	end
	local entry = self._loot:nearEntry(self._boxId)
	if not entry or entry.kind ~= "Box" then
		return nil
	end
	return entry
end

function InventoryScreen:_takeAllFromBox()
	local boxId = self._boxId
	local entry = self:_openBoxEntry()
	if not boxId or not entry then
		return
	end
	self._loot:requestBoxTake(boxId, 0, false) -- entry 0 = take everything that fits
end

function InventoryScreen:_refreshBox()
	local entry = self:_openBoxEntry()
	self._boxPanel.Visible = entry ~= nil
	self._helpText.Visible = entry == nil
	for _, child in self._boxList:GetChildren() do
		if child:IsA("TextButton") then
			child:Destroy()
		end
	end
	if not entry then
		self._boxId = nil
		return
	end
	self._boxHeader.Text = string.upper(tostring(entry.owner or "Fallen")) .. "'S BOX"
	for index, item in entry.entries do
		local def = ItemCatalog.get(item.id)
		if def then
			local label = if item.count > 1 then string.format("%s   x%d", def.Name, item.count) else def.Name
			local row = MenuKit.button(
				self._boxList,
				label,
				{ Size = UDim2.fromOffset(510, 30), LayoutOrder = index }
			)
			MenuKit.setButtonAccent(row, ItemCatalog.rarityColor(def.Rarity))
			row.Activated:Connect(function()
				self._loot:requestBoxTake(self._boxId, index, false)
			end)
		end
	end
end

function InventoryScreen:_select(kind: string, index: number)
	self._selection = { kind = kind, index = index }
	self:_refresh()
end

-- The item behind the current selection (nil if the slot emptied).
function InventoryScreen:_selected(): (string?, number, any)
	local sel = self._selection
	local inv = self._loot:inventory()
	if not sel then
		return nil, 0, nil
	end
	if sel.kind == "slot" then
		local slot = inv.slots[sel.index]
		if slot then
			return slot.id, slot.count, slot
		end
	elseif sel.kind == "weapon" then
		local weapon = inv.weapons[sel.index]
		if weapon then
			return weapon.id, 1, weapon
		end
	elseif sel.kind == "armor" and inv.armorTier > 0 then
		return "Armor" .. inv.armorTier, 1, nil
	end
	return nil, 0, nil
end

function InventoryScreen:_act(action: string)
	local sel = self._selection
	local id, count = self:_selected()
	if not sel or not id then
		return
	end
	if action == "use" then
		self._loot:requestUse(id)
	elseif action == "equip" and sel.kind == "weapon" then
		self._loot:selectSlot(sel.index)
	elseif action == "drop1" or action == "dropAll" then
		local code = if sel.kind == "slot"
			then sel.index
			elseif sel.kind == "weapon" then 100 + sel.index
			else 201
		self._loot:requestDrop(code, if action == "dropAll" then count else 1)
	end
end

function InventoryScreen:_refresh()
	local inv = self._loot:inventory()
	local practice = self._player:GetAttribute("DL_InPractice") == true
	self._sheet.Visible = practice
	self._heading.Text = if practice then "PROVING YARD    /    LOADOUT" else "INVENTORY"
	local capacity = InventoryMath.slotCapacity(inv.backpack)
	self._slotHeader.Text = string.format("BACKPACK  %d / %d", #inv.slots, capacity)

	for _, child in self._slots:GetChildren() do
		if child:IsA("TextButton") or child.Name == "EmptySlot" then
			child:Destroy()
		end
	end
	local sel = self._selection
	for i, slot in inv.slots do
		local def = ItemCatalog.get(slot.id)
		if def then
			local label = if practice
				then string.format(
					"%02d     %s    x%d     /     %s",
					i,
					def.Name,
					slot.count,
					ItemCatalog.Rarities[def.Rarity].Name
				)
				else string.format("%s   x%d", def.Name, slot.count)
			local row = MenuKit.button(self._slots, label, {
				Size = UDim2.fromOffset(420, 34),
				LayoutOrder = i,
			})
			MenuKit.setButtonAccent(row, ItemCatalog.rarityColor(def.Rarity))
			if sel and sel.kind == "slot" and sel.index == i then
				row.BackgroundTransparency = 0.05
			end
			row.Activated:Connect(function()
				self:_select("slot", i)
			end)
		end
	end
	for i = #inv.slots + 1, capacity do
		local empty = HudStyle.frame(self._slots, {
			Size = UDim2.fromOffset(420, 34),
			LayoutOrder = i,
			BackgroundColor3 = COLORS.Empty,
			BackgroundTransparency = 0.5,
		})
		empty.Name = "EmptySlot"
		if practice then
			HudStyle.text(empty, {
				Size = UDim2.new(1, -20, 1, 0),
				Position = UDim2.fromOffset(12, 0),
				Text = string.format("%02d      —", i),
				TextColor3 = COLORS.TextDim,
				TextXAlignment = Enum.TextXAlignment.Left,
				TextSize = 15,
			})
		end
	end

	for i, button in self._weaponButtons do
		local weapon = inv.weapons[i]
		local label = "Weapon " .. i .. ": empty"
		local color = COLORS.Line
		if weapon then
			local config = GunplayConfig.Weapons[weapon.id]
			local ammoType = ItemCatalog.get(weapon.id).AmmoType
			label = string.format(
				"%d  %s   %d / %d  (%s)",
				i,
				config.DisplayName,
				weapon.mag or config.MagSize,
				self._loot:reserveOf(ammoType),
				ammoType
			)
			color = if inv.activeWeapon == i then COLORS.Amber else COLORS.Accent
		end
		MenuKit.setButtonLabel(button, label)
		MenuKit.setButtonAccent(button, color)
	end
	if inv.armorTier > 0 then
		local tier = GunplayConfig.ShieldTiers[inv.armorTier]
		MenuKit.setButtonLabel(
			self._armorButton,
			string.format(
				"%s armor   %d%%",
				string.upper(tier.Name),
				math.floor(inv.armorFraction * 100 + 0.5)
			)
		)
		MenuKit.setButtonAccent(self._armorButton, tier.Color)
	else
		MenuKit.setButtonLabel(self._armorButton, "No armor")
		MenuKit.setButtonAccent(self._armorButton, COLORS.Line)
	end
	self._bagLabel.Text = if inv.backpack > 0
		then string.format("Backpack L%d  (%d slots)", inv.backpack, capacity)
		else string.format("No backpack  (%d slots)", capacity)

	local id, count = self:_selected()
	if id then
		local def = ItemCatalog.Items[id]
		local line = string.format("%s  (%s)", def.Name, ItemCatalog.Rarities[def.Rarity].Name)
		if count > 1 then
			line ..= string.format("   x%d", count)
		end
		if practice and def.UseTime then
			line ..= string.format("    /    %.1f s", def.UseTime)
		end
		self._detail.Text = line
		self._detail.TextColor3 = ItemCatalog.rarityColor(def.Rarity)
	else
		self._detail.Text = "Select an item."
		self._detail.TextColor3 = COLORS.Text
		self._selection = nil
	end
	local kind = if self._selection then self._selection.kind else nil
	self:_refreshBox()
	self._useButton.Visible = id ~= nil and ItemCatalog.Items[id].Usable
	self._equipButton.Visible = kind == "weapon"
	self._dropOneButton.Visible = id ~= nil and count > 1
	self._dropAllButton.Visible = id ~= nil
end

function InventoryScreen:isOpen(): boolean
	return self._gui.Enabled
end

function InventoryScreen:open()
	if self._gui.Enabled or not self._loot:isActive() or self._player:GetAttribute("DL_MenuOpen") == true then
		return
	end
	self._gui.Enabled = true
	self._loot.inventoryOpen = true
	self._player:SetAttribute("DL_MenuOpen", true)
	self._player:SetAttribute("DL_InventoryOpen", true)
	self:_refresh()
	MenuKit.sound("Confirm")
	if GuiService:IsTenFootInterface() or GuiService.SelectedObject ~= nil then
		GuiService.SelectedObject = self._useButton
	end
end

function InventoryScreen:close()
	if not self._gui.Enabled then
		return
	end
	self._gui.Enabled = false
	self._boxId = nil
	self._loot.inventoryOpen = false
	self._player:SetAttribute("DL_MenuOpen", false)
	self._player:SetAttribute("DL_InventoryOpen", false)
	self._player:SetAttribute("DL_MenuClosedAt", os.clock())
	if GuiService.SelectedObject and GuiService.SelectedObject:IsDescendantOf(self._gui) then
		GuiService.SelectedObject = nil
	end
	MenuKit.sound("Back")
end

function InventoryScreen:start()
	UserInputService.InputBegan:Connect(function(input, processed)
		if input.KeyCode == Enum.KeyCode.ButtonB and self._gui.Enabled then
			self:close()
			return
		end
		if processed then
			return
		end
		if input.KeyCode == Enum.KeyCode.Tab or input.KeyCode == Enum.KeyCode.DPadDown then
			if self._gui.Enabled then
				self:close()
			else
				self:open()
			end
		end
	end)
	self._loot.boxRequested:Connect(function(boxId)
		self._boxId = boxId
		if self._gui.Enabled then
			self:_refresh()
		else
			self:open()
		end
	end)
	-- Match over (or loot switched off) while open: close.
	self._loot.changed:Connect(function()
		if self._gui.Enabled and not self._loot:isActive() then
			self:close()
		end
	end)
end

return InventoryScreen
