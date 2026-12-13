--[[
	LegendSelect (debug)

	Press L (or D-pad up) to open. Shows every legend with its class, class
	perks, passive, tactical and ultimate, plus test buttons:
	  - Ultimate Accelerant (+35% ultimate)
	  - Reset cooldowns (tactical full, ultimate ready)
	The cheat buttons only work in Studio (the server checks).

	This stands in for the real lobby legend select, which will be part of the
	match flow.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage.Shared.Abilities
local AbilityConfig = require(Shared.AbilityConfig)
local AbilityRemotes = require(Shared.AbilityRemotes)
local Classes = require(Shared.Classes)
local Legends = require(Shared.Legends)

local LegendSelect = {}
LegendSelect.__index = LegendSelect

local CARD_WIDTH = 300
local BG = Color3.fromRGB(18, 20, 26)
local CARD = Color3.fromRGB(32, 35, 44)

local function text(
	parent: Instance,
	content: string,
	size: number,
	bold: boolean?,
	color: Color3?
): TextLabel
	local label = Instance.new("TextLabel")
	label.BackgroundTransparency = 1
	label.Size = UDim2.fromScale(1, 0)
	label.AutomaticSize = Enum.AutomaticSize.Y
	label.TextWrapped = true
	label.TextXAlignment = Enum.TextXAlignment.Left
	label.TextYAlignment = Enum.TextYAlignment.Top
	label.RichText = true
	label.Font = if bold then Enum.Font.GothamBold else Enum.Font.Gotham
	label.TextSize = size
	label.TextColor3 = color or Color3.fromRGB(225, 228, 235)
	label.Text = content
	label.Parent = parent
	return label
end

local function button(parent: Instance, content: string, color: Color3): TextButton
	local b = Instance.new("TextButton")
	b.Size = UDim2.fromOffset(200, 34)
	b.BackgroundColor3 = color
	b.TextColor3 = Color3.new(1, 1, 1)
	b.Font = Enum.Font.GothamBold
	b.TextSize = 14
	b.Text = content
	b.AutoButtonColor = true
	b.Parent = parent
	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0, 6)
	corner.Parent = b
	return b
end

local function list(parent: Instance, padding: number, horizontal: boolean?): UIListLayout
	local layout = Instance.new("UIListLayout")
	layout.Padding = UDim.new(0, padding)
	layout.SortOrder = Enum.SortOrder.LayoutOrder
	if horizontal then
		layout.FillDirection = Enum.FillDirection.Horizontal
		layout.HorizontalAlignment = Enum.HorizontalAlignment.Center
	end
	layout.Parent = parent
	return layout
end

local function padding(parent: Instance, px: number)
	local p = Instance.new("UIPadding")
	p.PaddingTop = UDim.new(0, px)
	p.PaddingBottom = UDim.new(0, px)
	p.PaddingLeft = UDim.new(0, px)
	p.PaddingRight = UDim.new(0, px)
	p.Parent = parent
end

local function describeTactical(def): string
	local charges = def.charges or 1
	local chargeText = if charges > 1 then string.format(", %d charges", charges) else ""
	return string.format("%ds cooldown%s", def.cooldown or 0, chargeText)
end

local function legendCard(parent: Instance, legend, order: number, onPick: () -> ())
	local class = Classes[legend.class]
	local card = Instance.new("Frame")
	card.LayoutOrder = order
	card.Size = UDim2.fromOffset(CARD_WIDTH, 0)
	card.AutomaticSize = Enum.AutomaticSize.Y
	card.BackgroundColor3 = CARD
	card.BorderSizePixel = 0
	card.Parent = parent
	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0, 8)
	corner.Parent = card
	local stroke = Instance.new("UIStroke")
	stroke.Color = legend.color
	stroke.Thickness = 2
	stroke.Parent = card
	padding(card, 12)
	list(card, 6)

	text(card, legend.displayName, 22, true, legend.color).LayoutOrder = 1
	text(card, string.format("%s · %s", class.displayName, class.role), 13, true).LayoutOrder = 2
	text(card, "<i>" .. legend.tagline .. "</i>", 12).LayoutOrder = 3

	local perkLines = {}
	for _, perk in class.perks do
		local status = if perk.implemented then "" else " <font color='#888'>(later)</font>"
		table.insert(perkLines, string.format("• <b>%s</b>%s: %s", perk.name, status, perk.description))
	end
	text(card, "Class perks\n" .. table.concat(perkLines, "\n"), 11).LayoutOrder = 4

	text(card, string.format("<b>Passive · %s</b>\n%s", legend.passive.name, legend.passive.description), 12).LayoutOrder =
		5
	text(
		card,
		string.format(
			"<b>Tactical (Q) · %s</b>  <font color='#aaa'>%s</font>\n%s",
			legend.tactical.name,
			describeTactical(legend.tactical),
			legend.tactical.description
		),
		12
	).LayoutOrder =
		6
	text(
		card,
		string.format(
			"<b>Ultimate (Z) · %s</b>  <font color='#aaa'>%ds to charge</font>\n%s",
			legend.ultimate.name,
			legend.ultimate.chargeTime or 0,
			legend.ultimate.description
		),
		12
	).LayoutOrder =
		7

	local pick = button(card, "Play " .. legend.displayName, legend.color)
	pick.Size = UDim2.new(1, 0, 0, 34)
	pick.LayoutOrder = 8
	pick.Activated:Connect(onPick)
	return card, stroke
