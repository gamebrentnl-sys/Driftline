--[[
	Menu

	The in-game menu: LEGENDS (character select and ability overview), ARSENAL
	(weapon stats and slots) and SETTINGS (interface, camera, accessibility,
	plus graphics and audio when those systems offer them).

	  L            open / close on LEGENDS (as before)
	  P            open / close on SETTINGS
	  Gamepad      D-pad up opens LEGENDS (as before), Select opens SETTINGS,
	               B closes; the menu works with Roblox's gamepad UI navigation

	Every button does something real: picking a legend uses the existing
	server request, settings write the DL_* player attributes the game reads.
	When the frontend's 3D stage module (Frontend/Stage) exists, browsing a
	legend or inspecting a weapon also shows it on that stage.

	One shared instance: Menu.get().
]]

local GuiService = game:GetService("GuiService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")

local AbilityShared = ReplicatedStorage.Shared.Abilities
local AbilityConfig = require(AbilityShared.AbilityConfig)
local AbilityRemotes = require(AbilityShared.AbilityRemotes)
local Classes = require(AbilityShared.Classes)
local Legends = require(AbilityShared.Legends)
local GunplayConfig = require(ReplicatedStorage.Shared.Gunplay.GunplayConfig)

local HudStyle = require(script.Parent.Parent.Hud.HudStyle)
local UiTheme = require(game:GetService("ReplicatedStorage").Shared.Ui.UiTheme)
local Icons = require(script.Parent.Parent.Hud.Icons)
local MenuKit = require(script.Parent.MenuKit)
local Settings = require(script.Parent.Settings)

local COLORS = HudStyle.Colors

-- Hero identity data from the characters system (optional): callsign, role,
-- UI accent colour. Only heroes that exist in Legends are ever listed.
local heroVisuals = nil
do
	local folder = ReplicatedStorage.Shared:FindFirstChild("Characters")
	local module = folder and folder:FindFirstChild("HeroVisuals")
	if module and module:IsA("ModuleScript") then
		local ok, result = pcall(require, module)
		if ok and type(result) == "table" and type(result.byId) == "table" then
			heroVisuals = result
		end
	end
end

local function heroInfo(id: string): any
	local hero = heroVisuals and heroVisuals.byId[id]
	if hero and hero.playable ~= false then
		return hero
	end
	return nil
end

local function accentOf(legend: any): Color3
	local hero = heroInfo(legend.id)
	return if hero and typeof(hero.uiAccent) == "Color3" then hero.uiAccent else legend.color
end
local WIDTH = 1120
local HEIGHT = 640
local TABS = { "Legends", "Arsenal", "Settings" }

local Menu = {}
Menu.__index = Menu

local instance = nil

-- The frontend thread's 3D stage, if present (optional).
local function stage(): any
	local frontend = script.Parent.Parent:FindFirstChild("Frontend")
	local module = frontend and frontend:FindFirstChild("Stage")
	if module and module:IsA("ModuleScript") then
		local ok, result = pcall(require, module)
		if ok and type(result) == "table" then
			return result
		end
	end
	return nil
end

local function stageCall(method: string, ...)
	local s = stage()
	if s and type(s[method]) == "function" then
		pcall(s[method], ...)
	end
end

function Menu.get(): any
	if not instance then
		instance = Menu.new(Players.LocalPlayer)
	end
	return instance
end

function Menu.new(player: Player)
	local self = setmetatable({}, Menu)
	self._player = player
	self._tab = "Legends"
	self._pages = {}
	self._tabButtons = {}
	self._browsedLegend = nil :: string?
	self._browsedWeapon = nil :: string?
	self:_build()
	return self
end

