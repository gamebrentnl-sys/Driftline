--[[
	MarkerPlan

	Pure planning of how many gameplay markers each location gets (full-map
	section 7.1) and a deterministic way to pick positions inside a set of
	rectangular "spaces" (buildings, yards, roofs). The server's Markers and
	Greybox code place real Parts from this; the Lune tests check the counts.
]]

local MarkerPlan = {}

export type Counts = {
	floor: number,
	bins: number,
	racks: number,
	beacons: number,
	consoles: number,
	survey: number,
}

-- Ranges from full-map section 7.1 (the spec lets builders go +-15%).
MarkerPlan.Ranges = {
	Major = {
		floor = { 45, 60 },
		bins = { 6, 8 },
		racks = { 2, 2 },
		beacons = { 1, 1 },
		consoles = { 1, 1 },
		survey = { 1, 1 },
	},
	Medium = {
		floor = { 30, 40 },
		bins = { 4, 5 },
		racks = { 1, 1 },
		beacons = { 1, 1 },
		consoles = { 0, 1 },
		survey = { 1, 1 },
	},
	Minor = {
		floor = { 14, 20 },
		bins = { 2, 3 },
		racks = { 0, 0 },
		beacons = { 1, 1 },
		consoles = { 0, 0 },
		survey = { 0, 1 },
	},
	Camp = {
		floor = { 5, 8 },
		bins = { 1, 1 },
		racks = { 0, 0 },
		beacons = { 0, 1 },
		consoles = { 0, 0 },
		survey = { 0, 0 },
	},
}

-- Medium locations that carry a ring console, and Minor ones that carry a survey beacon.
MarkerPlan.ConsoleNames = { ["Low Line Station"] = true, ["Gannet Point"] = true }
MarkerPlan.SurveyMinor = { ["Relay Ridge"] = true }

-- Camps that get a respawn beacon (every second camp).
MarkerPlan.BeaconCamps = { C2 = true, C4 = true, C6 = true, C8 = true, C10 = true, C12 = true }

local function pick(range: { number }, roll: number): number
	return range[1] + math.floor(roll * (range[2] - range[1] + 1))
end

-- Counts for a location (class: Major / Medium / Minor) or a camp (class "Camp").
function MarkerPlan.counts(class: string, name: string, roll: number): Counts
	local r = MarkerPlan.Ranges[class]
	local counts: Counts = {
		floor = pick(r.floor, roll),
		bins = pick(r.bins, (roll * 7.31) % 1),
		racks = pick(r.racks, 0),
		beacons = r.beacons[2],
		consoles = r.consoles[2],
		survey = r.survey[2],
	}
	if class == "Medium" then
		counts.consoles = if MarkerPlan.ConsoleNames[name] then 1 else 0
	elseif class == "Minor" then
		counts.survey = if MarkerPlan.SurveyMinor[name] then 1 else 0
	elseif class == "Camp" then
		counts.beacons = if MarkerPlan.BeaconCamps[name] then 1 else 0
	end
	return counts
end

-- Deterministic seed from a name.
function MarkerPlan.seed(name: string): number
	local seed = 17
	for i = 1, #name do
		seed = (seed * 31 + string.byte(name, i)) % 2147483629
	end
	return seed
end

return MarkerPlan
