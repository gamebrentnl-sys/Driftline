--[[
	RangeSettings

	Schema, defaults and validation of the range's settings (docs/specs/firing-range.md
	7.3). Pure: the server validates every client request with it, the client
	builds the console from it.

	Shared keys are decided by the range leader and apply to everyone in the
	range; personal keys live on the local player only (DL_Range* attributes)
	and the server never accepts them. All values are enum names (strings), so
	validation is a table lookup and no number from the client is ever trusted.
]]

local RangeSettings = {}

export type Entry = {
	key: string,
	values: { string },
	default: string,
	shared: boolean,
	label: string,
	section: string, -- "Dummies", "Targets" or "You"
	developerOnly: boolean?,
}

local TIERS = { "Preset", "0", "1", "2", "3", "4", "5" }

-- Order is the order of the console rows.
RangeSettings.List = {
	{
		key = "LaneMode",
		values = { "Still", "Strafe", "Random" },
		default = "Still",
		shared = true,
		label = "Lane movement",
		section = "Dummies",
	},
	{
		key = "YardMode",
		values = { "Still", "Strafe", "Random" },
		default = "Strafe",
		shared = true,
		label = "Yard movement",
		section = "Dummies",
	},
	{
		key = "StrafeSpeed",
		values = { "Walk", "Run", "Random" },
		default = "Run",
		shared = true,
		label = "Strafe speed",
		section = "Dummies",
	},
	{
		key = "Intervals",
		values = { "Fixed", "Random" },
		default = "Random",
		shared = true,
		label = "Direction changes",
		section = "Dummies",
	},
	{
		key = "LaneTier",
		values = TIERS,
		default = "Preset",
		shared = true,
		label = "Lane shield",
		section = "Dummies",
	},
	{
		key = "YardTier",
		values = TIERS,
		default = "Preset",
		shared = true,
		label = "Yard shield",
		section = "Dummies",
	},
	{
		key = "Respawn",
		values = { "On", "Off" },
		default = "On",
		shared = true,
		label = "Respawn",
		section = "Dummies",
	},
	{
		key = "TargetSpeed",
		values = { "Off", "Slow", "Fast", "Random" },
		default = "Slow",
		shared = true,
		label = "Target speed",
		section = "Targets",
	},
	{
		key = "HitMarkers",
		values = { "On", "Off" },
		default = "On",
		shared = false,
		label = "Hit markers",
		section = "Targets",
	},
	{
		key = "InfiniteAmmo",
		values = { "On", "Off" },
		default = "On",
		shared = false, -- your own ammo: sent as RangeAction InfiniteOn / InfiniteOff
		label = "Infinite ammo",
		section = "You",
	},
	{
		key = "DynamicStats",
		values = { "On", "Off" },
		default = "On",
		shared = false,
		label = "Dynamic stats",
		section = "You",
	},
	{
		key = "DebugOverlay",
		values = { "On", "Off" },
		default = "Off",
		shared = false,
		label = "Debug overlay",
		section = "You",
		developerOnly = true,
	},
} :: { Entry }

local byKey: { [string]: Entry } = {}
for _, entry in RangeSettings.List do
	byKey[entry.key] = entry
end
RangeSettings.byKey = byKey

-- Attribute names. Shared state lives on ReplicatedStorage.DriftlineRange
-- (Range_<Key>); personal state on the local player (DL_Range<Key>).
RangeSettings.SharedPrefix = "Range_"
RangeSettings.PersonalPrefix = "DL_Range"
RangeSettings.LeaderAttribute = "Range_Leader"

function RangeSettings.sharedAttribute(key: string): string
	return RangeSettings.SharedPrefix .. key
end

function RangeSettings.personalAttribute(key: string): string
	return RangeSettings.PersonalPrefix .. key
end

function RangeSettings.has(key: any): boolean
	return type(key) == "string" and byKey[key] ~= nil
end

function RangeSettings.isShared(key: any): boolean
	return type(key) == "string" and byKey[key] ~= nil and byKey[key].shared
end

-- True when `value` is one of the key's allowed names.
function RangeSettings.isValid(key: any, value: any): boolean
	if type(key) ~= "string" or type(value) ~= "string" then
		return false
	end
	local entry = byKey[key]
	return entry ~= nil and table.find(entry.values, value) ~= nil
end

-- A fresh table of every shared key at its default.
function RangeSettings.sharedDefaults(): { [string]: string }
	local result = {}
	for _, entry in RangeSettings.List do
		if entry.shared then
			result[entry.key] = entry.default
		end
	end
	return result
end

function RangeSettings.personalDefaults(): { [string]: string }
	local result = {}
	for _, entry in RangeSettings.List do
		if not entry.shared then
			result[entry.key] = entry.default
		end
	end
	return result
end

--[[
	Shared settings as the dummy engine wants them: tier overrides become
	numbers ("Preset" stays "Preset"), everything else stays a name.
]]
function RangeSettings.forDummies(values: { [string]: string }): { [string]: any }
	local result: { [string]: any } = {}
	for _, key in { "LaneMode", "YardMode", "StrafeSpeed", "Intervals", "Respawn" } do
		result[key] = values[key]
	end
	for _, key in { "LaneTier", "YardTier" } do
		local value = values[key]
		result[key] = if value == nil or value == "Preset" then "Preset" else tonumber(value)
	end
	return result
end

-- A short line for the feed, e.g. "Dummies: Strafe · Run".
function RangeSettings.describe(key: string, value: string): string
	local entry = byKey[key]
	return string.format("%s: %s", if entry then entry.label else key, value)
end

return RangeSettings
