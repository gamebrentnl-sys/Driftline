--[[
	TabBar

	The lobby's top bar (spec 11, 6.5): Driftline mark, tabs PLAY / LEGENDS / ARSENAL, and the
	SQUAD and SETTINGS icon buttons at the right end. Positions come from LobbyLayout.

	  local bar = TabBar.new(parent, { onTab = fn(name), onSquad = fn(), onSettings = fn() })
	  bar:layout(layout)         -- LobbyLayout.solve(...) result
	  bar:setActive("PLAY")
	  bar:setSquadCount(2, 3)
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Brand = require(ReplicatedStorage.Shared.Brand.Brand)
local UiKit = require(script.Parent.Parent.Frontend.UiKit)
local LobbyStyle = require(script.Parent.LobbyStyle)

local Color = LobbyStyle.Color
local Type = LobbyStyle.Type

local TabBar = {}
TabBar.__index = TabBar

TabBar.Tabs = { "PLAY", "LEGENDS", "ARSENAL" }

-- Draws a small people icon (head + shoulders) inside a holder.
local function peopleIcon(parent: Instance, color: Color3)
	local head = Brand.frame(parent, "Head", {
		BackgroundColor3 = color,
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.fromScale(0.5, 0),
		Size = UDim2.fromOffset(10, 10),
	})
	local headCorner = Instance.new("UICorner")
	headCorner.CornerRadius = UDim.new(1, 0)
	headCorner.Parent = head
	local body = Brand.frame(parent, "Body", {
		BackgroundColor3 = color,
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.new(0.5, 0, 0, 13),
		Size = UDim2.fromOffset(20, 10),
	})
	local bodyCorner = Instance.new("UICorner")
	bodyCorner.CornerRadius = UDim.new(0.5, 0)
	bodyCorner.Parent = body
end

-- Draws a gear: a ring with eight teeth.
local function gearIcon(parent: Instance, color: Color3)
	local ring = Brand.frame(parent, "Ring", {
		BackgroundTransparency = 1,
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromOffset(14, 14),
	})
	local stroke = Brand.stroke(ring, color, 0, 3)
	stroke.Thickness = 3
	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(1, 0)
	corner.Parent = ring
	for i = 0, 3 do
		local tooth = Brand.frame(parent, "Tooth", {
			BackgroundColor3 = color,
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromScale(0.5, 0.5),
			Size = UDim2.fromOffset(4, 24),
			Rotation = i * 45,
		})
		tooth.ZIndex = 1
	end
end

local function iconButton(
	parent: Instance,
	name: string,
	label: string,
	icon: (Instance, Color3) -> ()
): (TextButton, TextLabel, Frame)
	local button = Instance.new("TextButton")
	button.Name = name
	button.AutoButtonColor = false
	button.Text = ""
	button.BackgroundColor3 = Color.Plate
	button.BackgroundTransparency = 0.35
	button.BorderSizePixel = 0
	button.Parent = parent
	Brand.stroke(button, Color.Stroke, 0.4, 1)
	local holder = Brand.frame(button, "Icon", {
		BackgroundTransparency = 1,
		AnchorPoint = Vector2.new(0, 0.5),
		Position = UDim2.new(0, 14, 0.5, 0),
		Size = UDim2.fromOffset(26, 26),
	})
	icon(holder, Color.TextPrimary)
	local text = Brand.text(button, "Label", label, LobbyStyle.Font.Label, Type.Label, Color.TextPrimary, {
		Position = UDim2.fromOffset(48, 0),
		Size = UDim2.new(1, -52, 1, 0),
	})
	button.MouseEnter:Connect(function()
		button.BackgroundTransparency = 0.1
		UiKit.sound("Hover")
	end)
	button.MouseLeave:Connect(function()
		button.BackgroundTransparency = 0.35
	end)
	return button, text, holder
end

function TabBar.new(
	parent: Instance,
	handlers: { onTab: (string) -> (), onSquad: () -> (), onSettings: () -> () }
)
	local self = setmetatable({}, TabBar)
	self._handlers = handlers
	self._active = "PLAY"
	self._squadText = "SQUAD"

	local frame = Brand.frame(parent, "TabBar", { BackgroundTransparency = 1 })
	self.frame = frame
	-- The mark (full and narrow screens).
	self._logo = Brand.frame(frame, "Logo", { BackgroundTransparency = 1 })
	local logo = Brand.logo(self._logo, 30, false)
	logo.AnchorPoint = Vector2.new(0, 0.5)
	logo.Position = UDim2.fromScale(0, 0.5)
	self._word = logo:FindFirstChild("Wordmark")
	local rail = Brand.frame(frame, "Navigation", {
		BackgroundColor3 = Color.Ink,
		BackgroundTransparency = 0.18,
		Size = UDim2.new(1, 32, 1, 0),
		Position = UDim2.fromOffset(-16, 0),
		ZIndex = 0,
	})
	Brand.frame(rail, "Seam", {
		BackgroundColor3 = Color.TextPrimary,
		BackgroundTransparency = 0.78,
		Size = UDim2.new(1, 0, 0, 1),
		Position = UDim2.new(0, 0, 1, -1),
		ZIndex = 0,
	})

	-- Tabs live in a clipped area so a very narrow bar can scroll them.
	local area = Instance.new("ScrollingFrame")
	area.Name = "Tabs"
	area.BackgroundTransparency = 1
	area.BorderSizePixel = 0
	area.ScrollBarThickness = 0
	area.ScrollingDirection = Enum.ScrollingDirection.X
	area.CanvasSize = UDim2.new()
	area.AutomaticCanvasSize = Enum.AutomaticSize.X
	area.ClipsDescendants = true
	area.Parent = frame
	self._area = area
	self._tabs = {} :: { [string]: { button: TextButton, label: TextLabel, underline: Frame } }
	for index, name in TabBar.Tabs do
		local button = Instance.new("TextButton")
		button.Name = name
		button.AutoButtonColor = false
		button.Text = ""
		button.BorderSizePixel = 0
		button.BackgroundColor3 = Color.Plate
		button.BackgroundTransparency = 0.35
		button.LayoutOrder = index
		button.Parent = area
		local label =
			Brand.text(button, "Label", name, LobbyStyle.Font.Label, Type.Title, Color.TextSecondary, {
				Size = UDim2.fromScale(1, 1),
				TextXAlignment = Enum.TextXAlignment.Center,
			})
		local underline = Brand.frame(button, "Underline", {
			BackgroundColor3 = Color.White,
			AnchorPoint = Vector2.new(0, 1),
			Position = UDim2.fromScale(0, 1),
			Size = UDim2.new(1, 0, 0, 4),
			Visible = false,
		})
		button.MouseEnter:Connect(function()
			if self._active ~= name then
				label.TextColor3 = Color.TextPrimary
				UiKit.sound("Hover")
			end
		end)
		button.MouseLeave:Connect(function()
			if self._active ~= name then
				label.TextColor3 = Color.TextSecondary
			end
		end)
		button.Activated:Connect(function()
			handlers.onTab(name)
		end)
		self._tabs[name] = { button = button, label = label, underline = underline }
		-- A slanted separator after every tab but the last.
		if index < #TabBar.Tabs then
			local slash = Brand.frame(button, "Slash", {
				BackgroundColor3 = Color.Stroke,
				AnchorPoint = Vector2.new(0.5, 0.5),
				Position = UDim2.fromScale(1, 0.5),
				Size = UDim2.new(0, 2, 0.6, 0),
				Rotation = 20,
			})
			slash.ZIndex = 2
		end
	end

	self._squad, self._squadLabel, self._squadIcon = iconButton(frame, "Squad", "SQUAD", peopleIcon)
	self._squad.Activated:Connect(handlers.onSquad)
	self._settings, self._settingsLabel, self._settingsIcon =
		iconButton(frame, "Settings", "SETTINGS", gearIcon)
	self._settings.Activated:Connect(handlers.onSettings)
	self:setActive("PLAY")
	return self
end

function TabBar:layout(layout: any)
	local bar = layout.tabBar
	LobbyStyle.place(self.frame, bar)
	local function local_(rect: any)
		return { x = rect.x - bar.x, y = rect.y - bar.y, w = rect.w, h = rect.h }
	end
	local compactIcons = layout.mode ~= "full"
	LobbyStyle.place(self._logo, local_(layout.logo))
	self._logo.Visible = layout.logo.w > 0
	if self._word then
		self._word.Visible = layout.mode == "full"
	end
	LobbyStyle.place(self._area, local_(layout.tabsArea))
	local tabWidth = layout.tabs[1].w
	for index, name in TabBar.Tabs do
		local tab = self._tabs[name]
		tab.button.Position = UDim2.fromOffset((index - 1) * tabWidth, 0)
		tab.button.Size = UDim2.fromOffset(tabWidth, layout.tabBar.h)
		tab.label.TextSize = if layout.mode == "full"
			then Type.Title
			elseif layout.mode == "narrow" then 24
			else 20
	end
	self._area.ScrollingEnabled = layout.tabsScroll
	LobbyStyle.place(self._squad, local_(layout.squad))
	LobbyStyle.place(self._settings, local_(layout.settings))
	self._squadLabel.Visible = not compactIcons
	self._settingsLabel.Visible = not compactIcons
	-- With the label gone the icon centres.
	for _, icon in { self._squadIcon, self._settingsIcon } do
		icon.AnchorPoint = Vector2.new(if compactIcons then 0.5 else 0, 0.5)
		icon.Position = if compactIcons then UDim2.fromScale(0.5, 0.5) else UDim2.new(0, 14, 0.5, 0)
	end
end

function TabBar:setActive(name: string)
	self._active = name
	for tabName, tab in self._tabs do
		local on = tabName == name
		tab.underline.Visible = on
		tab.label.TextColor3 = if on then Color.Ink else Color.TextSecondary
		tab.button.BackgroundColor3 = if on then Color.Accent else Color.Plate
		tab.button.BackgroundTransparency = if on then 0 else 0.78
	end
end

function TabBar:setSquadCount(count: number, size: number)
	local text = string.format("SQUAD %d/%d", count, size)
	if text ~= self._squadText then
		self._squadText = text
		self._squadLabel.Text = text
	end
end

return TabBar
