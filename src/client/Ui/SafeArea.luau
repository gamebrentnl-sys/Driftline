--[[
	SafeArea

	Edge margins and the Roblox top bar band, in canvas pixels (spec 5.3).
	GuiService.TopbarInset (screen pixels) is read live and the result is
	recomputed when it, the viewport or the scale changes. The inset can be 0
	on the first frame, so it is re-read when it becomes non-zero.
]]

local GuiService = game:GetService("GuiService")
local Workspace = game:GetService("Workspace")

local UiTheme = require(game:GetService("ReplicatedStorage").Shared.Ui.UiTheme)
local UiScale = require(script.Parent.UiScale)

local SafeArea = {}

local changedEvent = Instance.new("BindableEvent")
SafeArea.Changed = changedEvent.Event

local EDGE = UiTheme.Space.Edge

-- Pure: build the safe-area table from a TopbarInset rect (screen px) and a scale.
function SafeArea.fromInset(
	insetMinX: number,
	insetMaxX: number,
	insetBottom: number,
	scale: number,
	viewportX: number
)
	local s = math.max(scale, 0.01)
	return {
		left = EDGE,
		top = EDGE,
		right = EDGE,
		bottom = EDGE,
		topbar = {
			-- Roblox controls occupy x < Min.X (left cluster) and x > Max.X (right cluster).
			minX = insetMinX / s,
			maxX = if insetMaxX > 0 then insetMaxX / s else viewportX / s,
			bottom = insetBottom / s,
		},
	}
end

function SafeArea.get()
	local inset = GuiService.TopbarInset
	local camera = Workspace.CurrentCamera
	local viewportX = if camera then camera.ViewportSize.X else 1920
	return SafeArea.fromInset(inset.Min.X, inset.Max.X, inset.Max.Y, UiScale.get(), viewportX)
end

local started = false

function SafeArea.start()
	if started then
		return
	end
	started = true
	local function fire()
		changedEvent:Fire(SafeArea.get())
	end
	GuiService:GetPropertyChangedSignal("TopbarInset"):Connect(fire)
	UiScale.Changed:Connect(fire)
end

return SafeArea
