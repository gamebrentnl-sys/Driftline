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

local COLORS = HudStyle.Colors

local InventoryHud = {}

local CONSUMABLES = {
	{ id = "Patch", key = Enum.KeyCode.Four, label = "4" },
	{ id = "FieldKit", key = Enum.KeyCode.Five, label = "5" },
	{ id = "Cell", key = Enum.KeyCode.Six, label = "6" },
	{ id = "Battery", key = Enum.KeyCode.Seven, label = "7" },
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
	HudStyle.hideDuringPresentation(gui)

	-- Consumable bar, bottom left above the vitals.
	local bar = HudStyle.frame(gui, {
		Name = "Consumables",
		BackgroundTransparency = 1,
		AnchorPoint = Vector2.new(0, 1),
		Position = UDim2.new(0, HudStyle.Margin, 1, -HudStyle.Layout.VitalsBottom - 64),
		Size = UDim2.fromOffset(HudStyle.Layout.VitalsWidth, 40),
		Visible = false,
	})
	local list = Instance.new("UIListLayout")
	list.FillDirection = Enum.FillDirection.Horizontal
	list.Padding = UDim.new(0, 6)
	list.SortOrder = Enum.SortOrder.LayoutOrder
	list.Parent = bar
	local cells = {}
	for i, entry in CONSUMABLES do
		local def = ItemCatalog.Items[entry.id]
		local cell = HudStyle.frame(bar, {
			LayoutOrder = i,
			Size = UDim2.fromOffset(78, 40),
			BackgroundColor3 = COLORS.Panel,
			BackgroundTransparency = 0.38,
		})
		HudStyle.frame(cell, {
			Size = UDim2.new(1, 0, 0, 3),
			BackgroundColor3 = ItemCatalog.rarityColor(def.Rarity),
		})
		HudStyle.text(cell, {
			Position = UDim2.fromOffset(6, 6),
			Size = UDim2.fromOffset(16, 16),
			TextSize = 14,
			TextColor3 = COLORS.Amber,
			Text = entry.label,
		})
		local name = HudStyle.text(cell, {
			Position = UDim2.fromOffset(6, 22),
			Size = UDim2.new(1, -10, 0, 16),
			TextSize = 12,
			TextXAlignment = Enum.TextXAlignment.Left,
			TextColor3 = COLORS.TextDim,
			Text = string.upper(def.Name),
		})
		local count = HudStyle.text(cell, {
			AnchorPoint = Vector2.new(1, 0),
			Position = UDim2.new(1, -6, 0, 4),
			Size = UDim2.fromOffset(40, 20),
			TextSize = 20,
			TextXAlignment = Enum.TextXAlignment.Right,
			Text = "0",
		})
		cells[entry.id] = { frame = cell, count = count, name = name }
	end

	-- Use progress under the crosshair.
	local useBack = HudStyle.frame(gui, {
		Name = "UseBar",
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.new(0.5, 0, 0.5, 96),
		Size = UDim2.fromOffset(180, 5),
		BackgroundColor3 = Color3.new(0, 0, 0),
		BackgroundTransparency = 0.45,
		Visible = false,
	})
	local useFill =
		HudStyle.frame(useBack, { Size = UDim2.fromScale(0, 1), BackgroundColor3 = COLORS.Accent })
	local useLabel = HudStyle.text(useBack, {
		AnchorPoint = Vector2.new(0.5, 1),
		Position = UDim2.new(0.5, 0, 0, -4),
		Size = UDim2.fromOffset(220, 18),
		TextSize = 14,
		Text = "",
	})

	-- Toast (center) and pickup feed (right side).
	local toast = HudStyle.text(gui, {
		Name = "Toast",
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.new(0.5, 0, 0.5, 130),
		Size = UDim2.fromOffset(300, 24),
		TextSize = 20,
		TextColor3 = COLORS.Red,
		Visible = false,
	})
	local toastUntil = 0
	local feed = HudStyle.frame(gui, {
		Name = "Feed",
		BackgroundTransparency = 1,
		AnchorPoint = Vector2.new(1, 1),
		Position = UDim2.new(1, -HudStyle.Margin, 1, -HudStyle.Layout.AbilityBottom - 130),
		Size = UDim2.fromOffset(300, 100),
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
			Size = UDim2.fromOffset(300, 20),
			TextSize = 16,
			TextXAlignment = Enum.TextXAlignment.Right,
			TextColor3 = color,
			Text = textValue,
		})
		task.delay(3, function()
			line:Destroy()
		end)
		local lines = feed:GetChildren()
		if #lines > 6 then
			lines[1]:Destroy()
		end
	end

	local function refresh()
		bar.Visible = loot:isActive()
		for id, cell in cells do
			local count = loot:countOf(id)
			cell.count.Text = tostring(count)
			cell.frame.BackgroundTransparency = if count > 0 then 0.38 else 0.7
			cell.count.TextColor3 = if count > 0 then COLORS.Text else COLORS.TextDim
		end
	end
	loot.changed:Connect(refresh)
	refresh()

	loot.feedback:Connect(function(kind, a, b)
		if kind == "Pickup" then
			local def = ItemCatalog.get(a)
			if a == "Box" then
				pushFeed("+ Box contents", COLORS.Text)
			elseif def then
				local count = if type(b) == "number" and b > 1 then string.format("+%d ", b) else "+"
				pushFeed(count .. def.Name, ItemCatalog.rarityColor(def.Rarity))
			end
		elseif kind == "Rejected" then
			toast.Text = REASONS[a] or "CAN'T DO THAT"
			toast.Visible = true
			toastUntil = os.clock() + 1.6
		end
	end)

	RunService.RenderStepped:Connect(function()
		if toast.Visible and os.clock() > toastUntil then
			toast.Visible = false
		end
		local id, endsAt = loot:using()
		if id and endsAt and loot:isActive() then
			local def = ItemCatalog.Items[id]
			local total = def.UseTime or 1
			local left = endsAt - Workspace:GetServerTimeNow()
			useBack.Visible = true
			useFill.Size = UDim2.fromScale(math.clamp(1 - left / total, 0, 1), 1)
			useLabel.Text = "USING " .. string.upper(def.Name)
		else
			useBack.Visible = false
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
					toast.Text = REASONS.Missing
					toast.Visible = true
					toastUntil = os.clock() + 1.2
				end
				return
			end
		end
	end)
end

return InventoryHud
