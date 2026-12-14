--[[
	UiScale

	One scale for every scaled HUD ScreenGui (spec 5.1):
	  Desktop / TenFoot: clamp(min(x / 1920, y / 1080), 0.80, 2.0) * user, then lowered
    (to 0.6 at most) in windows too small to give the layout a 1600 x 900 canvas
	  Compact (phone, tablet): clamp(base, 0.55, 1.0) * user, with the compact layout
	user = DL_UiScale clamped to 0.8 .. 1.25.

	UiScale.get() returns the current scale; UiScale.Changed fires when it or the
	preset changes. HudStyle.screenGui hooks its UIScale to this.
]]

local Players = game:GetService("Players")
local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")

local HudConfig = require(game:GetService("ReplicatedStorage").Shared.Hud.HudConfig)
local HudLayout = require(game:GetService("ReplicatedStorage").Shared.Ui.HudLayout)

local UiScale = {}

UiScale.UserMin = 0.8
UiScale.UserMax = 1.25
UiScale.CompactMin = 0.55
UiScale.CompactMax = 1.0
UiScale.TenFootTypeBoost = 1.25

-- Pure: scale for a viewport, preset and user factor.
function UiScale.compute(viewport: Vector2, preset: string, user: number?): number
	local base = math.min(viewport.X / HudConfig.ReferenceWidth, viewport.Y / HudConfig.ReferenceHeight)
	local factor = math.clamp(user or 1, UiScale.UserMin, UiScale.UserMax)
	if preset == "Compact" then
		return math.clamp(base, UiScale.CompactMin, UiScale.CompactMax) * factor
	end
	local scale = math.clamp(base, HudConfig.MinScale, HudConfig.MaxScale) * factor
	-- Small windows: keep at least the minimum canvas so the corners never collide.
	local fit = math.min(viewport.X / HudConfig.MinCanvasWidth, viewport.Y / HudConfig.MinCanvasHeight)
	return math.max(math.min(scale, fit), math.min(scale, HudConfig.FitFloorScale))
end

local changedEvent = Instance.new("BindableEvent")
UiScale.Changed = changedEvent.Event

local current = 1
local currentPreset = "Desktop"
local started = false

local function detectPreset(player: Player): string
	local displaySize: string? = nil
	local gui = player:FindFirstChildOfClass("PlayerGui")
	if gui then
		local ok, value = pcall(function()
			return (gui :: any).ViewportDisplaySize
		end)
		if ok and value then
			displaySize = value.Name
		end
	end
	local touchOnly = UserInputService.TouchEnabled and not UserInputService.KeyboardEnabled
	return HudLayout.presetFor(displaySize, touchOnly)
end

local function refresh()
	local camera = Workspace.CurrentCamera
	local player = Players.LocalPlayer
	if not camera or not player then
		return
	end
	local user = player:GetAttribute("DL_UiScale")
	local preset = detectPreset(player)
	local scale = UiScale.compute(camera.ViewportSize, preset, if type(user) == "number" then user else 1)
	if math.abs(scale - current) > 1e-4 or preset ~= currentPreset then
		current = scale
		currentPreset = preset
		changedEvent:Fire(scale, preset)
	end
end

function UiScale.get(): number
	UiScale.start()
	return current
end

function UiScale.preset(): string
	UiScale.start()
	return currentPreset
end

-- Canvas size in design pixels (viewport / scale).
function UiScale.canvas(): Vector2
	local camera = Workspace.CurrentCamera
	local viewport = if camera then camera.ViewportSize else Vector2.new(1920, 1080)
	return viewport / UiScale.get()
end

function UiScale.start()
	if started then
		return
	end
	local player = Players.LocalPlayer
	if not player then
		return
	end
	started = true
	player:GetAttributeChangedSignal("DL_UiScale"):Connect(refresh)
	local function watchCamera()
		local camera = Workspace.CurrentCamera
		if camera then
			camera:GetPropertyChangedSignal("ViewportSize"):Connect(refresh)
		end
		refresh()
	end
	Workspace:GetPropertyChangedSignal("CurrentCamera"):Connect(watchCamera)
	watchCamera()
end

return UiScale
