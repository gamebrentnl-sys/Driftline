--[[
	Tuning (server, Studio only)

	Live light tuning for the Coil Station. After the station is built, every Light
	gets the attributes DL_Room (Corridor, Hall, ControlRoom or Energy) and
	DL_BaseBrightness. Setting a Workspace attribute DL_Gain_<Room> (a number,
	default 1) then scales that room's lights from their built brightness, so values
	can be tuned live (e.g. through the Studio MCP), measured, and the final numbers
	baked into CoilStation.luau. Zone profile values have a matching client hook
	(see ZoneLighting.luau, attributes DL_Zone_<Profile>_<Field>).

	Rooms are independent: a light belongs to exactly one room, chosen by where it
	sits relative to the hall origin. Does nothing outside Studio.
]]

local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local Tuning = {}

Tuning.Rooms = { "Corridor", "Hall", "ControlRoom", "Energy" }

-- Which room a light belongs to. `local` is its holder position in hall-local studs.
function Tuning.roomFor(
	holderName: string,
	localX: number,
	localZ: number,
	hallWidth: number,
	hallDepth: number
): string
	if holderName == "CoreLight" or holderName == "CrownLight" or holderName == "LightSource" then
		return "Energy"
	elseif localZ < -hallDepth / 2 then
		return "Corridor"
	elseif localX < -hallWidth / 2 then
		return "ControlRoom"
	end
	return "Hall"
end

function Tuning.attach(folder: Instance, origin: CFrame, hallWidth: number, hallDepth: number)
	local okStudio, isStudio = pcall(function()
		return RunService:IsStudio()
	end)
	if not okStudio or not isStudio then
		return
	end
	local lights: { { light: Light, room: string, base: number } } = {}
	for _, d in folder:GetDescendants() do
		if d:IsA("Light") then
			local holder = d.Parent :: Instance
			local position = if holder:IsA("BasePart") then (holder :: BasePart).Position else origin.Position
			local localPosition = origin:PointToObjectSpace(position)
			local room = Tuning.roomFor(holder.Name, localPosition.X, localPosition.Z, hallWidth, hallDepth)
			d:SetAttribute("DL_Room", room)
			d:SetAttribute("DL_BaseBrightness", d.Brightness)
			table.insert(lights, { light = d, room = room, base = d.Brightness })
		end
	end
	local function apply(room: string)
		local gain = Workspace:GetAttribute("DL_Gain_" .. room)
		local factor = if type(gain) == "number" then gain else 1
		for _, entry in lights do
			if entry.room == room then
				entry.light.Brightness = entry.base * factor
			end
		end
	end
	local okSignal, signal = pcall(function()
		return Workspace.AttributeChanged
	end)
	if okSignal then
		signal:Connect(function(name)
			if string.sub(name, 1, 8) == "DL_Gain_" then
				apply(string.sub(name, 9))
			end
		end)
	end
	for _, room in Tuning.Rooms do
		apply(room)
	end
end

return Tuning