function Menu:_build()
	local gui = HudStyle.screenGui(self._player, "DriftlineMenu", UiTheme.Layer.Overlay, true)
	gui.Enabled = false
	self._gui = gui

	local backdrop = HudStyle.frame(gui, {
		Name = "Backdrop",
		Size = UDim2.fromScale(1, 1),
		BackgroundColor3 = Color3.fromRGB(6, 9, 14),
		BackgroundTransparency = 0.35,
		-- Active: clicks on the backdrop count as UI input, so they don't fire the gun.
		Active = true,
	})
	local shade = Instance.new("UIGradient")
	shade.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.1),
		NumberSequenceKeypoint.new(0.6, 0.5),
		NumberSequenceKeypoint.new(1, 0.8),
	})
	shade.Parent = backdrop

	local window = HudStyle.frame(gui, {
		Name = "Window",
		BackgroundTransparency = 1,
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromOffset(WIDTH, HEIGHT),
	})
	self._window = window

	-- Header: game mark + tabs.
	HudStyle.text(window, {
		Size = UDim2.fromOffset(220, 40),
		TextSize = 30,
		Text = "DRIFTLINE",
		TextXAlignment = Enum.TextXAlignment.Left,
		FontFace = HudStyle.font(Enum.FontWeight.Heavy),
	})
	HudStyle.frame(window, {
		Position = UDim2.fromOffset(0, 40),
		Size = UDim2.fromOffset(34, 3),
		BackgroundColor3 = COLORS.Amber,
	})
	local tabs = HudStyle.frame(window, {
		Name = "Tabs",
		BackgroundTransparency = 1,
		Position = UDim2.fromOffset(240, 2),
		Size = UDim2.fromOffset(600, 38),
	})
	MenuKit.list(tabs, 6, true)
	for i, name in TABS do
		local button = MenuKit.button(tabs, name, { LayoutOrder = i, Size = UDim2.fromOffset(150, 36) })
		button.Activated:Connect(function()
			self:open(name)
		end)
		self._tabButtons[name] = button
	end
	local close = MenuKit.button(window, "Close", {
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.new(1, 0, 0, 2),
		Size = UDim2.fromOffset(130, 36),
		-- Modal frees the mouse from first-person lock while the menu is open.
		Modal = true,
	})
	MenuKit.setButtonAccent(close, COLORS.Red)
	close.Activated:Connect(function()
		self:close()
	end)

	local content = HudStyle.frame(window, {
		Name = "Content",
		BackgroundTransparency = 1,
		Position = UDim2.fromOffset(0, 58),
		Size = UDim2.new(1, 0, 1, -58),
	})
	self._content = content
	self._pages.Legends = self:_buildLegends(content)
	self._pages.Arsenal = self:_buildArsenal(content)
	self._pages.Settings = self:_buildSettings(content)

	self._player:GetAttributeChangedSignal(AbilityConfig.Attr.Legend):Connect(function()
		self:_refreshLegends()
	end)
end

-- ─── Shared pieces ──────────────────────────────────────────────────────────

local function sidePanel(parent: Instance): ScrollingFrame
	local list = Instance.new("ScrollingFrame")
	list.Name = "List"
	list.BackgroundColor3 = COLORS.Panel
	list.BackgroundTransparency = 0.3
	list.BorderSizePixel = 0
	list.Size = UDim2.new(0, 280, 1, 0)
	list.CanvasSize = UDim2.new()
	list.AutomaticCanvasSize = Enum.AutomaticSize.Y
	list.ScrollBarThickness = 3
	list.ScrollBarImageColor3 = COLORS.Line
	list.Parent = parent
	MenuKit.padding(list, 10)
	MenuKit.list(list, 6)
	return list
end

local function detailPanel(parent: Instance): Frame
	return HudStyle.panel(parent, {
		Name = "Detail",
		Position = UDim2.fromOffset(296, 0),
		Size = UDim2.new(1, -296, 1, 0),
	})
end

-- ─── Legends ────────────────────────────────────────────────────────────────

