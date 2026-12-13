--[[
	AbilityHud

	Greybox ability HUD, bottom centre (Apex puts it left of the weapons):
	  - legend name, class and passive
	  - tactical: key, charges, seconds until the next charge
	  - ultimate: key and charge meter (%), READY when full
	  - a short message when a cast is refused ("Recharging", "No room ...")
	  - Lumen's passive: direction marks around the crosshair
]]

local AbilityHud = {}
AbilityHud.__index = AbilityHud

local BOX = 74
local DIM = Color3.fromRGB(20, 22, 28)
local MARK_COUNT = 8

export type View = {
	legendName: string,
	className: string,
	classColor: Color3,
	passiveName: string,
	tacticalName: string,
	tacticalCharges: number,
	tacticalMaxCharges: number,
	tacticalTimeLeft: number,
	tacticalCooldown: number,
	ultimateName: string,
	ultimateCharge: number,
	casting: boolean,
	marks: { number }, -- screen angles (radians, 0 = up) for passive direction marks
}

local function label(
	parent: Instance,
	name: string,
	size: UDim2,
	position: UDim2,
	textSize: number
): TextLabel
	local text = Instance.new("TextLabel")
	text.Name = name
	text.Size = size
	text.Position = position
	text.BackgroundTransparency = 1
	text.TextColor3 = Color3.new(1, 1, 1)
	text.TextStrokeTransparency = 0.5
	text.Font = Enum.Font.GothamBold
	text.TextSize = textSize
	text.Text = ""
	text.Parent = parent
	return text
end

type Box = { frame: Frame, fill: Frame, stroke: UIStroke, key: TextLabel, big: TextLabel, title: TextLabel }

local function box(parent: Instance, name: string, x: number): Box
	local frame = Instance.new("Frame")
	frame.Name = name
	frame.Size = UDim2.fromOffset(BOX, BOX)
	frame.Position = UDim2.new(0.5, x, 1, -BOX - 24)
	frame.BackgroundColor3 = DIM
	frame.BackgroundTransparency = 0.25
	frame.BorderSizePixel = 0
	frame.Parent = parent
	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0, 8)
	corner.Parent = frame
	local stroke = Instance.new("UIStroke")
	stroke.Thickness = 2
	stroke.Color = Color3.fromRGB(90, 94, 104)
	stroke.Parent = frame
	-- Fill that rises as the ability charges.
	local fill = Instance.new("Frame")
	fill.Name = "Fill"
	fill.AnchorPoint = Vector2.new(0, 1)
	fill.Position = UDim2.fromScale(0, 1)
	fill.Size = UDim2.fromScale(1, 0)
	fill.BackgroundColor3 = Color3.new(1, 1, 1)
	fill.BackgroundTransparency = 0.75
	fill.BorderSizePixel = 0
	fill.Parent = frame
	local fillCorner = corner:Clone()
	fillCorner.Parent = fill
	return {
		frame = frame,
		fill = fill,
		stroke = stroke,
		key = label(frame, "Key", UDim2.fromOffset(20, 16), UDim2.fromOffset(4, 2), 12),
		big = label(frame, "Big", UDim2.new(1, 0, 0, 30), UDim2.fromOffset(0, 18), 22),
		title = label(frame, "Title", UDim2.new(1, 0, 0, 14), UDim2.new(0, 0, 1, -16), 10),
	}
end

