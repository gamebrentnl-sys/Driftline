--[[
	InventoryHud

	The always-visible part of the loot UI:
	  - consumable bar (keys 4 to 7: Patch, Field kit, Cell, Battery) with counts,
	  - use progress under the crosshair (from the DriftlineUsing / DriftlineUseEndsAt
	    character attributes the server sets),
	  - pickup feed ("+60 Light ammo") and the "Inventory full" toast.

	Pressing a consumable key starts it; pressing it again while one is running cancels.
	Switching weapon or firing cancels on the server.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")

local ItemCatalog = require(ReplicatedStorage.Shared.Loot.ItemCatalog)
local HudStyle = require(script.Parent.Parent.Hud.HudStyle)
local UiTheme = require(game:GetService("ReplicatedStorage").Shared.Ui.UiTheme)
local LootClient = require(script.Parent.LootClient)
local HudRects = require(script.Parent.Parent.Ui.HudRects)
local HudLayout = require(ReplicatedStorage.Shared.Ui.HudLayout)
local Icon = require(script.Parent.Parent.Ui.Icon)
local Plate = require(script.Parent.Parent.Ui.Plate)
local ProgressBar = require(script.Parent.Parent.Ui.ProgressBar)
local Toast = require(script.Parent.Parent.Ui.Toast)

local COLORS = HudStyle.Colors

local InventoryHud = {}

local CONSUMABLES = {
	{ id = "Patch", key = Enum.KeyCode.Four, label = "4", icon = "heal_patch" },
	{ id = "FieldKit", key = Enum.KeyCode.Five, label = "5", icon = "heal_fieldkit" },
	{ id = "Cell", key = Enum.KeyCode.Six, label = "6", icon = "shield_cell" },
	{ id = "Battery", key = Enum.KeyCode.Seven, label = "7", icon = "shield_battery" },
}

local REASONS = {
	InventoryFull = "INVENTORY FULL",
	BetterArmorEquipped = "BETTER ARMOR EQUIPPED",
	BetterBackpackEquipped = "BETTER BACKPACK EQUIPPED",
	Gone = "ITEM GONE",
	Busy = "BUSY",
	NothingToHeal = "ALREADY FULL",
	Missing = "NONE LEFT",
	NotAllowed = "NOT NOW",
}

function InventoryHud.start(player: Player)
	local loot = LootClient.get()
	local gui = HudStyle.screenGui(player, "LootHud", UiTheme.Layer.HudFront, true)

	-- Consumables (keys 4-7), bottom right left of the weapon card. The cell size comes
	-- from HudLayout so the bar always fills exactly the rect the layout reserves.
	local CELL = HudLayout.ConsumableCell
	local bar = HudStyle.frame(gui, {
		Name = "Consumables",
		BackgroundTransparency = 1,
		Visible = false,
	})
	local list = Instance.new("UIListLayout")
	list.FillDirection = Enum.FillDirection.Horizontal
	list.Padding = UDim.new(0, UiTheme.Space.S1)
	list.SortOrder = Enum.SortOrder.LayoutOrder
	list.Parent = bar
	local cells = {}
	for i, entry in CONSUMABLES do
		local def = ItemCatalog.Items[entry.id]
		local cell = Plate.new(bar, {
			style = "Hud",
			name = entry.id,
			size = UDim2.fromOffset(CELL, CELL),
			edge = ItemCatalog.rarityColor(def.Rarity),
		})
		cell.LayoutOrder = i
		-- Key chip top left, icon in the middle, count bottom right: none of them touch.
		local icon = Icon.new(cell, entry.icon, 26, UiTheme.Color.TextPrimary)
		icon.AnchorPoint = Vector2.new(0.5, 0.5)
		icon.Position = UDim2.new(0.5, 2, 0.5, -1)
		icon.ZIndex = 3
		local chip = Plate.new(cell, {
			style = "Chip",
			name = "KeyChip",
			position = UDim2.fromOffset(6, 3),
			size = UDim2.fromOffset(16, 16),
			zIndex = 5,
		})
		local chipLabel =
			HudStyle.text(chip, { Size = UDim2.fromScale(1, 1), Text = entry.label, ZIndex = 6 })
		UiTheme.applyType(chipLabel, "KeyCap")
		chipLabel.TextSize = 13
		local count = HudStyle.text(cell, {
			AnchorPoint = Vector2.new(1, 1),
			Position = UDim2.new(1, -4, 1, 0),
			Size = UDim2.fromOffset(28, 18),
			TextXAlignment = Enum.TextXAlignment.Right,
			Text = "0",
			ZIndex = 5,
		})
		UiTheme.applyType(count, "NumeralS")
		cells[entry.id] = { frame = cell, count = count, icon = icon, chip = chip }
	end

	-- Ordnance (grenades): one plate left of the weapon card. No key is assigned to
	-- grenades yet (G is ping), so it shows the count only.
	local ordnance =
		Plate.new(gui, { style = "Hud", name = "Ordnance", cut = true, size = UDim2.fromOffset(56, 56) })
	ordnance.Visible = false
	local ordnanceIcon = Icon.new(ordnance, "grenade_frag", 32, UiTheme.Color.TextPrimary)
	ordnanceIcon.AnchorPoint = Vector2.new(0.5, 0.5)
	ordnanceIcon.Position = UDim2.fromScale(0.5, 0.5)
	ordnanceIcon.ZIndex = 3
	local ordnanceCount = HudStyle.text(ordnance, {
		AnchorPoint = Vector2.new(1, 1),
		Position = UDim2.new(1, -4, 1, -2),
		Size = UDim2.fromOffset(28, 20),
		TextXAlignment = Enum.TextXAlignment.Right,
		ZIndex = 5,
	})
	UiTheme.applyType(ordnanceCount, "NumeralS")

	-- Use progress under the crosshair (shared use bar, spec 7.9).
	local useBar = ProgressBar.new(gui)
	local wasUsing = false
	local lastFraction = 0

	-- Pickup feed above the weapon tabs, right-aligned (3 lines of 24).
	local feed = HudStyle.frame(gui, {
		Name = "Feed",
		BackgroundTransparency = 1,
	})
	local feedList = Instance.new("UIListLayout")
	feedList.VerticalAlignment = Enum.VerticalAlignment.Bottom
	feedList.HorizontalAlignment = Enum.HorizontalAlignment.Right
	feedList.SortOrder = Enum.SortOrder.LayoutOrder
	feedList.Parent = feed
	local feedOrder = 0

	local function pushFeed(textValue: string, color: Color3)
		feedOrder += 1
		local line = HudStyle.text(feed, {
			LayoutOrder = feedOrder,
			Size = UDim2.new(1, 0, 0, 24),
			TextXAlignment = Enum.TextXAlignment.Right,
			TextColor3 = color,
			Text = string.upper(textValue),
		})
		UiTheme.applyType(line, "Label")
		line.TextStrokeTransparency = 0.35
		task.delay(2.5, function()
			line:Destroy()
		end)
		local lines = feed:GetChildren()
		if #lines > 4 then
			lines[1]:Destroy()
		end
	end

	local function place()
		local consumables, ordnanceRect, feedRect =
			HudRects.get("Consumables"), HudRects.get("Ordnance"), HudRects.get("PickupFeed")
		if consumables then
			HudRects.place(bar, consumables)
		end
		if ordnanceRect then
			HudRects.place(ordnance, ordnanceRect)
		end
		if feedRect then
			HudRects.place(feed, feedRect)
		end
	end

	local function refresh()
		local active = loot:isActive()
		local frags = loot:countOf("Frag")
		HudRects.setState({ hasConsumables = active, hasOrdnance = active and frags > 0 })
		bar.Visible = active and HudRects.get("Consumables") ~= nil
		ordnance.Visible = active and frags > 0 and HudRects.get("Ordnance") ~= nil
		ordnanceCount.Text = tostring(frags)
		for id, cell in cells do
			local count = loot:countOf(id)
			cell.count.Text = tostring(count)
			cell.count.TextColor3 = if count > 0 then COLORS.Text else UiTheme.Color.TextDisabled
			Icon.setColor(
				cell.icon,
				if count > 0 then UiTheme.Color.TextPrimary else UiTheme.Color.TextDisabled
			)
			Icon.setTransparency(cell.icon, if count > 0 then 0 else 0.5)
		end
		place()
	end
	HudRects.Changed:Connect(refresh)
	loot.changed:Connect(refresh)
	refresh()

	loot.feedback:Connect(function(kind, a, b)
		if kind == "Pickup" then
			local def = ItemCatalog.get(a)
			if def and player:GetAttribute("DL_InPractice") then
				return
			end -- the scanner owns the practice receipt
			if a == "Box" then
				pushFeed("+ Box contents", COLORS.Text)
			elseif def then
				local count = if type(b) == "number" and b > 1 then string.format("+%d ", b) else "+"
				pushFeed(count .. def.Name, ItemCatalog.rarityColor(def.Rarity))
			end
		elseif kind == "Rejected" then
			Toast.show(REASONS[a] or "CAN'T DO THAT", "danger")
		end
	end)

	RunService.RenderStepped:Connect(function()
		local id, endsAt = loot:using()
		if id and endsAt and loot:isActive() then
			local def = ItemCatalog.Items[id]
			local total = def.UseTime or 1
			local left = endsAt - Workspace:GetServerTimeNow()
			local kind = if def.Kind == "Heal" or def.Kind == "Shield" then "heal" else "other"
			lastFraction = 1 - left / total
			useBar:set("Using " .. def.Name, kind, lastFraction, left)
			wasUsing = true
		elseif wasUsing then
			wasUsing = false
			-- ended: finished uses just disappear, cancelled ones flash
			if lastFraction < 0.9 then
				useBar:cancel()
			else
				useBar:hide()
			end
		end
	end)

	UserInputService.InputBegan:Connect(function(input, processed)
		if processed or not loot:isActive() or loot.inventoryOpen then
			return
		end
		for _, entry in CONSUMABLES do
			if input.KeyCode == entry.key then
				local using = loot:using()
				if using then
					loot:requestUse(nil)
				elseif loot:countOf(entry.id) > 0 then
					loot:requestUse(entry.id)
				else
					Toast.show(REASONS.Missing, "danger")
				end
				return
			end
		end
	end)
end

return InventoryHud