function Menu:_buildLegends(parent: Instance): Frame
	local page =
		HudStyle.frame(parent, { Name = "Legends", BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1) })
	local list = sidePanel(page)
	self._legendButtons = {}
	for index, id in Legends.order do
		local legend = Legends.byId[id]
		local class = Classes[legend.class]
		local button = MenuKit.button(list, legend.displayName, {
			LayoutOrder = index,
			Size = UDim2.new(1, 0, 0, 52),
		})
		MenuKit.setButtonAccent(button, accentOf(legend))
		local hero = heroInfo(id)
		HudStyle.text(button, {
			Position = UDim2.fromOffset(16, 28),
			Size = UDim2.new(1, -24, 0, 16),
			TextSize = 12,
			FontFace = HudStyle.font(Enum.FontWeight.SemiBold),
			TextColor3 = COLORS.TextDim,
			Text = if hero
				then string.upper(string.format("%s  ·  %s", hero.role, class.displayName))
				else string.upper(class.displayName),
			TextXAlignment = Enum.TextXAlignment.Left,
		})
		local label = button:FindFirstChild("Label") :: TextLabel
		label.Size = UDim2.new(1, -24, 0, 30)
		label.TextSize = 20
		button.Activated:Connect(function()
			self:_browseLegend(id)
		end)
		button.SelectionGained:Connect(function()
			self:_browseLegend(id)
		end)
		self._legendButtons[id] = button
	end

	local detail = detailPanel(page)
	MenuKit.padding(detail, 22, 18)
	self._legendDetail = detail

	if RunService:IsStudio() then
		-- Test tools (the server only honours them in Studio).
		local remotes = AbilityRemotes.get()
		local tools = HudStyle.frame(list, {
			Name = "StudioTools",
			BackgroundTransparency = 1,
			Size = UDim2.fromScale(1, 0),
			AutomaticSize = Enum.AutomaticSize.Y,
			LayoutOrder = 100,
		})
		MenuKit.list(tools, 6)
		HudStyle.text(tools, {
			Size = UDim2.new(1, 0, 0, 24),
			TextSize = 12,
			Text = "STUDIO TEST TOOLS",
			TextColor3 = COLORS.TextDim,
			TextXAlignment = Enum.TextXAlignment.Left,
			LayoutOrder = 0,
		})
		local accel = MenuKit.button(
			tools,
			string.format("Ult accelerant +%d%%", AbilityConfig.UltAccelerantAmount * 100),
			{ LayoutOrder = 1, Size = UDim2.new(1, 0, 0, 34) }
		)
		accel.Activated:Connect(function()
			remotes.Debug:FireServer("UltAccelerant")
		end)
		local reset =
			MenuKit.button(tools, "Reset cooldowns", { LayoutOrder = 2, Size = UDim2.new(1, 0, 0, 34) })
		reset.Activated:Connect(function()
			remotes.Debug:FireServer("ResetCooldowns")
		end)
	end
	return page
end

local function abilityRow(
	parent: Instance,
	order: number,
	iconId: string,
	tag: string,
	name: string,
	stats: string,
	description: string,
	color: Color3
)
	local row = HudStyle.frame(parent, {
		Name = name,
		BackgroundColor3 = COLORS.Panel,
		BackgroundTransparency = 0.45,
		Size = UDim2.new(1, 0, 0, 76),
		LayoutOrder = order,
	})
	local iconBox = HudStyle.frame(row, {
		Position = UDim2.fromOffset(10, 10),
		Size = UDim2.fromOffset(56, 56),
		BackgroundColor3 = COLORS.Empty,
		BackgroundTransparency = 0.2,
	})
	local stroke = Instance.new("UIStroke")
	stroke.Color = color
	stroke.Thickness = 1.5
	stroke.Parent = iconBox
	local icon = Icons.draw(iconBox, iconId, 36, COLORS.Text)
	icon.Position = UDim2.fromOffset(10, 10)
	HudStyle.text(row, {
		Position = UDim2.fromOffset(80, 8),
		Size = UDim2.new(1, -90, 0, 22),
		TextSize = 17,
		RichText = true,
		Text = string.format(
			'<font color="#%s">%s</font>   %s   <font size="13" color="#96A2B4">%s</font>',
			color:ToHex(),
			string.upper(tag),
			string.upper(name),
			stats
		),
		TextXAlignment = Enum.TextXAlignment.Left,
	})
	HudStyle.text(row, {
		Position = UDim2.fromOffset(80, 32),
		Size = UDim2.new(1, -90, 0, 38),
		TextSize = 13,
		FontFace = HudStyle.font(Enum.FontWeight.Regular),
		TextColor3 = COLORS.TextDim,
		TextWrapped = true,
		TextXAlignment = Enum.TextXAlignment.Left,
		TextYAlignment = Enum.TextYAlignment.Top,
		Text = description,
	})