end

function LegendSelect.new(player: Player)
	local self = setmetatable({}, LegendSelect)
	self._player = player
	self._strokes = {}

	local gui = Instance.new("ScreenGui")
	gui.Name = "LegendSelect"
	gui.ResetOnSpawn = false
	gui.DisplayOrder = 10
	gui.Enabled = false
	gui.Parent = player:WaitForChild("PlayerGui")
	self._gui = gui

	local panel = Instance.new("Frame")
	panel.AnchorPoint = Vector2.new(0.5, 0.5)
	panel.Position = UDim2.fromScale(0.5, 0.5)
	panel.Size = UDim2.fromOffset(0, 0)
	panel.AutomaticSize = Enum.AutomaticSize.XY
	panel.BackgroundColor3 = BG
	panel.BackgroundTransparency = 0.08
	panel.BorderSizePixel = 0
	panel.Parent = gui
	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0, 10)
	corner.Parent = panel
	padding(panel, 16)
	local layout = list(panel, 12)
	layout.HorizontalAlignment = Enum.HorizontalAlignment.Center

	local title = text(panel, "Choose a legend  <font color='#888'>(debug · L to close)</font>", 20, true)
	title.LayoutOrder = 1
	title.Size = UDim2.fromOffset(CARD_WIDTH * 3 + 24, 0)

	local row = Instance.new("Frame")
	row.LayoutOrder = 2
	row.BackgroundTransparency = 1
	row.Size = UDim2.fromOffset(0, 0)
	row.AutomaticSize = Enum.AutomaticSize.XY
	row.Parent = panel
	local rowLayout = list(row, 12, true)
	rowLayout.VerticalAlignment = Enum.VerticalAlignment.Top

	local remotes = AbilityRemotes.get()
	for index, id in Legends.order do
		local legend = Legends.byId[id]
		local _, stroke = legendCard(row, legend, index, function()
			remotes.Debug:FireServer("SelectLegend", id)
			self:setOpen(false)
		end)
		self._strokes[id] = stroke
	end

	local tools = Instance.new("Frame")
	tools.LayoutOrder = 3
	tools.BackgroundTransparency = 1
	tools.Size = UDim2.fromOffset(0, 34)
	tools.AutomaticSize = Enum.AutomaticSize.X
	tools.Parent = panel
	list(tools, 10, true)
	local accel = button(
		tools,
		string.format("Ult Accelerant +%d%%", AbilityConfig.UltAccelerantAmount * 100),
		Color3.fromRGB(70, 90, 150)
	)
	accel.LayoutOrder = 1
	accel.Activated:Connect(function()
		remotes.Debug:FireServer("UltAccelerant")
	end)
	local reset = button(tools, "Reset cooldowns", Color3.fromRGB(70, 110, 90))
	reset.LayoutOrder = 2
	reset.Activated:Connect(function()
		remotes.Debug:FireServer("ResetCooldowns")
	end)
	local close = button(tools, "Close", Color3.fromRGB(90, 60, 60))
	close.LayoutOrder = 3
	-- Modal frees the mouse from first-person lock while the menu is open.
	close.Modal = true
	close.Activated:Connect(function()
		self:setOpen(false)
	end)

	text(
		panel,
		"<font color='#888'>Cheat buttons work in Studio only. Test dummies walk behind the spawn.</font>",
		11
	).LayoutOrder =
		4

	player:GetAttributeChangedSignal(AbilityConfig.Attr.Legend):Connect(function()
		self:_refresh()
	end)
	self:_refresh()
	return self
end

function LegendSelect:_refresh()
	local current = self._player:GetAttribute(AbilityConfig.Attr.Legend)
	for id, stroke in self._strokes do
		stroke.Thickness = if id == current then 4 else 1
	end
end

function LegendSelect:isOpen(): boolean
	return self._gui.Enabled
end

function LegendSelect:setOpen(open: boolean)
	self._gui.Enabled = open
end

function LegendSelect:toggle()
	self:setOpen(not self._gui.Enabled)
end

return LegendSelect
