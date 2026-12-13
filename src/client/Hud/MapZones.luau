--[[
	MapZones

	Finds which minimap source fits where you stand, outside the match map:
	the places listed in HudConfig.Minimap.Zones (an interior like Coil
	Station, the map slice). A zone's area is the bounding box of its parts,
	worked out on the client and refreshed every few seconds (parts can stream
	in later).
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local HudConfig = require(ReplicatedStorage.Shared.Hud.HudConfig)

local SEARCH_INTERVAL = 3
local BOUNDS_INTERVAL = 5
local MARGIN = 30

export type Zone = {
	source: Instance,
	label: string,
	center: Vector3, -- Y is the zone floor (lowest part bottom)
	size: number,
	range: number?,
	ceiling: number?,
}

local MapZones = {}
MapZones.__index = MapZones

function MapZones.new()
	local self = setmetatable({}, MapZones)
	self._entries = {}
	for _, spec in HudConfig.Minimap.Zones do
		table.insert(self._entries, {
			spec = spec,
			instance = nil :: Instance?,
			nextSearch = 0,
			nextBounds = 0,
			min = Vector3.zero,
			max = Vector3.zero,
			valid = false,
		})
	end
	return self
end

local function bounds(instance: Instance): (Vector3?, Vector3?)
	local min, max = nil, nil
	for _, descendant in instance:GetDescendants() do
		if descendant:IsA("BasePart") and descendant.Transparency < 0.95 then
			local half = descendant.Size / 2
			local cf = descendant.CFrame
			local extent = Vector3.new(
				math.abs(cf.RightVector.X) * half.X
					+ math.abs(cf.UpVector.X) * half.Y
					+ math.abs(cf.LookVector.X) * half.Z,
				math.abs(cf.RightVector.Y) * half.X
					+ math.abs(cf.UpVector.Y) * half.Y
					+ math.abs(cf.LookVector.Y) * half.Z,
				math.abs(cf.RightVector.Z) * half.X
					+ math.abs(cf.UpVector.Z) * half.Y
					+ math.abs(cf.LookVector.Z) * half.Z
			)
			local low, high = cf.Position - extent, cf.Position + extent
			min = if min then min:Min(low) else low
			max = if max then max:Max(high) else high
		end
	end
	return min, max
end

-- The zone you are standing in, or nil.
function MapZones:at(position: Vector3): Zone?
	local now = os.clock()
	for _, entry in self._entries do
		if not (entry.instance and entry.instance:IsDescendantOf(Workspace)) then
			entry.instance = nil
			entry.valid = false
			if now >= entry.nextSearch then
				entry.nextSearch = now + SEARCH_INTERVAL
				entry.instance = Workspace:FindFirstChild(entry.spec.name, true)
			end
		end
		local instance = entry.instance
		if instance and now >= entry.nextBounds then
			entry.nextBounds = now + BOUNDS_INTERVAL
			local min, max = bounds(instance)
			entry.valid = min ~= nil
			if min and max then
				entry.min, entry.max = min, max
			end
		end
		if instance and entry.valid then
			local min, max = entry.min, entry.max
			local inside = position.X > min.X - MARGIN
				and position.X < max.X + MARGIN
				and position.Z > min.Z - MARGIN
				and position.Z < max.Z + MARGIN
				and position.Y > min.Y - MARGIN
				and position.Y < max.Y + MARGIN
			if inside then
				local size = math.max(max.X - min.X, max.Z - min.Z) + MARGIN * 2
				return {
					source = instance,
					label = entry.spec.label,
					center = Vector3.new((min.X + max.X) / 2, min.Y, (min.Z + max.Z) / 2),
					size = size,
					range = entry.spec.range,
					ceiling = entry.spec.ceiling,
				}
			end
		end
	end
	return nil
end

return MapZones