end

function Menu:_browseLegend(id: string)
	if self._browsedLegend == id and self._legendDetail:FindFirstChild("Body") then
		return
	end
	self._browsedLegend = id
	stageCall("show", "Legend", { legendId = id })
	local detail = self._legendDetail
	local old = detail:FindFirstChild("Body")
	if old then
		old:Destroy()
	end
	local legend = Legends.byId[id]
	local class = Classes[legend.class]
	local body =
		HudStyle.frame(detail, { Name = "Body", BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1) })
	MenuKit.list(body, 8)

	local title =
		HudStyle.frame(body, { BackgroundTransparency = 1, Size = UDim2.new(1, 0, 0, 72), LayoutOrder = 1 })
	HudStyle.text(title, {
		Size = UDim2.new(1, 0, 0, 46),
		TextSize = 44,
		FontFace = HudStyle.font(Enum.FontWeight.Heavy),
		Text = string.upper(legend.displayName),
		TextXAlignment = Enum.TextXAlignment.Left,
	})
	HudStyle.text(title, {
		Position = UDim2.fromOffset(0, 48),
		Size = UDim2.new(1, 0, 0, 20),
		TextSize = 15,
		RichText = true,
		FontFace = HudStyle.font(Enum.FontWeight.SemiBold),
		Text = string.format(
			'<font color="#%s">%s</font>   <font color="#96A2B4">%s%s  ·  %s</font>',
			accentOf(legend):ToHex(),
			string.upper(class.displayName),
			if heroInfo(id) then "“" .. heroInfo(id).callsign .. "”  ·  " else "",
			class.role,
			legend.tagline
		),
		TextXAlignment = Enum.TextXAlignment.Left,
		TextTruncate = Enum.TextTruncate.AtEnd,
	})

	local tactical = legend.tactical
	local charges = tactical.charges or 1
	abilityRow(
		body,
		2,
		legend.passive.id,
		"Passive",
		legend.passive.name,
		"",
		legend.passive.description,
		legend.color
	)
	abilityRow(
		body,
		3,
		tactical.id,
		"Tactical  Q",
		tactical.name,
		string.format(
			"%ds%s",
			tactical.cooldown or 0,
			if charges > 1 then string.format("  ·  %d charges", charges) else ""
		),
		tactical.description,
		legend.color
	)
	abilityRow(
		body,
		4,
		legend.ultimate.id,
		"Ultimate  Z",
		legend.ultimate.name,
		string.format("%ds charge", legend.ultimate.chargeTime or 0),
		legend.ultimate.description,
		legend.color
	)

	local perks = {}
	for _, perk in class.perks do
		local later = if perk.implemented then "" else ' <font color="#6E7684">(coming later)</font>'
		table.insert(perks, string.format("<b>%s</b>%s: %s", perk.name, later, perk.description))
	end
	HudStyle.text(body, {
		Size = UDim2.fromScale(1, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		LayoutOrder = 5,
		TextSize = 13,
		RichText = true,
		TextWrapped = true,
		FontFace = HudStyle.font(Enum.FontWeight.Regular),
		TextColor3 = COLORS.TextDim,
		TextXAlignment = Enum.TextXAlignment.Left,
		Text = string.upper(class.displayName) .. " PERKS\n" .. table.concat(perks, "\n"),
	})

	local pick = MenuKit.button(body, "", { LayoutOrder = 6, Size = UDim2.fromOffset(260, 44) })
	MenuKit.setButtonAccent(pick, legend.color)
	pick.Activated:Connect(function()
		if self._player:GetAttribute(AbilityConfig.Attr.Legend) ~= id then
			AbilityRemotes.get().Debug:FireServer("SelectLegend", id)
			MenuKit.sound("LegendSelect")
		end
	end)
	self._pickButton = pick
	self:_refreshLegends()
end

function Menu:_refreshLegends()
	local current = self._player:GetAttribute(AbilityConfig.Attr.Legend)
	for id, button in self._legendButtons do
		local label = button:FindFirstChild("Label") :: TextLabel
		label.TextColor3 = if id == current then Legends.byId[id].color else COLORS.Text
	end
	if self._pickButton and self._browsedLegend then
		local legend = Legends.byId[self._browsedLegend]
		MenuKit.setButtonLabel(
			self._pickButton,
			if current == self._browsedLegend then "Selected" else "Play " .. legend.displayName
		)
	end
end

-- ─── Arsenal ────────────────────────────────────────────────────────────────

local STATS = {
	{
		label = "Damage",
		get = function(w)
			return w.Damage * (w.Pellets or 1)
		end,
		text = function(w)
			return if (w.Pellets or 1) > 1
				then string.format("%d x %d", w.Damage, w.Pellets)
				else tostring(w.Damage)
		end,
	},
	{
		label = "Fire rate",
		get = function(w)
			return w.RPM
		end,
		text = function(w)
			return string.format("%d rpm", w.RPM)
		end,
	},
	{
		label = "Damage / s",
		get = function(w)
			return w.Damage * (w.Pellets or 1) * w.RPM / 60
		end,
		text = function(w)
			return string.format("%d", math.floor(w.Damage * (w.Pellets or 1) * w.RPM / 60 + 0.5))
		end,
	},
	{
		label = "Magazine",
		get = function(w)
			return w.MagSize
		end,
		text = function(w)
			return tostring(w.MagSize)
		end,
	},
	{
		label = "Reload",
		get = function(w)
			return 1 / math.max(w.TacticalReload or 1, 0.1)
		end,
		text = function(w)
			return string.format("%.1f s / %.1f s", w.TacticalReload or 0, w.EmptyReload or 0)
		end,
	},
	{
		label = "Headshot",
		get = function(w)
			return w.HeadMultiplier or 1
		end,
		text = function(w)
			return string.format("x%.2g", w.HeadMultiplier or 1)
		end,
	},
}

function Menu:_buildArsenal(parent: Instance): Frame
	local page =
		HudStyle.frame(parent, { Name = "Arsenal", BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1) })
	local list = sidePanel(page)
	self._weaponButtons = {}
	for slot, weaponId in GunplayConfig.Loadout do
		local weapon = GunplayConfig.Weapons[weaponId]
		if weapon then
			local button = MenuKit.button(list, weapon.DisplayName, {
				LayoutOrder = slot,
				Size = UDim2.new(1, 0, 0, 52),
			})
			MenuKit.setButtonAccent(button, COLORS.Amber)
			HudStyle.text(button, {
				Position = UDim2.fromOffset(16, 28),
				Size = UDim2.new(1, -24, 0, 16),
				TextSize = 12,
				FontFace = HudStyle.font(Enum.FontWeight.SemiBold),
				TextColor3 = COLORS.TextDim,
				Text = string.format("SLOT %d  ·  PRESS %d", slot, slot),
				TextXAlignment = Enum.TextXAlignment.Left,
			})
			local label = button:FindFirstChild("Label") :: TextLabel
			label.Size = UDim2.new(1, -24, 0, 30)
			label.TextSize = 20
			button.Activated:Connect(function()
				self:_browseWeapon(weaponId)
			end)
			button.SelectionGained:Connect(function()
				self:_browseWeapon(weaponId)
			end)
			self._weaponButtons[weaponId] = button
		end
	end
	local detail = detailPanel(page)
	MenuKit.padding(detail, 22, 18)
	self._weaponDetail = detail
	return page
