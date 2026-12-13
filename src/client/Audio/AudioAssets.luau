--[[
	AudioAssets (client)

	Turns a sound file name ("wpn_kestrel_fire_01") into a Roblox asset id.

	Sources, first match wins:
	  1. Shared.Audio.AudioAssetIds (manual table)
	  2. ReplicatedStorage.DriftlineAudio: any descendant named after the file
	     that is a Sound (SoundId), an AudioPlayer (Asset) or a StringValue
	     (Value). This is where the import steps in docs/AUDIO.md put them.

	A sound that has no id of its own is looked up in its sound sheet
	(AudioSheets): then the sheet's id plus where the sound starts and how
	long it is come back, and the engine plays just that part of the sheet.

	Missing files resolve to nil and the cue stays silent. The folder is
	watched, so sounds added while the game runs start working right away.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local AudioAssetIds = require(ReplicatedStorage.Shared.Audio.AudioAssetIds)
local AudioSheets = require(ReplicatedStorage.Shared.Audio.AudioSheets)

local AudioAssets = {}

local FOLDER_NAME = "DriftlineAudio"

local fromFolder: { [string]: string } = {}
local warned: { [string]: boolean } = {}

local function idOf(instance: Instance): string?
	local id: any = nil
	if instance:IsA("Sound") then
		id = instance.SoundId
	elseif instance:IsA("AudioPlayer") then
		id = (instance :: any).Asset
	elseif instance:IsA("StringValue") then
		id = instance.Value
	end
	if type(id) == "string" and id ~= "" then
		if string.match(id, "^%d+$") then
			return "rbxassetid://" .. id
		end
		return id
	end
	return nil
end

-- Asset Manager inserts are named like the file; strip a trailing ".ogg" just
-- in case.
local function keyOf(name: string): string
	return (string.gsub(string.lower(name), "%.ogg$", ""))
end

local addedCallbacks: { () -> () } = {}

local function add(instance: Instance)
	local id = idOf(instance)
	if id then
		fromFolder[keyOf(instance.Name)] = id
		for _, callback in addedCallbacks do
			task.spawn(callback)
		end
	end
end

-- Called whenever a new file shows up in the folder (for preloading).
function AudioAssets.onAdded(callback: () -> ())
	table.insert(addedCallbacks, callback)
end

function AudioAssets.start()
	local function watch(folder: Instance)
		for _, child in folder:GetDescendants() do
			add(child)
		end
		folder.DescendantAdded:Connect(add)
	end
	local folder = ReplicatedStorage:FindFirstChild(FOLDER_NAME)
	if folder then
		watch(folder)
	else
		ReplicatedStorage.ChildAdded:Connect(function(child)
			if child.Name == FOLDER_NAME then
				watch(child)
			end
		end)
	end
end

local function directId(name: string): string?
	local manual = AudioAssetIds[name]
	if type(manual) == "string" and manual ~= "" then
		return manual
	end
	return fromFolder[name]
end

-- Returns (assetId, regionStart, regionLength); the region is nil for a
-- sound uploaded on its own.
function AudioAssets.resolve(name: string): (string?, number?, number?)
	local id = directId(name)
	if id then
		return id, nil, nil
	end
	local region = AudioSheets[name]
	if region then
		local sheetId = directId(region[1])
		if sheetId then
			return sheetId, region[2], region[3]
		end
	end
	return nil, nil, nil
end

-- One warning per missing file in Studio, so imports can be checked.
function AudioAssets.noteMissing(name: string)
	if warned[name] then
		return
	end
	warned[name] = true
	if game:GetService("RunService"):IsStudio() then
		print("[Audio] no asset yet for " .. name .. " (silent until imported, see docs/AUDIO.md)")
	end
end

function AudioAssets.report(names: { string }): (number, { string })
	local found, missing = 0, {}
	for _, name in names do
		if AudioAssets.resolve(name) then
			found += 1
		else
			table.insert(missing, name)
		end
	end
	return found, missing
end

return AudioAssets
