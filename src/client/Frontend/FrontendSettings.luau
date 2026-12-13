--[[
	FrontendSettings

	Reads the player's presentation and accessibility settings. The settings
	menu (HUD/UI thread) owns the values and writes them as attributes on the
	local player; this module only reads them, with safe defaults:

	  DL_ReducedMotion     bool   no camera drift, no turntables, cuts instead of moves
	  DL_ReducedFlashes    bool   no bright pulses or flares in menus and intros
	  DL_ReducedCinematics bool   skip intros, flythroughs and depth of field
	  DL_UiScale           number 1 = 100% (clamped 0.7 .. 1.5)
	  DL_MusicVolume       number 0 .. 1 (read by the audio system)
	  DL_SfxVolume         number 0 .. 1 (read by the audio system)

	Roblox's own "Reduced Motion" accessibility setting (GuiService) also turns
	on reduced motion.
]]

local GuiService = game:GetService("GuiService")
local Players = game:GetService("Players")

local FrontendSettings = {}

local changed = Instance.new("BindableEvent")
FrontendSettings.Changed = changed.Event

-- LocalPlayer is read lazily so this module also loads outside a live client
-- (the unit tests require every module).
local function localPlayer(): Player?
	return Players.LocalPlayer
end

local NAMES = {
	DL_ReducedMotion = true,
	DL_ReducedFlashes = true,
	DL_ReducedCinematics = true,
	DL_UiScale = true,
}

local player = localPlayer()
if player then
	player.AttributeChanged:Connect(function(name)
		if NAMES[name] then
			changed:Fire(name)
		end
	end)
end

local function attribute(name: string): any
	local p = localPlayer()
	return if p then p:GetAttribute(name) else nil
end

local function robloxReducedMotion(): boolean
	local ok, value = pcall(function()
		return (GuiService :: any).ReducedMotionEnabled
	end)
	return ok and value == true
end

pcall(function()
	GuiService:GetPropertyChangedSignal("ReducedMotionEnabled" :: any):Connect(function()
		changed:Fire("DL_ReducedMotion")
	end)
end)

function FrontendSettings.reducedMotion(): boolean
	return attribute("DL_ReducedMotion") == true or robloxReducedMotion()
end

function FrontendSettings.reducedFlashes(): boolean
	return attribute("DL_ReducedFlashes") == true
end

function FrontendSettings.reducedCinematics(): boolean
	return attribute("DL_ReducedCinematics") == true
end

function FrontendSettings.uiScale(): number
	local value = attribute("DL_UiScale")
	if type(value) ~= "number" then
		return 1
	end
	return math.clamp(value, 0.7, 1.5)
end

-- Adds a UIScale to a ScreenGui's root frame and keeps it in sync with the
-- interface scale setting and the screen size (smaller screens scale down a
-- little so layouts made for 1080p still fit).
function FrontendSettings.bindScale(root: GuiObject): UIScale
	local scale = Instance.new("UIScale")
	scale.Parent = root
	local function update()
		local camera = workspace.CurrentCamera
		local viewport = if camera then camera.ViewportSize else Vector2.new(1920, 1080)
		local fit = math.clamp(math.min(viewport.X / 1600, viewport.Y / 900), 0.62, 1.25)
		scale.Scale = fit * FrontendSettings.uiScale()
	end
	update()
	FrontendSettings.Changed:Connect(update)
	local camera = workspace.CurrentCamera
	if camera then
		camera:GetPropertyChangedSignal("ViewportSize"):Connect(update)
	end
	return scale
end

return FrontendSettings