end

function Menu:_browseWeapon(weaponId: string)
	if self._browsedWeapon == weaponId and self._weaponDetail:FindFirstChild("Body") then
		return
	end
	self._browsedWeapon = weaponId
	local detail = self._weaponDetail
	local old = detail:FindFirstChild("Body")
	if old then
		old:Destroy()
	end
	local weapon = GunplayConfig.Weapons[weaponId]
	local body =
		HudStyle.frame(detail, { Name = "Body", BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1) })
	MenuKit.list(body, 8)
	HudStyle.text(body, {
		Size = UDim2.new(1, 0, 0, 46),
		LayoutOrder = 1,
		TextSize = 44,
		FontFace = HudStyle.font(Enum.FontWeight.Heavy),
		Text = weapon.DisplayName,
		TextXAlignment = Enum.TextXAlignment.Left,
	})
	HudStyle.text(body, {
		Size = UDim2.new(1, 0, 0, 20),
		LayoutOrder = 2,
		TextSize = 15,
		FontFace = HudStyle.font(Enum.FontWeight.SemiBold),
		TextColor3 = COLORS.TextDim,
		Text = string.format("FIRE MODES: %s", string.upper(table.concat(weapon.FireModes or {}, " / "))),
		TextXAlignment = Enum.TextXAlignment.Left,
	})

	for i, stat in STATS do
		local best = 0
		for _, otherId in GunplayConfig.Loadout do
			local other = GunplayConfig.Weapons[otherId]
			if other then
				best = math.max(best, stat.get(other))
			end
		end
		local row = HudStyle.frame(body, {
			BackgroundTransparency = 1,
			Size = UDim2.new(1, 0, 0, 30),
			LayoutOrder = 10 + i,
		})
		HudStyle.text(row, {
			Size = UDim2.fromOffset(130, 30),
			TextSize = 15,
			FontFace = HudStyle.font(Enum.FontWeight.SemiBold),
			Text = string.upper(stat.label),
			TextXAlignment = Enum.TextXAlignment.Left,
		})
		local bar = HudStyle.slant(row, Vector2.new(360, 10), 18, { Position = UDim2.fromOffset(140, 10) })
		bar:layer(COLORS.Empty, 0.2, 1)
		local fill = bar:layer(COLORS.Accent, 0, 2)
		bar:place(fill, 0, if best > 0 then math.clamp(stat.get(weapon) / best, 0.03, 1) else 0)
		HudStyle.text(row, {
			Position = UDim2.fromOffset(516, 0),
			Size = UDim2.fromOffset(160, 30),
			TextSize = 15,
			Text = stat.text(weapon),
			TextXAlignment = Enum.TextXAlignment.Left,
		})
	end

	if stage() then
		local inspect =
			MenuKit.button(body, "Inspect", { LayoutOrder = 50, Size = UDim2.fromOffset(200, 40) })
		inspect.Activated:Connect(function()
			stageCall("show", "Weapon", { weaponId = weaponId })
		end)
	end
