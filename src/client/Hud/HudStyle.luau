--[[
	HudStyle

	The shared look of Driftline's interface: colours, fonts, panels, corner
	brackets and slanted bars. Every HUD module builds from these helpers so the
	whole interface reads as one design.

	Slanted (parallelogram) bars are built with supported Roblox UI only: a
	rotated Frame inside a non-rotated Frame that clips its descendants. Roblox
	clips rotated descendants since the ClipsDescendants rotation update (2026).
	If a place turns that off (StarterGui.ClipsDescendantsSupportsRotation =
	Disabled), the bars fall back to plain rectangles.
]]

local Players = game:GetService("Players")
local StarterGui = game:GetService("StarterGui")
local Workspace = game:GetService("Workspace")

local HudConfig = require(game:GetService("ReplicatedStorage").Shared.Hud.HudConfig)

local HudStyle = {}

HudStyle.Colors = {
	Panel = Color3.fromRGB(21, 27, 36),
	PanelLight = Color3.fromRGB(37, 45, 57),
	Empty = Color3.fromRGB(14, 18, 25),
	Line = Color3.fromRGB(216, 233, 255),
	Text = Color3.fromRGB(238, 243, 250),
	TextDim = Color3.fromRGB(150, 162, 180),
	Accent = Color3.fromRGB(72, 221, 244),
	Electric = Color3.fromRGB(71, 124, 255),
	Amber = Color3.fromRGB(255, 192, 74),
	Orange = Color3.fromRGB(217, 136, 54),
	Red = Color3.fromRGB(237, 69, 69),
	Health = Color3.fromRGB(236, 240, 245),
	Ghost = Color3.fromRGB(255, 120, 110),
	Squad = { Color3.fromRGB(72, 221, 244), Color3.fromRGB(255, 192, 74), Color3.fromRGB(150, 230, 120) },
}

HudStyle.PanelTransparency = 0.38
HudStyle.Margin = 36

-- Shared layout (design pixels at 1080p) so separate HUD modules line up.
HudStyle.Layout = {
	VitalsWidth = 340,
	VitalsBottom = 40, -- distance from the screen bottom to the health bar
	TacticalX = 404, -- left edge of the tactical ability box
	TacticalSize = 62,
	UltimateSize = 76,
	AbilityBottom = 36,
}

local FAMILY = Font.fromEnum(Enum.Font.TitilliumWeb).Family

function HudStyle.font(weight: Enum.FontWeight?): Font
	return Font.new(FAMILY, weight or Enum.FontWeight.Bold)
end

HudStyle.MonoFont = Font.fromEnum(Enum.Font.RobotoMono)

-- Whether rotated descendants are clipped (needed for slanted bars and the
-- rotating minimap).
HudStyle.RotatedClipping = (function()
	local ok, value = pcall(function()
		return (StarterGui :: any).ClipsDescendantsSupportsRotation
	end)
	if not ok then
		return true -- property removed: rotated clipping is permanent
	end
	return not string.find(tostring(value), "Disabled", 1, true)
end)()

local function apply(instance: Instance, props: { [string]: any }?)
	if props then
		for key, value in props do
			(instance :: any)[key] = value
		end
	end
end

function HudStyle.frame(parent: Instance?, props: { [string]: any }?): Frame
	local f = Instance.new("Frame")
	f.BorderSizePixel = 0
	f.BackgroundColor3 = HudStyle.Colors.Panel
	apply(f, props)
	f.Parent = parent
	return f
end

function HudStyle.text(parent: Instance?, props: { [string]: any }?): TextLabel
	local label = Instance.new("TextLabel")
	label.BackgroundTransparency = 1
	label.BorderSizePixel = 0
	label.FontFace = HudStyle.font()
	label.TextColor3 = HudStyle.Colors.Text
	label.TextStrokeColor3 = Color3.new(0, 0, 0)
	label.TextStrokeTransparency = 0.75
	label.TextSize = 16
	label.Text = ""
	apply(label, props)
	label.Parent = parent
	return label
end

