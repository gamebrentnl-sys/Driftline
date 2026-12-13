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

local Color = LobbyStyle.Color
local Type = LobbyStyle.Type

local ModeSelect = {}
ModeSelect.__index = ModeSelect

function ModeSelect.new(parent: Instance, handlers: { onPick: (string) -> () })
	local self = setmetatable({}, ModeSelect)
	self._handlers = handlers
	local frame = Brand.frame(parent, "ModeSelect", {
		BackgroundColor3 = Color.Ink,
		BackgroundTransparency = 0.45,
		Size = UDim2.fromScale(1, 1),
		Visible = false,
		ZIndex = 20,
	})
	-- Clicking the dim area closes the overlay.
	local dim = Instance.new("TextButton")
	dim.Name = "Dim"
	dim.Text = ""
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
	local list = Brand.list(self._row, 20, true)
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
	self.frame = frame
	return self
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
	for index, mode in modes do
		local card = Instance.new("TextButton")
		card.Name = mode.id
		card.AutoButtonColor = false
		card.Text = ""
		card.BorderSizePixel = 0
		card.BackgroundColor3 = Color.Plate
		card.BackgroundTransparency = 0.08
		card.Size = UDim2.fromOffset(380, 220)
		card.LayoutOrder = index
		card.ZIndex = 22
		card.Parent = self._row
		local stroke = Brand.stroke(card, if mode.id == currentId then Color.Accent else Color.Stroke, 0, 2)
		Brand.text(card, "Title", mode.title, LobbyStyle.Font.Label, 40, Color.TextPrimary, {
			Position = UDim2.fromOffset(20, 30),
			Size = UDim2.new(1, -40, 0, 48),
			ZIndex = 23,
		})
		Brand.text(card, "Sub", mode.sub, LobbyStyle.Font.Heading, Type.Label, Color.TextSecondary, {
			Position = UDim2.fromOffset(20, 86),
			Size = UDim2.new(1, -40, 0, 26),
			ZIndex = 23,
		})
		card.MouseEnter:Connect(function()
			stroke.Color = Color.Accent
			UiKit.sound("Hover")
		end)
		card.MouseLeave:Connect(function()
			stroke.Color = if mode.id == currentId then Color.Accent else Color.Stroke
		end)
		card.Activated:Connect(function()
			UiKit.sound("Select")
			self._handlers.onPick(mode.id)
			self:close()
		end)
	end
	self.frame.Visible = true
end

function ModeSelect:close()
	self.frame.Visible = false
end

return ModeSelect
