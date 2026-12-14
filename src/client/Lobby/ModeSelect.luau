--[[
	ModeSelect

	The mode picker overlay (spec 11, 6.5): dims the scene and shows one large card per usable
	mode. Selecting sends SetMode through the callback; Back closes it.

	  local select = ModeSelect.new(parent, { onPick = fn(modeId) })
	  select:open(modes, currentId)      -- modes: { { id, title, sub } }
	  select:close()
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Brand = require(ReplicatedStorage.Shared.Brand.Brand)
local UiKit = require(script.Parent.Parent.Frontend.UiKit)
local LobbyStyle = require(script.Parent.LobbyStyle)

local Art = require(script.Parent.LobbyArt)
local Layout = require(ReplicatedStorage.Shared.Lobby.LobbyLayout)
local GuiService = game:GetService("GuiService")
local Input = game:GetService("UserInputService")
local Color = LobbyStyle.Color
local Type = LobbyStyle.Type

local ModeSelect = {}
ModeSelect.__index = ModeSelect

function ModeSelect.new(parent: Instance, handlers: { onPick: (string) -> () })
	local self = setmetatable({}, ModeSelect)
	self._handlers = handlers
	local frame = Brand.frame(parent, "ModeSelect", {
		BackgroundColor3 = Color.Ink,
		BackgroundTransparency = 0.16,
		Size = UDim2.fromScale(1, 1),
		Visible = false,
		ZIndex = 20,
	})
	-- Clicking the dim area closes the overlay.
	local dim = Instance.new("TextButton")
	dim.Name = "Dim"
	dim.Text = ""
	dim.Selectable = false
	frame.SelectionGroup = true
	frame.SelectionBehaviorUp = Enum.SelectionBehavior.Stop
	frame.SelectionBehaviorDown = Enum.SelectionBehavior.Stop
	frame.SelectionBehaviorLeft = Enum.SelectionBehavior.Stop
	frame.SelectionBehaviorRight = Enum.SelectionBehavior.Stop
	dim.BackgroundTransparency = 1
	dim.Size = UDim2.fromScale(1, 1)
	dim.ZIndex = 20
	dim.Parent = frame
	dim.Activated:Connect(function()
		self:close()
	end)
	self._row = Brand.frame(frame, "Row", {
		BackgroundTransparency = 1,
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromOffset(820, 260),
		ZIndex = 21,
	})
	local list = Brand.list(self._row, 12, true)
	self._list = list
	list.HorizontalAlignment = Enum.HorizontalAlignment.Center
	list.VerticalAlignment = Enum.VerticalAlignment.Center
	self._title =
		Brand.text(frame, "Heading", "SELECT MODE", LobbyStyle.Font.Label, Type.Title, Color.TextPrimary, {
			AnchorPoint = Vector2.new(0.5, 1),
			Position = UDim2.new(0.5, 0, 0.5, -150),
			Size = UDim2.fromOffset(400, 40),
			TextXAlignment = Enum.TextXAlignment.Center,
			ZIndex = 21,
		})
	local back = Instance.new("TextButton")
	back.Name = "Back"
	back.Text = "<   BACK"
	back.FontFace = LobbyStyle.Font.Label
	back.TextColor3 = Color.TextPrimary
	back.TextSize = 18
	back.BackgroundColor3 = Color.PlateRaised
	back.BorderSizePixel = 0
	back.Size = UDim2.fromOffset(128, 40)
	back.AnchorPoint = Vector2.new(0.5, 0)
	back.ZIndex = 22
	back.Parent = frame
	back.Activated:Connect(function()
		self:close()
	end)
	self._back = back
	self._count = 2
	self.frame = frame
	return self
end

function ModeSelect:layout(width, height)
	self._width, self._height = width, height
	local fit = Layout.picker(width, height, self._count)
	self._list.FillDirection = if fit.vertical
		then Enum.FillDirection.Vertical
		else Enum.FillDirection.Horizontal
	self._row.Size = UDim2.fromOffset(fit.width, fit.height)
	self._title.Position = UDim2.new(0.5, 0, 0.5, -fit.height / 2 - 9)
	self._back.Position = UDim2.new(0.5, 0, 0.5, fit.height / 2 + 9)
	for _, card in self._row:GetChildren() do
		if card:IsA("TextButton") then
			card.Size = UDim2.fromOffset(fit.w, fit.h)
			card.Title.TextSize = math.clamp(math.floor(fit.w / 10), 21, 38)
		end
	end
end

function ModeSelect:isOpen(): boolean
	return self.frame.Visible
end

function ModeSelect:open(modes: { { id: string, title: string, sub: string } }, currentId: string)
	for _, child in self._row:GetChildren() do
		if child:IsA("GuiButton") then
			child:Destroy()
		end
	end
	self._count = #modes
	local selected
	for index, mode in modes do
		local active = mode.id == currentId
		local card = Instance.new("TextButton")
		card.Name = mode.id
		card.AutoButtonColor = false
		card.Text = ""
		card.BorderSizePixel = 0
		card.BackgroundColor3 = Color.Plate
		card.LayoutOrder = index
		card.ZIndex = 22
		card.Parent = self._row
		if active or not selected then
			selected = card
		end
		Art.paint(card, mode.id == "ProvingYard", 23)
		Art.shade(card, 24)
		local stroke = Brand.stroke(
			card,
			if active then Color.Accent else Color.TextSecondary,
			if active then 0 else 0.7,
			2
		)
		Brand.text(card, "Title", mode.title, LobbyStyle.Font.Label, 36, Color.White, {
			Position = UDim2.new(0, 16, 1, -86),
			Size = UDim2.new(1, -30, 0, 42),
			ZIndex = 25,
		})
		Brand.text(card, "Sub", mode.sub, LobbyStyle.Font.Heading, 17, Color.TextSecondary, {
			Position = UDim2.new(0, 16, 1, -44),
			Size = UDim2.new(1, -30, 0, 34),
			TextWrapped = true,
			ZIndex = 25,
		})
		Brand.text(
			card,
			"Status",
			if active then "SELECTED" else "SELECT   >",
			LobbyStyle.Font.Label,
			16,
			if active then Color.Ink else Color.White,
			{
				Position = UDim2.fromOffset(16, 14),
				Size = UDim2.fromOffset(102, 29),
				ZIndex = 25,
				TextXAlignment = Enum.TextXAlignment.Center,
				BackgroundTransparency = 0,
				BackgroundColor3 = if active then Color.Accent else Color.Ink,
			}
		)
		local function highlight()
			stroke.Color = Color.Accent
			stroke.Transparency = 0
			stroke.Thickness = 3
			UiKit.sound("Hover")
		end
		local function reset()
			stroke.Color = if active then Color.Accent else Color.TextSecondary
			stroke.Transparency = if active then 0 else 0.7
			stroke.Thickness = 2
		end
		card.MouseEnter:Connect(highlight)
		card.SelectionGained:Connect(highlight)
		card.MouseLeave:Connect(reset)
		card.SelectionLost:Connect(reset)
		card.Activated:Connect(function()
			UiKit.sound("Select")
			self._handlers.onPick(mode.id)
			self:close()
		end)
	end
	self:layout(self._width or 1024, self._height or 720)
	self.frame.Visible = true
	if Input:GetLastInputType().Name:find("Gamepad") then
		self._previous = GuiService.SelectedObject
		GuiService.SelectedObject = selected
	end
end

function ModeSelect:close()
	if not self.frame.Visible then
		return
	end
	if GuiService.SelectedObject and GuiService.SelectedObject:IsDescendantOf(self.frame) then
		GuiService.SelectedObject = if self._previous and self._previous.Parent then self._previous else nil
	end
	self._previous = nil
	self.frame.Visible = false
end

return ModeSelect
