--[[
	Settings

	The player's settings: what they are, their defaults, and how each one is
	applied. Values are written as attributes on the LocalPlayer (DL_*), which
	is how the HUD, camera, frontend and other systems read them, so every
	system sees the same value and nothing has to require this module.

	Applied here directly:
	  DL_FieldOfView   -> MovementConfig.BaseFieldOfView (and MaxFieldOfView),
	                      which the camera and aim-down-sights both use.
	  Audio sliders    -> Shared.Audio.AudioSettings, when that module exists.

	Settings last for the session (they are not saved between visits yet).
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local MovementConfig = require(ReplicatedStorage.Shared.MovementConfig)

local Settings = {}

export type Definition = {
	id: string,
	label: string,
	description: string?,
	kind: "toggle" | "slider" | "picker",
	default: any,
	min: number?,
	max: number?,
	step: number?,
	options: { string }?,
	format: ((number) -> string)?,
	apply: ((any) -> ())?,
}

export type Section = { title: string, items: { Definition } }

local BASE_FOV = MovementConfig.BaseFieldOfView
local FOV_HEADROOM = MovementConfig.MaxFieldOfView - MovementConfig.BaseFieldOfView

local function percent(v: number): string
	return string.format("%d%%", math.floor(v * 100 + 0.5))
end

local function optionalModule(path: { string }): any
	local node: Instance? = ReplicatedStorage
	for _, name in path do
		node = node and node:FindFirstChild(name)
	end
	if node and node:IsA("ModuleScript") then
		local ok, result = pcall(require, node)
		if ok then
			return result
		end
	end
	return nil
end

-- Sections in display order. Built on demand so optional systems that load
-- later (audio, graphics choice) are picked up.
function Settings.sections(): { Section }
	local sections: { Section } = {
		{
			title = "Interface",
			items = {
				{
					id = "DL_UiScale",
					label = "HUD size",
					description = "Scales every HUD panel",
					kind = "slider",
					default = 1,
					min = 0.8,
					max = 1.25,
					step = 0.05,
					format = percent,
				},
				{
					id = "DL_HudOpacity",
					label = "HUD opacity",
					description = "How solid the HUD panels are",
					kind = "slider",
					default = 1,
					min = 0.6,
					max = 1,
					step = 0.05,
					format = percent,
				},
				{
					id = "DL_ButtonHints",
					label = "Button hints",
					description = "Key labels on HUD elements",
					kind = "toggle",
					default = true,
				},
				{
					id = "DL_VitalsNumbers",
					label = "Health and shield numbers",
					kind = "toggle",
					default = false,
				},
				{
					id = "DL_KillFeed",
					label = "Kill feed",
					kind = "toggle",
					default = true,
				},
				{
					id = "DL_DamageNumbers",
					label = "Damage numbers",
					description = "Stacking sums hits near the crosshair",
					kind = "picker",
					default = "Stacking",
					options = { "Stacking", "Floating", "Both", "Off" },
				},
				{
					id = "DL_PromptStyle",
					label = "Interaction prompts",
					description = "Compact shows the key and action only",
					kind = "picker",
					default = "Default",
					options = { "Default", "Compact" },
				},
				{
					id = "DL_MinimapRotate",
					label = "Rotating minimap",
					description = "Off keeps north up",
					kind = "toggle",
					default = true,
				},
				{
					id = "DL_ShowCompass",
					label = "Compass",
					kind = "toggle",
					default = true,
				},
			},
		},
		{
			title = "Communication",
			items = {
				{
					id = "DL_PingScale",
					label = "Ping marker size",
					kind = "slider",
					default = 1,
					min = 0.75,
					max = 1.5,
					step = 0.05,
					format = percent,
				},
				{
					id = "DL_PingVoice",
					label = "Ping voice lines",
					description = "Spoken lines when a squadmate pings (text always shows)",
					kind = "toggle",
					default = true,
				},
				{
					id = "DL_PingFeed",
					label = "Ping text feed",
					kind = "toggle",
					default = true,
				},
				{
					id = "DL_PingBeam",
					label = "Ping light beam",
					description = "A beam of light at location pings",
					kind = "toggle",
					default = true,
				},
			},
		},
		{
			title = "Camera",
			items = {
				{
					id = "DL_FieldOfView",
					label = "Field of view",
					description = "Vertical degrees (80 is about 110 wide on 16:9)",
					kind = "slider",
					default = BASE_FOV,
					min = 65,
					max = 90,
					step = 1,
					format = function(v)
						return tostring(math.floor(v + 0.5))
					end,
					apply = function(v)
						MovementConfig.BaseFieldOfView = v
						MovementConfig.MaxFieldOfView = v + FOV_HEADROOM
					end,
				},
			},
		},
		{
			title = "Accessibility",
			items = {
				{
					id = "DL_ColorblindMode",
					label = "Colour-blind mode",
					description = "Changes squad, danger, success and ammo colours",
					kind = "picker",
					default = "Off",
					options = { "Off", "Protanopia", "Deuteranopia", "Tritanopia" },
				},
				{
					id = "DL_ReducedFlashes",
					label = "Reduce flashes",
					description = "Softer hit flashes, no pulsing low-health edge",
					kind = "toggle",
					default = false,
				},
				{
					id = "DL_ReducedMotion",
					label = "Reduce camera motion",
					description = "Less head bob, tilt and landing dip",
					kind = "toggle",
					default = false,
				},
				{
					id = "DL_ReducedCinematics",
					label = "Reduce cinematic cameras",
					description = "Shorter menu and intro camera moves",
					kind = "toggle",
					default = false,
				},
			},
		},
	}

	-- Graphics quality, only when the graphics system accepts a player choice.
	local quality = optionalModule({ "Shared", "Graphics", "GraphicsQuality" })
	if quality and quality.SupportsPlayerChoice == true and type(quality.Order) == "table" then
		local options = { "Auto" }
		for _, name in quality.Order do
			table.insert(options, name)
		end
		table.insert(sections, 2, {
			title = "Graphics",
			items = {
				{
					id = "DL_GraphicsQuality",
					label = "Quality preset",
					description = "Auto follows your Roblox graphics level",
					kind = "picker",
					default = "Auto",
					options = options,
				},
			},
		})
	end

	-- Audio volumes, from the audio system when it exists.
	local audio = optionalModule({ "Shared", "Audio", "AudioSettings" })
	if audio and type(audio.Categories) == "table" and type(audio.get) == "function" then
		local items = {}
		for _, category in audio.Categories do
			local id = category.id
			table.insert(
				items,
				{
					id = "DL_Volume_" .. id,
					label = category.label or id,
					kind = "slider",
					default = audio.get(id),
					min = 0,
					max = 1,
					step = 0.05,
					format = percent,
					apply = function(v)
						pcall(audio.set, id, v)
						local player = Players.LocalPlayer
						if id == "Music" then
							player:SetAttribute("DL_MusicVolume", v)
						elseif id == "Master" then
							player:SetAttribute("DL_SfxVolume", v)
						end
					end,
				} :: Definition
			)
		end
		table.insert(sections, { title = "Audio", items = items })
	end
	return sections
end

function Settings.get(definition: Definition): any
	local value = Players.LocalPlayer:GetAttribute(definition.id)
	if value == nil then
		return definition.default
	end
	return value
end

function Settings.set(definition: Definition, value: any)
	Players.LocalPlayer:SetAttribute(definition.id, value)
	if definition.apply then
		definition.apply(value)
	end
end

function Settings.reset()
	for _, section in Settings.sections() do
		for _, definition in section.items do
			Settings.set(definition, definition.default)
		end
	end
end

return Settings
