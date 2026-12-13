--[[
	AudioSettings

	Player volume settings per category (the sliders in the settings menu).
	Client only. The settings menu owns persistence: it can save export() and
	give it back to import() on the next join.

	  local AudioSettings = require(ReplicatedStorage.Shared.Audio.AudioSettings)
	  for _, category in AudioSettings.Categories do  -- { id, label }
	      slider(category.label, AudioSettings.get(category.id), function(v)
	          AudioSettings.set(category.id, v)
	      end)
	  end
	  AudioSettings.Changed:Connect(function(id, value) ... end)
]]

local AudioConfig = require(script.Parent.AudioConfig)

local AudioSettings = {}

export type Category = { id: string, label: string }

AudioSettings.Categories = {} :: { Category }

local values: { [string]: number } = {}
local defaults: { [string]: number } = {}
local mixes: { [string]: number } = {}
for _, category in AudioConfig.Categories do
	table.insert(AudioSettings.Categories, { id = category.id, label = category.label })
	values[category.id] = category.default
	defaults[category.id] = category.default
	mixes[category.id] = category.mix
end

-- Minimal signal (no dependency on Packages).
local callbacks: { (string, number) -> () } = {}
AudioSettings.Changed = {
	Connect = function(_self, callback: (string, number) -> ())
		table.insert(callbacks, callback)
		return {
			Disconnect = function()
				local index = table.find(callbacks, callback)
				if index then
					table.remove(callbacks, index)
				end
			end,
		}
	end,
}

local function fire(id: string, value: number)
	for _, callback in table.clone(callbacks) do
		task.spawn(callback, id, value)
	end
end

function AudioSettings.get(id: string): number
	return values[id] or 1
end

function AudioSettings.set(id: string, value: number)
	if values[id] == nil or type(value) ~= "number" or value ~= value then
		return
	end
	value = math.clamp(value, 0, 1)
	if values[id] == value then
		return
	end
	values[id] = value
	fire(id, value)
end

function AudioSettings.reset()
	for id, value in defaults do
		AudioSettings.set(id, value)
	end
end

-- Slider value times the fixed mix trim, as linear gain. Sliders feel more
-- even with a squared curve (perceived loudness is roughly logarithmic).
function AudioSettings.gain(id: string): number
	local slider = values[id] or 1
	return slider * slider * (mixes[id] or 1)
end

function AudioSettings.export(): { [string]: number }
	return table.clone(values)
end

function AudioSettings.import(saved: any)
	if type(saved) ~= "table" then
		return
	end
	for id, value in saved do
		if type(id) == "string" and type(value) == "number" then
			AudioSettings.set(id, value)
		end
	end
end

return AudioSettings
