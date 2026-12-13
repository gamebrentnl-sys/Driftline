--[[
	HudVisibility

	The one place that decides whether the in-play HUD is shown (spec 7.11).
	Every HUD ScreenGui registers with register(gui, layer). The HUD layers
	(Hud, HudFront, Prompts, Toasts) hide when any of:
	  - the frontend PresentationGate is active (menu stage, lineup)
	  - LocalPlayer attribute DL_PhotoMode is true
	  - loading is not done (DL_LoadingDone ~= true; given up after GiveUpSeconds)
	  - the frontend end screen is up (DL_FrontendEndScreen)
	  - DL_MenuOpen: only HudFront and Prompts hide (corners stay).
	Other layers are left alone.
]]

local Players = game:GetService("Players")

local UiTheme = require(game:GetService("ReplicatedStorage").Shared.Ui.UiTheme)

local HudVisibility = {}

HudVisibility.GiveUpSeconds = 30 -- a stuck loading screen must never hide the HUD for good
HudVisibility.MenuHiddenLayers = { [UiTheme.Layer.HudFront] = true, [UiTheme.Layer.Prompts] = true }

type Entry = { gui: ScreenGui, layer: number, hidden: boolean, applying: boolean }

local entries: { Entry } = {}
local startedAt = os.clock()
local listening = false

-- Pure decision, so it can be tested: is a gui on `layer` shown under `state`?
-- state: { presentation, photoMode, loadingDone, endScreen, menuOpen }
function HudVisibility.shouldShow(layer: number, state: { [string]: boolean }): boolean
	if not UiTheme.HudLayers[layer] then
		return true
	end
	if state.presentation or state.photoMode or state.endScreen or not state.loadingDone then
		return false
	end
	if state.menuOpen and HudVisibility.MenuHiddenLayers[layer] then
		return false
	end
	return true
end

local function currentState(): { [string]: boolean }
	local player = Players.LocalPlayer
	local function flag(name: string): boolean
		return player ~= nil and player:GetAttribute(name) == true
	end
	local HudStyle = require(script.Parent.Parent.Hud.HudStyle)
	return {
		presentation = HudStyle.presentationActive(),
		photoMode = flag("DL_PhotoMode"),
		loadingDone = flag("DL_LoadingDone") or os.clock() - startedAt > HudVisibility.GiveUpSeconds,
		endScreen = flag("DL_FrontendEndScreen"),
		menuOpen = flag("DL_MenuOpen"),
	}
end

-- Only ever forces a gui off and later restores it; a module that disables its
-- own gui (spectate, for example) keeps control of that.
local function apply(entry: Entry, show: boolean)
	entry.applying = true
	if not show and entry.gui.Enabled then
		entry.gui.Enabled = false
		entry.hidden = true
	elseif show and entry.hidden then
		entry.gui.Enabled = true
		entry.hidden = false
	elseif not show and entry.hidden then
		entry.gui.Enabled = false -- something re-enabled it while the HUD is hidden
	end
	entry.applying = false
end

function HudVisibility.refresh()
	local state = currentState()
	for i = #entries, 1, -1 do
		local entry = entries[i]
		if not entry.gui:IsDescendantOf(game) and entry.gui.Parent == nil then
			table.remove(entries, i)
		else
			apply(entry, HudVisibility.shouldShow(entry.layer, state))
		end
	end
end

local function listen()
	if listening then
		return
	end
	listening = true
	local player = Players.LocalPlayer
	for _, name in { "DL_PhotoMode", "DL_LoadingDone", "DL_FrontendEndScreen", "DL_MenuOpen" } do
		player:GetAttributeChangedSignal(name):Connect(HudVisibility.refresh)
	end
	local HudStyle = require(script.Parent.Parent.Hud.HudStyle)
	local gate = HudStyle.presentationGate()
	local changed = gate and gate.Changed
	if
		changed and (typeof(changed) == "RBXScriptSignal" or (type(changed) == "table" and changed.Connect))
	then
		changed:Connect(HudVisibility.refresh)
	end
	-- The loading timeout has no event: check once after it.
	task.delay(HudVisibility.GiveUpSeconds + 0.5, HudVisibility.refresh)
end

function HudVisibility.register(gui: ScreenGui, layer: number)
	local entry: Entry = { gui = gui, layer = layer, hidden = false, applying = false }
	table.insert(entries, entry)
	gui:GetPropertyChangedSignal("Enabled"):Connect(function()
		if
			not entry.applying
			and entry.gui.Enabled
			and (entry.hidden or not HudVisibility.shouldShow(layer, currentState()))
		then
			apply(entry, false)
		end
	end)
	listen()
	HudVisibility.refresh()
end

return HudVisibility