end

-- ─── Settings ───────────────────────────────────────────────────────────────

function Menu:_buildSettings(parent: Instance): Frame
	local page = HudStyle.frame(
		parent,
		{ Name = "Settings", BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1) }
	)
	local scroller = Instance.new("ScrollingFrame")
	scroller.BackgroundColor3 = COLORS.Panel
	scroller.BackgroundTransparency = 0.3
	scroller.BorderSizePixel = 0
	scroller.Size = UDim2.new(1, 0, 1, -50)
	scroller.CanvasSize = UDim2.new()
	scroller.AutomaticCanvasSize = Enum.AutomaticSize.Y
	scroller.ScrollBarThickness = 3
	scroller.ScrollBarImageColor3 = COLORS.Line
	scroller.Parent = page
	MenuKit.padding(scroller, 22, 14)
	MenuKit.list(scroller, 6)
	self._settingsScroller = scroller
	self._settingSetters = {}

	local reset = MenuKit.button(page, "Reset to defaults", {
		AnchorPoint = Vector2.new(0, 1),
		Position = UDim2.fromScale(0, 1),
		Size = UDim2.fromOffset(240, 40),
	})
	reset.Activated:Connect(function()
		Settings.reset()
		self:_refreshSettings()
	end)
	self:_fillSettings()
	return page
