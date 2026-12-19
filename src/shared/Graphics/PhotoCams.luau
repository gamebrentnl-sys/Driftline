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
	-- Proving Yard (firing range): origin = firing line centre, -Z = downrange
	-- (Workspace.DriftlineProvingYard attribute RangeOrigin, docs/RANGE.md).
	{
		id = "ProvingYard",
		originFolder = "DriftlineProvingYard",
		originAttribute = "RangeOrigin",
		cams = {
			-- From bay 3 at eye height, looking down the lanes.
			{ name = "yard_firing_line", eye = Vector3.new(-10, 5.6, 3), target = Vector3.new(0, 7, -200) },
			-- Inside the shed, looking at the weapon racks.
			{ name = "yard_shed", eye = Vector3.new(-30, 5.4, 20), target = Vector3.new(-30, 4.2, 38) },
			-- Approach road, gate arch and shed behind it.
			{ name = "yard_gate", eye = Vector3.new(0, 5.6, 130), target = Vector3.new(0, 3, 44) },
			-- From the height tower over the lanes.
			{ name = "yard_overview", eye = Vector3.new(-96, 31.5, 14), target = Vector3.new(30, 8, -300) },
			-- Spec 13 comparison shot: from inside the armory shed looking downrange,
			-- framed like concept image 6 (docs/specs/range-concept-match.md).
			{ name = "ConceptCam", eye = Vector3.new(-44, 9, -206), target = Vector3.new(30, 16, -560) },
		},
	},
} :: { Set }

-- AAA_VisualBenchmark (docs/benchmark/BENCHMARK.md): the cameras live in the
-- generated Shared/Benchmark/Layout (same as the Cycles review renders), in
-- benchmark space; origin = Workspace.AAA_VisualBenchmark attribute BenchmarkOrigin.
do
	local BenchmarkLayout = require(script.Parent.Parent.Benchmark.Layout)
	local cams = {}
	for _, name in { "Hero", "Corridor", "Reactor", "Gallery", "HallWide", "Door", "Maintenance" } do
		local cam = BenchmarkLayout.Cameras[name]
		if cam then
			table.insert(cams, { name = "bench_" .. string.lower(name), eye = cam.pos, target = cam.look })
		end
	end
	table.insert(PhotoCams.Sets, {
		id = "Benchmark",
		originFolder = "AAA_VisualBenchmark",
		originAttribute = "BenchmarkOrigin",
		cams = cams,
	})
end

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
