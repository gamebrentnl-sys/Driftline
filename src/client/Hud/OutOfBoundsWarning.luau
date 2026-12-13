--[[
	OutOfBoundsWarning

	A centred warning "RETURN TO THE COMBAT AREA  15" that counts down while the
	server has started an out-of-bounds timer on your character (character
	attribute DriftlineOOBUntil = server time when you are eliminated). The
	server decides everything; this only shows it.
]]

local HudStyle = require(script.Parent.HudStyle)

local COLORS = HudStyle.Colors

local OutOfBoundsWarning = {}
OutOfBoundsWarning.__index = OutOfBoundsWarning

function OutOfBoundsWarning.new(gui: Instance)
	local self = setmetatable({}, OutOfBoundsWarning)
	self._label = HudStyle.text(gui, {
		Name = "OutOfBoundsWarning",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.28),
		Size = UDim2.fromOffset(520, 44),
		TextSize = 30,
		FontFace = HudStyle.font(Enum.FontWeight.Bold),
		TextColor3 = COLORS.Red,
		TextStrokeTransparency = 0.4,
		Visible = false,
	})
	return self
end

-- deadline: the DriftlineOOBUntil attribute of your character (nil when you are inside).
function OutOfBoundsWarning:update(deadline: any, now: number)
	if type(deadline) ~= "number" then
		self._label.Visible = false
		return
	end
	self._label.Visible = true
	self._label.Text = string.format("RETURN TO THE COMBAT AREA  %d", math.max(math.ceil(deadline - now), 0))
end

return OutOfBoundsWarning