end

function Menu:_fillSettings()
	local scroller = self._settingsScroller
	for _, child in scroller:GetChildren() do
		if child:IsA("GuiObject") then
			child:Destroy()
		end
	end
	table.clear(self._settingSetters)
	local order = 0
	for _, section in Settings.sections() do
		order += 1
		MenuKit.heading(scroller, section.title, order)
		for _, definition in section.items do
			order += 1
			local value = Settings.get(definition)
			local setter
			if definition.kind == "toggle" then
				setter = MenuKit.toggle(
					scroller,
					definition.label,
					definition.description,
					order,
					value == true,
					function(v)
						Settings.set(definition, v)
					end
				)
			elseif definition.kind == "slider" then
				setter = MenuKit.slider(
					scroller,
					definition.label,
					definition.description,
					order,
					{ min = definition.min or 0, max = definition.max or 1, step = definition.step or 0.1 },
					value,
					definition.format or tostring,
					function(v)
						Settings.set(definition, v)
					end
				)
			elseif definition.kind == "picker" and definition.options then
				local options = definition.options
				local index = table.find(options, value) or 1
				setter = MenuKit.picker(
					scroller,
					definition.label,
					definition.description,
					order,
					options,
					index,
					function(i)
						Settings.set(definition, options[i])
					end
				)
			end
			if setter then
				self._settingSetters[definition] = setter
			end
		end
	end
end

function Menu:_refreshSettings()
	-- Rebuild so new optional sections (audio, graphics) appear and values match.
	self:_fillSettings()
end

-- ─── Open / close ───────────────────────────────────────────────────────────

function Menu:isOpen(): boolean
	return self._gui.Enabled
end

function Menu:open(tab: string?)
	tab = tab or self._tab
	self._tab = tab
	for name, page in self._pages do
		page.Visible = name == tab
	end
	for name, button in self._tabButtons do
		MenuKit.setButtonAccent(button, if name == tab then COLORS.Amber else COLORS.Line)
	end
	local wasOpen = self._gui.Enabled
	if not wasOpen then
		self._gui.Enabled = true
		-- Other client systems (movement) read this to ignore input while the menu is up.
		self._player:SetAttribute("DL_MenuOpen", true)
		self._window.Position = UDim2.new(0.5, 0, 0.5, 16)
		TweenService:Create(self._window, TweenInfo.new(0.2, Enum.EasingStyle.Quart), {
			Position = UDim2.fromScale(0.5, 0.5),
		}):Play()
		MenuKit.sound("Confirm")
	else
		MenuKit.sound("Tab")
	end
	if tab == "Legends" then
		local current = self._player:GetAttribute(AbilityConfig.Attr.Legend)
		self:_browseLegend(
			if type(current) == "string" and Legends.byId[current] then current else Legends.order[1]
		)
	elseif tab == "Arsenal" then
		self:_browseWeapon(self._browsedWeapon or GunplayConfig.Loadout[1])
	elseif tab == "Settings" then
		self:_refreshSettings()
	end
	if GuiService:IsTenFootInterface() or GuiService.SelectedObject ~= nil then
		GuiService.SelectedObject = self._tabButtons[tab]
	end
end

function Menu:close()
	if not self._gui.Enabled then
		return
	end
	self._gui.Enabled = false
	self._player:SetAttribute("DL_MenuOpen", false)
	-- The key that closed the menu (gamepad B) can reach other handlers after this one.
	self._player:SetAttribute("DL_MenuClosedAt", os.clock())
	if GuiService.SelectedObject and GuiService.SelectedObject:IsDescendantOf(self._gui) then
		GuiService.SelectedObject = nil
	end
	stageCall("hide")
	MenuKit.sound("Back")
end

function Menu:toggle(tab: string)
	if self._gui.Enabled and self._tab == tab then
		self:close()
	else
		self:open(tab)
	end
end

return Menu
