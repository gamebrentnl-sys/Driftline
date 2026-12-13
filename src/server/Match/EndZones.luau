--[[
	EndZones (server)

	Picks the final circle of a match from MapLayout.EndZones and builds the ring
	schedule backwards from it (Apex-style, see RingMath.buildScheduleBackward).
	Falls back to nil when there are no zones or no valid chain, so MatchService
	can use the old forward schedule.

	Debug: Workspace attribute DriftlineForceEndZone (a number 1-36) forces a zone.
	Output prints the chosen zone each match.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local MapConfig = require(ReplicatedStorage.Shared.Map.MapConfig)
local MapHeight = require(ReplicatedStorage.Shared.Map.MapHeight)
local MapLayout = require(ReplicatedStorage.Shared.Map.MapLayout)
local MatchConfig = require(ReplicatedStorage.Shared.Match.MatchConfig)
local RingMath = require(ReplicatedStorage.Shared.Match.RingMath)

local EndZones = {}

local JITTER = 25 -- studs the final point may move from the zone
local ROOF_CLEARANCE = 40

-- Weighted pick of a zone index.
function EndZones.pick(rng: Random, forced: number?): number
	local zones = MapLayout.EndZones
	if forced and zones[forced] then
		return forced
	end
	local total = 0
	for _, zone in zones do
		total += zone.weight
	end
	local roll = rng:NextNumber(0, total)
	for index, zone in zones do
		roll -= zone.weight
		if roll <= 0 then
			return index
		end
	end
	return #zones
end

-- True if five rays (centre and a cross 40 studs out) from high above hit terrain first, so no roof
-- covers the final point.
local function roofFree(world: Vector3): boolean
	local params = RaycastParams.new()
	for _, offset in { { 0, 0 }, { 40, 0 }, { -40, 0 }, { 0, 40 }, { 0, -40 } } do
		local from = Vector3.new(world.X + offset[1], MatchConfig.Map.Center.Y + 400, world.Z + offset[2])
		local hit = Workspace:Raycast(from, Vector3.new(0, -800, 0), params)
		if hit and not hit.Instance:IsA("Terrain") then
			return false
		end
	end
	return true
end

-- Local studs to a world X/Z vector.
local function worldFlat(x: number, z: number): Vector2
	local centre = MatchConfig.Map.Center
	return Vector2.new(centre.X + x, centre.Z + z)
end

--[[
	Returns the backward schedule and the chosen zone index, or nil. `settings` is MatchConfig.resolve().
]]
function EndZones.buildSchedule(rng: Random, settings: MatchConfig.Settings): ({ RingMath.Phase }?, number?)
	if #MapLayout.EndZones == 0 or not MatchConfig.Map.UseTerrain then
		return nil, nil
	end
	local map = MatchConfig.Map
	local ring = MatchConfig.Ring
	local forced = Workspace:GetAttribute("DriftlineForceEndZone")
	local index = EndZones.pick(rng, if type(forced) == "number" and settings.debug then forced else nil)
	local zone = MapLayout.EndZones[index]

	-- Jitter the final point and make sure no roof covers it.
	local point = worldFlat(zone.x, zone.z)
	for attempt = 1, 12 do
		local angle = rng:NextNumber(0, math.pi * 2)
		local distance = if attempt == 1 then 0 else JITTER * math.sqrt(rng:NextNumber())
		local candidate = point + Vector2.new(math.cos(angle), math.sin(angle)) * distance
		local local_x, local_z = candidate.X - map.Center.X, candidate.Y - map.Center.Z
		local ground = MapHeight.heightAt(local_x, local_z)
		if
			roofFree(Vector3.new(candidate.X, map.Center.Y + ground, candidate.Y))
			and MapHeight.isPlayable(local_x, local_z)
		then
			point = candidate
			break
		end
	end

	local function isValid(center: Vector2, radius: number): boolean
		local share = MapHeight.playableShare(center.X - map.Center.X, center.Y - map.Center.Z, radius, 64)
		return share >= MapConfig.EndZoneMinPlayableShare
	end

	local phases = RingMath.buildScheduleBackward(
		rng,
		ring.Rounds,
		RingMath.flat(map.Center),
		MatchConfig.studs(map.SizeMeters),
		ring.StartRadiusScale,
		ring.EdgeBias,
		ring.HiddenTime,
		settings.ringTimeScale,
		point,
		isValid
	)
	if phases then
		print(string.format("[Ring] end zone #%d (%s) at %.0f, %.0f", index, zone.kind, zone.x, zone.z))
	else
		warn(
			string.format(
				"[Ring] no valid backward schedule for end zone #%d; using the forward schedule",
				index
			)
		)
	end
	return phases, index
end

return EndZones
