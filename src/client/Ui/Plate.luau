--[[
	Plate

	Builds a HUD plate from a UiTheme.Plate style: dark translucent backing,
	1 px inner stroke with mitred corners, optional vertical gradient, optional
	3 px category edge on the left and the 8 px cut corner (top right).
	Transparency is multiplied by GuiService.PreferredTransparency and the
	player's DL_HudOpacity (spec 4.3).
]]

local CollectionService = game:GetService("CollectionService")
local GuiService = game:GetService("GuiService")
local Players = game:GetService("Players")

local UiTheme = require(game:GetService("ReplicatedStorage").Shared.Ui.UiTheme)

local Plate = {}
Plate.Tag = "DriftlinePlate"

-- Effective transparency for a plate whose base transparency is `base`.
-- Preferred transparency (0-1, more = more see-through UI wanted) and HUD opacity
-- (0.6-1.0) both make the plate more opaque / transparent as the player asks.
function Plate.transparency(base: number): number
	local preferred = 1
	local ok, value = pcall(function()
		return (GuiService :: any).PreferredTransparency
	end)
	if ok and type(value) == "number" then
		preferred = value
	end
	local player = Players.LocalPlayer
	local opacity = 1
	if player then
		local attr = player:GetAttribute("DL_HudOpacity")
		if type(attr) == "number" then
			opacity = math.clamp(attr, 0.6, 1)
		end
	end
	-- Opaque amount scales with opacity; PreferredTransparency scales the backing alpha.
	local alpha = (1 - base) * opacity
	return math.clamp(1 - alpha * math.clamp(preferred, 0, 1), 0, 1)
end

export type Options = {
	style: string?, -- "Hud" | "Solid" | "Chip" | "Glass" (default Hud)
	name: string?,
	position: UDim2?,
	size: UDim2?,
	anchor: Vector2?,
	edge: Color3?, -- category colour for the 3 px left edge
	cut: boolean?, -- 8 px cut corner, top right
	zIndex: number?,
}

function Plate.new(parent: Instance?, options: Options?): Frame
	local opts = options or {}
	local style = UiTheme.Plate[opts.style or "Hud"]
	assert(style, "unknown plate style " .. tostring(opts.style))

	local frame = Instance.new("Frame")
	frame.Name = opts.name or "Plate"
	frame.BorderSizePixel = 0
	frame.BackgroundColor3 = UiTheme.Color[style.color]
	frame.BackgroundTransparency = Plate.transparency(style.transparency)
	frame.AnchorPoint = opts.anchor or Vector2.zero
	frame.Position = opts.position or UDim2.new()
	frame.Size = opts.size or UDim2.fromOffset(100, 40)
	frame.ZIndex = opts.zIndex or 1
	frame:SetAttribute("PlateBase", style.transparency)
	frame:AddTag(Plate.Tag)

	if style.stroke then
		local stroke = Instance.new("UIStroke")
		stroke.Color = UiTheme.Color.Stroke
		stroke.Transparency = style.stroke
		stroke.Thickness = 1
		stroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
		-- Newer properties: not present everywhere, so never let them throw.
		pcall(function()
			(stroke :: any).BorderStrokePosition = Enum.BorderStrokePosition.Inner
		end)
		pcall(function()
			(stroke :: any).LineJoinMode = Enum.LineJoinMode.Miter
		end)
		stroke.Parent = frame
	end

	if style.gradient then
		local gradient = Instance.new("UIGradient")
		gradient.Rotation = 90
		gradient.Color = ColorSequence.new(Color3.new(1, 1, 1), Color3.new(0.85, 0.85, 0.85))
		gradient.Parent = frame
	end

	if opts.edge then
		local edge = Instance.new("Frame")
		edge.Name = "Edge"
		edge.BorderSizePixel = 0
		edge.BackgroundColor3 = opts.edge
		edge.Size = UDim2.new(0, UiTheme.AccentEdge, 1, 0)
		edge.ZIndex = frame.ZIndex + 1
		edge.Parent = frame
	end

	if opts.cut then
		frame.ClipsDescendants = true
		-- A square rotated 45 degrees and centred on the corner covers a triangle with
		-- legs of CutCorner when its diagonal is 2 * CutCorner (side = diagonal / sqrt 2).
		local side = UiTheme.CutCorner * 2 / math.sqrt(2)
		local square = Instance.new("Frame")
		square.Name = "Cut"
		square.BorderSizePixel = 0
		square.BackgroundColor3 = UiTheme.Color.Ink
		square.AnchorPoint = Vector2.new(0.5, 0.5)
		square.Position = UDim2.fromScale(1, 0)
		square.Rotation = 45
		square.Size = UDim2.fromOffset(side, side)
		square.ZIndex = frame.ZIndex + 2
		square.Parent = frame
	end

	if parent then
		frame.Parent = parent
	end
	return frame
end

-- DL_HudOpacity changes apply to every plate that exists (spec 4.3).
function Plate.refreshAll()
	for _, plate in CollectionService:GetTagged(Plate.Tag) do
		local base = plate:GetAttribute("PlateBase")
		if plate:IsA("GuiObject") and type(base) == "number" then
			plate.BackgroundTransparency = Plate.transparency(base)
		end
	end
end

local player = Players.LocalPlayer
if player then
	player:GetAttributeChangedSignal("DL_HudOpacity"):Connect(Plate.refreshAll)
end

return Plate