-- A dark panel with a faint border and a soft vertical gradient.
function HudStyle.panel(parent: Instance?, props: { [string]: any }?): Frame
	local f = HudStyle.frame(parent, {
		BackgroundColor3 = HudStyle.Colors.Panel,
		BackgroundTransparency = HudStyle.PanelTransparency,
	})
	local gradient = Instance.new("UIGradient")
	gradient.Rotation = 90
	gradient.Color = ColorSequence.new(Color3.new(1, 1, 1), Color3.fromRGB(170, 178, 190))
	gradient.Parent = f
	local stroke = Instance.new("UIStroke")
	stroke.Color = HudStyle.Colors.Line
	stroke.Transparency = 0.86
	stroke.Thickness = 1
	stroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	stroke.Parent = f
	apply(f, props)
	return f
end

-- Thin L-shaped brackets on the four corners of a frame.
function HudStyle.brackets(
	parent: GuiObject,
	color: Color3,
	length: number,
	thickness: number,
	zIndex: number?
)
	local holder = HudStyle.frame(parent, {
		Name = "Brackets",
		BackgroundTransparency = 1,
		Size = UDim2.fromScale(1, 1),
		ZIndex = zIndex or 5,
	})
	for _, corner in { Vector2.new(0, 0), Vector2.new(1, 0), Vector2.new(0, 1), Vector2.new(1, 1) } do
		local position = UDim2.fromScale(corner.X, corner.Y)
		HudStyle.frame(holder, {
			AnchorPoint = corner,
			Position = position,
			Size = UDim2.fromOffset(length, thickness),
			BackgroundColor3 = color,
			ZIndex = zIndex or 5,
		})
		HudStyle.frame(holder, {
			AnchorPoint = corner,
			Position = position,
			Size = UDim2.fromOffset(thickness, length),
			BackgroundColor3 = color,
			ZIndex = zIndex or 5,
		})
	end
	return holder
end