function AbilityHud.new(player: Player)
	local self = setmetatable({}, AbilityHud)
	local gui = Instance.new("ScreenGui")
	gui.Name = "AbilityHud"
	gui.ResetOnSpawn = false
	gui.IgnoreGuiInset = true
	gui.Parent = player:WaitForChild("PlayerGui")
	self._gui = gui

	self._tactical = box(gui, "Tactical", -BOX - 6)
	self._ultimate = box(gui, "Ultimate", 6)
	self._tactical.key.Text = "Q"
	self._ultimate.key.Text = "Z"

	local pips = Instance.new("Frame")
	pips.Name = "Pips"
	pips.BackgroundTransparency = 1
	pips.Size = UDim2.new(1, 0, 0, 8)
	pips.Position = UDim2.fromOffset(0, 48)
	pips.Parent = self._tactical.frame
	local layout = Instance.new("UIListLayout")
	layout.FillDirection = Enum.FillDirection.Horizontal
	layout.HorizontalAlignment = Enum.HorizontalAlignment.Center
	layout.Padding = UDim.new(0, 4)
	layout.Parent = pips
	self._pips = pips
	self._pipCount = 0

	self._title = label(gui, "Legend", UDim2.fromOffset(300, 20), UDim2.new(0.5, -150, 1, -BOX - 70), 16)
	self._subtitle = label(gui, "Passive", UDim2.fromOffset(300, 16), UDim2.new(0.5, -150, 1, -BOX - 50), 12)
	self._hint = label(gui, "Hint", UDim2.fromOffset(300, 14), UDim2.new(0.5, -150, 1, -18), 11)
	self._hint.TextTransparency = 0.35
	self._hint.Text = "Q tactical · Z ultimate · E pick up · L legends"

	self._toast = label(gui, "Toast", UDim2.fromOffset(400, 24), UDim2.new(0.5, -200, 1, -BOX - 110), 18)
	self._toast.TextColor3 = Color3.fromRGB(255, 120, 100)
	self._toastUntil = 0

	-- Direction marks around the crosshair (Lumen's passive).
	self._marks = {}
	for i = 1, MARK_COUNT do
		local mark = Instance.new("Frame")
		mark.Name = "Mark" .. i
		mark.AnchorPoint = Vector2.new(0.5, 0.5)
		mark.Size = UDim2.fromOffset(6, 16)
		mark.BackgroundColor3 = Color3.fromRGB(80, 170, 230)
		mark.BorderSizePixel = 0
		mark.Visible = false
		mark.Parent = gui
		self._marks[i] = mark
	end
	return self
end

function AbilityHud:toast(text: string)
	self._toast.Text = text
	self._toastUntil = os.clock() + 1.6
end

local function setPips(self, count: number, ready: number, color: Color3)
	if self._pipCount ~= count then
		for _, child in self._pips:GetChildren() do
			if child:IsA("Frame") then
				child:Destroy()
			end
		end
		for i = 1, count do
			local pip = Instance.new("Frame")
			pip.Name = "Pip" .. i
			pip.LayoutOrder = i
			pip.Size = UDim2.fromOffset(10, 6)
			pip.BorderSizePixel = 0
			pip.Parent = self._pips
		end
		self._pipCount = count
	end
	for _, child in self._pips:GetChildren() do
		if child:IsA("Frame") then
			local filled = child.LayoutOrder <= ready
			child.BackgroundColor3 = if filled then color else Color3.fromRGB(70, 72, 80)
		end
	end
end

function AbilityHud:update(view: View?)
	self._gui.Enabled = view ~= nil
	if not view then
		return
	end
	self._title.Text = string.format("%s  ·  %s", view.legendName, view.className)
	self._title.TextColor3 = view.classColor
	self._subtitle.Text = "Passive: " .. view.passiveName

	-- Tactical
	local tac = self._tactical
	tac.title.Text = view.tacticalName
	if view.tacticalCharges > 0 then
		tac.big.Text = if view.tacticalMaxCharges > 1 then tostring(view.tacticalCharges) else ""
		tac.stroke.Color = view.classColor
	else
		tac.big.Text = string.format("%d", math.ceil(view.tacticalTimeLeft))
		tac.stroke.Color = Color3.fromRGB(90, 94, 104)
	end
	local recharge = if view.tacticalCharges >= view.tacticalMaxCharges
		then 1
		else 1 - view.tacticalTimeLeft / math.max(view.tacticalCooldown, 0.01)
	tac.fill.Size = UDim2.fromScale(1, math.clamp(recharge, 0, 1))
	setPips(self, view.tacticalMaxCharges, view.tacticalCharges, view.classColor)

	-- Ultimate
	local ult = self._ultimate
	ult.title.Text = view.ultimateName
	if view.ultimateCharge >= 0.999 then
		ult.big.Text = "READY"
		ult.big.TextSize = 16
		ult.stroke.Color = view.classColor
	else
		ult.big.Text = string.format("%d%%", math.floor(view.ultimateCharge * 100))
		ult.big.TextSize = 22
		ult.stroke.Color = Color3.fromRGB(90, 94, 104)
	end
	ult.fill.Size = UDim2.fromScale(1, view.ultimateCharge)

	self._toast.Visible = os.clock() < self._toastUntil

	-- Passive direction marks.
	local camera = workspace.CurrentCamera
	local center = if camera then camera.ViewportSize / 2 else Vector2.new(400, 300)
	for i, mark in self._marks do
		local angle = view.marks[i]
		if angle then
			mark.Visible = true
			mark.Position = UDim2.fromOffset(center.X + math.sin(angle) * 70, center.Y - math.cos(angle) * 70)
			mark.Rotation = math.deg(angle)
		else
			mark.Visible = false
		end
	end
end

function AbilityHud:destroy()
	self._gui:Destroy()
end

return AbilityHud
