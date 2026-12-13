--[[
	Locations

	Finds the named areas (POIs) of the match map for the HUD: area folders in
	the map model with the attributes DriftlinePoi (name) and
	DriftlinePoiPosition (Vector3), set by the server's Arena builder. Folders
	without the attributes but with a part called "Landmark" also count.
]]

local Locations = {}
Locations.__index = Locations

export type Poi = { name: string, position: Vector3 }

function Locations.new()
	local self = setmetatable({}, Locations)
	self._source = nil :: Instance?
	self._list = {} :: { Poi }
	self._dirty = true
	self._connections = {} :: { RBXScriptConnection }
	return self
end

function Locations:setSource(source: Instance?)
	if source == self._source then
		return
	end
	for _, connection in self._connections do
		connection:Disconnect()
	end
	table.clear(self._connections)
	self._source = source
	self._dirty = true
	if source then
		local function dirty()
			self._dirty = true
		end
		table.insert(self._connections, source.ChildAdded:Connect(dirty))
		table.insert(self._connections, source.ChildRemoved:Connect(dirty))
	end
end

function Locations:list(): { Poi }
	if not self._dirty then
		return self._list
	end
	self._dirty = false
	local list = {}
	local source = self._source
	if source then
		for _, child in source:GetChildren() do
			local name = child:GetAttribute("DriftlinePoi")
			local position = child:GetAttribute("DriftlinePoiPosition")
			if type(name) ~= "string" then
				local landmark = child:FindFirstChild("Landmark")
				if child:IsA("Folder") and landmark and landmark:IsA("BasePart") then
					name = child.Name
					position = landmark.Position
				end
			end
			if type(name) == "string" and typeof(position) == "Vector3" then
				table.insert(list, { name = name, position = position })
			end
		end
	end
	self._list = list
	return list
end

-- The name of the closest area within `radius` studs (flat distance), or nil.
function Locations:areaAt(position: Vector3, radius: number): string?
	local best, bestDistance = nil, radius
	for _, poi in self:list() do
		local d = Vector2.new(poi.position.X - position.X, poi.position.Z - position.Z).Magnitude
		if d < bestDistance then
			best, bestDistance = poi.name, d
		end
	end
	return best
end

return Locations