-- A straight line between two points (pixels, in the parent's space).
function HudStyle.line(
	parent: Instance,
	a: Vector2,
	b: Vector2,
	thickness: number,
	color: Color3,
	zIndex: number?
): Frame
	local delta = b - a
	local mid = (a + b) / 2
	return HudStyle.frame(parent, {
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromOffset(mid.X, mid.Y),
		Size = UDim2.fromOffset(delta.Magnitude + thickness * 0.5, thickness),
		Rotation = math.deg(math.atan2(delta.Y, delta.X)),
		BackgroundColor3 = color,
		ZIndex = zIndex or 1,
	})
end

-- ─── Screen scaling ─────────────────────────────────────────────────────────

function HudStyle.scaleFor(viewport: Vector2): number
	local base = math.min(viewport.X / HudConfig.ReferenceWidth, viewport.Y / HudConfig.ReferenceHeight)
	return math.clamp(base, HudConfig.MinScale, HudConfig.MaxScale)
end

-- A ScreenGui for the HUD. scaled = true adds a UIScale that follows the
-- screen height; leave it off for things drawn in real screen pixels
-- (crosshair, marks around the crosshair).
function HudStyle.screenGui(player: Player, name: string, displayOrder: number, scaled: boolean): ScreenGui
	local gui = Instance.new("ScreenGui")
	gui.Name = name
	gui.IgnoreGuiInset = true
	gui.ResetOnSpawn = false
	gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
	gui.DisplayOrder = displayOrder
	if scaled then
		local scale = Instance.new("UIScale")
		scale.Parent = gui
		local function refresh()
			local camera = Workspace.CurrentCamera
			if camera then
				local userScale = player:GetAttribute("DL_UiScale")
				local factor = if type(userScale) == "number" then math.clamp(userScale, 0.7, 1.3) else 1
				scale.Scale = HudStyle.scaleFor(camera.ViewportSize) * factor
			end
		end
		refresh()
		local connection: RBXScriptConnection? = nil
		local function watch()
			if connection then
				connection:Disconnect()
			end
			local camera = Workspace.CurrentCamera
			if camera then
				connection = camera:GetPropertyChangedSignal("ViewportSize"):Connect(refresh)
			end
			refresh()
		end
		watch()
		Workspace:GetPropertyChangedSignal("CurrentCamera"):Connect(watch)
		player:GetAttributeChangedSignal("DL_UiScale"):Connect(refresh)
	end
	gui.Parent = player:WaitForChild("PlayerGui")
	return gui
end

-- ─── Presentation gate ──────────────────────────────────────────────────────
-- The frontend's Shared.Frontend.PresentationGate is active while a 3D stage
-- owns the camera (main menu, inspect, end lineup); the HUD hides then.

local gate: any = nil
local gateLooked = 0

function HudStyle.presentationGate(): any
	if gate == nil and os.clock() - gateLooked > 5 then
		gateLooked = os.clock()
		local shared = game:GetService("ReplicatedStorage"):FindFirstChild("Shared")
		local folder = shared and shared:FindFirstChild("Frontend")
		local module = folder and folder:FindFirstChild("PresentationGate")
		if module and module:IsA("ModuleScript") then
			local ok, result = pcall(require, module)
			if ok and type(result) == "table" then
				gate = result
			end
		end
	end
	return gate
end

function HudStyle.presentationActive(): boolean
	local g = HudStyle.presentationGate()
	return g ~= nil and g.active == true
end

-- Keeps a ScreenGui hidden while the presentation gate is active.
function HudStyle.hideDuringPresentation(gui: ScreenGui)
	local g = HudStyle.presentationGate()
	if not g then
		return
	end
	local function refresh()
		gui.Enabled = g.active ~= true
	end
	refresh()
	local changed = g.Changed
	if typeof(changed) == "RBXScriptSignal" or (type(changed) == "table" and changed.Connect) then
		changed:Connect(refresh)
	end
end

function HudStyle.reducedEffects(): boolean
	local player = Players.LocalPlayer
	return HudConfig.ReducedEffects
		or (player ~= nil and player:GetAttribute("DriftlineReducedEffects") == true)
end

-- ─── Slanted bars ───────────────────────────────────────────────────────────

export type Slant = {
	root: Frame,
	layer: (self: Slant, color: Color3, transparency: number, zIndex: number?) -> Frame,
	place: (self: Slant, layer: Frame, from: number, to: number) -> (),
}

local Slant = {}
Slant.__index = Slant

--[[
	A parallelogram area of the given pixel size. Call :layer() to add a
	coloured band and :place(layer, from, to) to stretch it between two
	fractions of the usable width (0..1), e.g. a health fill.
]]
function HudStyle.slant(parent: Instance, size: Vector2, angle: number, props: { [string]: any }?): Slant
	local degrees = if HudStyle.RotatedClipping then angle else 0
	local radians = math.rad(degrees)
	local root = HudStyle.frame(parent, {
		Name = "Slant",
		BackgroundTransparency = 1,
		ClipsDescendants = true,
		Size = UDim2.fromOffset(size.X, size.Y),
	})
	apply(root, props)
	local self = setmetatable({
		root = root,
		_w = size.X,
		_h = size.Y,
		_degrees = degrees,
		_tan = math.tan(radians),
		_cos = math.cos(radians),
		_sin = math.sin(radians),
	}, Slant)
	return (self :: any) :: Slant
end

function Slant.layer(self: any, color: Color3, transparency: number, zIndex: number?): Frame
	local layer = HudStyle.frame(self.root, {
		AnchorPoint = Vector2.new(0.5, 0.5),
		Rotation = self._degrees,
		BackgroundColor3 = color,
		BackgroundTransparency = transparency,
		ZIndex = zIndex or self.root.ZIndex,
	})
	self:place(layer, 0, 1)
	return layer
end

function Slant.place(self: any, layer: Frame, from: number, to: number)
	local inner = self._w - self._h * self._tan
	local width = math.max(to - from, 0) * inner
	layer.Visible = width > 0.05
	-- A rotated strip whose horizontal cut through the band is `width` wide.
	layer.Size = UDim2.fromOffset(width * self._cos, self._h / self._cos + width * self._sin + 2)
	layer.Position = UDim2.fromOffset(self._h * self._tan / 2 + from * inner + width / 2, self._h / 2)
end

return HudStyle
