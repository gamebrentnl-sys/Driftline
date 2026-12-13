--[[
	PhotoCams

	Fixed camera positions for repeatable screenshots (Studio only, see
	src/client/Rendering/PhotoMode.luau). Positions are given in the local
	space of a location's origin so they follow the location if it moves.
	Add a new Set for each location; cameras are cycled in list order.

	Each set finds its origin through a Workspace folder attribute:
	Workspace.<originFolder>:GetAttribute(<originAttribute>) -> CFrame.
]]

export type Cam = {
	name: string,
	eye: Vector3, -- origin-local studs
	target: Vector3, -- origin-local studs
}

export type Set = {
	id: string,
	originFolder: string,
	originAttribute: string,
	cams: { Cam },
}

local PhotoCams = {}

PhotoCams.FieldOfView = 70
PhotoCams.LabelSeconds = 1

-- Hall origin = hall floor centre, -Z = front door (see Interior/CoilStation.luau).
PhotoCams.Sets = {
	{
		id = "CoilStation",
		originFolder = "DriftlineInterior",
		originAttribute = "CoilStationOrigin",
		cams = {
			{ name = "corridor", eye = Vector3.new(0, 5.5, -80), target = Vector3.new(0, 5, -50) },
			{ name = "hall_entry", eye = Vector3.new(0, 6, -44), target = Vector3.new(0, 8, 0) },
			{ name = "reactor", eye = Vector3.new(-12, 5.5, -30), target = Vector3.new(0, 8, -16) },
			{ name = "catwalk", eye = Vector3.new(28.5, 15.5, -40), target = Vector3.new(-10, 6, 20) },
			{ name = "control_room", eye = Vector3.new(-43, 6, 12), target = Vector3.new(-43, 5, -15) },
		},
	},
	-- The main lobby (spec 11): the hangar, local space = the hero platform. These show the hangar
	-- itself; open the lobby for the lineup rigs, lights and plates.
	{
		id = "Lobby",
		originFolder = "DriftlineMenuHangar",
		originAttribute = "LobbyOrigin",
		cams = {
			{ name = "lineup", eye = Vector3.new(0, 3.6, 16), target = Vector3.new(0, 3.2, 0.4) },
			{ name = "wide", eye = Vector3.new(0, 6, 24), target = Vector3.new(0, 2.7, 0) },
		},
	},
} :: { Set }

-- Flat list of every camera in every set, in cycle order.
function PhotoCams.flatten(): { { set: Set, cam: Cam } }
	local list = {}
	for _, set in PhotoCams.Sets do
		for _, cam in set.cams do
			table.insert(list, { set = set, cam = cam })
		end
	end
	return list
end

-- World CFrame for a camera given its set's origin.
function PhotoCams.worldCFrame(origin: CFrame, cam: Cam): CFrame
	return CFrame.lookAt(origin:PointToWorldSpace(cam.eye), origin:PointToWorldSpace(cam.target))
end

return PhotoCams
