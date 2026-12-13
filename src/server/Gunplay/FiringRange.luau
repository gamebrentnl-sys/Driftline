--[[
	FiringRange

	Builds the Proving Yard behind the spawn (turn around after spawning): the
	environment comes from Range/RangeBuilder, the pad from Range/RangeSpawn.
	Dummies stand on the lane pads at 10, 25, 50, 75 and 100 m (each in a
	different shield tier), strafe inside the yard pens at 15, 30 and 60 m, and
	stand on the height towers and in the pit (docs/specs/firing-range.md).

	The same dummies also stand inside the Coil Station interior (vertical
	slice), so shots and hit feedback can be judged under its lighting.

	The dummies themselves (training frames, strafing, respawn, time to kill)
	live in Range/RangeDummies; bars show on the shooter's screen only
	(Client/Range/DummyBars). Everything is rebuilt on Play.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local GunplayConfig = require(ReplicatedStorage.Shared.Gunplay.GunplayConfig)
local RangeLayout = require(ReplicatedStorage.Shared.Range.RangeLayout)
local RangeBuilder = require(script.Parent.Parent.Range.RangeBuilder)
local RangeDummies = require(script.Parent.Parent.Range.RangeDummies)
local RangeSpawn = require(script.Parent.Parent.Range.RangeSpawn)

local RANGE = GunplayConfig.Range

local FiringRange = {}

local function newFolder(parent: Instance, name: string): Folder
	local old = parent:FindFirstChild(name)
	if old then
		old:Destroy()
	end
	local folder = Instance.new("Folder")
	folder.Name = name
	folder.Parent = parent
	return folder
end

function FiringRange.build(registerCharacter: (Model, number) -> ())
	if not RANGE.Enabled then
		return
	end
	RangeDummies.init(registerCharacter)
	local yard = RangeBuilder.build()
	RangeSpawn.start(yard)

	local folder = newFolder(Workspace, "DriftlineRangeDummies")
	RangeDummies.prune() -- the old folder (and its dummies) is gone
	local forward = Vector3.new(0, 0, 1) -- dummies face the firing line

	-- Lane dummies on their pads (10 / 25 / 50 / 75 / 100 m).
	for i, lane in RangeLayout.LaneDummies do
		RangeDummies.spawn({
			name = string.format("Dummy%dm", lane.meters),
			group = "Lane",
			parent = folder,
			position = RangeLayout.laneDummyPosition(lane),
			facing = forward,
			tier = RANGE.DummyShieldTiers[i] or lane.tier,
			meters = lane.meters,
		})
	end

	-- Height towers and the low pit follow the lane settings; their strafe is short (deck width).
	for _, tower in RangeLayout.Towers do
		RangeDummies.spawn({
			name = string.format("TowerDummy%dm", tower.meters),
			group = "Lane",
			parent = folder,
			position = RangeLayout.towerDummyPosition(tower),
			facing = forward,
			tier = tower.tier,
			meters = tower.meters,
			width = tower.strafeWidth,
		})
	end
	local pit = RangeLayout.Pit
	RangeDummies.spawn({
		name = "PitDummy",
		group = "Lane",
		parent = folder,
		position = RangeLayout.pitDummyPosition(),
		facing = forward,
		tier = pit.tier,
		meters = pit.meters,
		width = pit.strafeWidth,
	})

	-- Yard dummies strafe inside their pens (15 / 30 / 60 m).
	for _, pen in RangeLayout.YardPens do
		RangeDummies.spawn({
			name = string.format("YardDummy%dm", pen.meters),
			group = "Yard",
			parent = folder,
			position = RangeLayout.yardPenPosition(pen),
			facing = forward,
			tier = pen.tier,
			meters = pen.meters,
			width = pen.width,
		})
	end
	RangeDummies.start()
end

--[[
	Dummies inside the Coil Station interior (built by InteriorPoi, which
	marks its folder with the CoilStationOrigin attribute). Waits for the
	interior; does nothing if it isn't in the place.
]]
function FiringRange.buildCoilStation(registerCharacter: (Model, number) -> ())
	if not RANGE.Enabled or not RANGE.CoilStationDummies then
		return
	end
	task.spawn(function()
		local interior = Workspace:WaitForChild("DriftlineInterior", 30)
		if not interior then
			return
		end
		local origin = interior:GetAttribute("CoilStationOrigin")
		if typeof(origin) ~= "CFrame" then
			return
		end
		RangeDummies.init(registerCharacter)
		local folder = Instance.new("Folder")
		folder.Name = "CoilStationDummies"
		folder.Parent = interior
		-- Face the front door (-Z in hall space).
		local facing = origin:VectorToWorldSpace(Vector3.new(0, 0, -1))
		for i, spec in RANGE.CoilStationDummies do
			RangeDummies.spawn({
				name = string.format("CoilDummy%d", i),
				group = "Coil",
				parent = folder,
				position = origin:PointToWorldSpace(spec.Position + Vector3.new(0, 0.05, 0)),
				facing = facing,
				tier = spec.Tier,
			})
		end
		local strafer = RANGE.CoilStationStrafer
		if strafer then
			RangeDummies.spawn({
				name = "CoilStrafeDummy",
				group = "Coil",
				parent = folder,
				position = origin:PointToWorldSpace(strafer.Position + Vector3.new(0, 0.05, 0)),
				facing = facing,
				tier = strafer.Tier,
				fixedStrafe = {
					axis = origin:VectorToWorldSpace(Vector3.xAxis),
					width = strafer.Width,
					speed = strafer.Speed,
				},
			})
		end
		RangeDummies.start()
	end)
end

--[[
	One training dummy in the AAA_VisualBenchmark corridor (middle ground of
	the hero shot), placed from Shared/Benchmark/Layout.Dummy. Waits for the
	benchmark; does nothing if it isn't in the place.
]]
function FiringRange.buildBenchmark(registerCharacter: (Model, number) -> ())
	if not RANGE.Enabled then
		return
	end
	task.spawn(function()
		local benchmark = Workspace:WaitForChild("AAA_VisualBenchmark", 30)
		if not benchmark then
			return
		end
		local origin = benchmark:GetAttribute("BenchmarkOrigin")
		if typeof(origin) ~= "CFrame" then
			return
		end
		local BenchmarkLayout = require(ReplicatedStorage.Shared.Benchmark.Layout)
		RangeDummies.init(registerCharacter)
		local folder = Instance.new("Folder")
		folder.Name = "BenchmarkDummies"
		folder.Parent = benchmark
		RangeDummies.spawn({
			name = "BenchmarkDummy",
			group = "Benchmark",
			parent = folder,
			position = origin:PointToWorldSpace(BenchmarkLayout.Dummy + Vector3.new(0, 0.05, 0)),
			facing = origin:VectorToWorldSpace(Vector3.new(0, 0, 1)), -- toward the hero camera
			tier = 1,
		})
		RangeDummies.start()
	end)
end

return FiringRange
