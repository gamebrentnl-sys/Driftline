--[[
	TestRig (server, Studio testing)

	A small test structure in the map slice (next to Relay Post, where the
	"TO MAP SLICE" pad drops you): a 36-stud steel tower with a vertical
	zipline up its side (anchor pair "Test.SliceTower", acceptance criterion 4)
	and a 160-stud line from its roof down the hill (anchor pair
	"Test.SliceLine"). Everything is tagged DriftlineTestOnly. It uses the same
	ZiplineAnchor contract location builders use, so it also proves that path.
]]

local Workspace = game:GetService("Workspace")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local TraversalConfig = require(ReplicatedStorage.Shared.Traversal.TraversalConfig)

local NAMES = TraversalConfig.Names
local ZIP = TraversalConfig.Zipline

local TestRig = {}

-- World position west of Relay Post (MapSlice CENTER (2600, 0, 300) + (40, -40)), outside its pad.
TestRig.Position = Vector3.new(2560, 0, 300)
TestRig.LineEnd = Vector3.new(2400, 0, 300)
local TOWER_HEIGHT = 36
local DECK = 16

local function part(parent: Instance, name: string, size: Vector3, cframe: CFrame, color: Color3): Part
	local p = Instance.new("Part")
	p.Name = name
	p.Anchored = true
	p.Size = size
	p.CFrame = cframe
	p.Color = color
	p.Material = Enum.Material.Metal
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	p:AddTag(NAMES.TestOnlyTag)
	p.Parent = parent
	return p
end

local function anchor(holder: BasePart, worldCFrame: CFrame, pairId: string): Attachment
	local attachment = Instance.new("Attachment")
	attachment.Name = NAMES.AnchorName
	attachment:SetAttribute(NAMES.PairAttribute, pairId)
	attachment:AddTag(NAMES.TestOnlyTag)
	attachment.Parent = holder
	attachment.WorldCFrame = worldCFrame
	return attachment
end

local function groundAt(x: number, z: number, ignore: { Instance }): number?
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = ignore
	local hit = Workspace:Raycast(Vector3.new(x, 800, z), Vector3.new(0, -1600, 0), params)
	return if hit then hit.Position.Y else nil
end

-- Builds the rig once the map slice exists. Returns the folder, or nil.
function TestRig.build(): Folder?
	if Workspace:FindFirstChild("DriftlineZiplineTestRig") then
		return nil
	end
	local folder = Instance.new("Folder")
	folder.Name = "DriftlineZiplineTestRig"
	folder:AddTag(NAMES.TestOnlyTag)

	local base = TestRig.Position
	local ground = groundAt(base.X, base.Z, {})
	if not ground then
		return nil
	end
	local steel = Color3.fromRGB(70, 74, 80)
	local deckY = ground + TOWER_HEIGHT
	-- Solid core (so you can't just walk up) and a roof deck.
	part(
		folder,
		"Core",
		Vector3.new(10, TOWER_HEIGHT, 10),
		CFrame.new(base.X, ground + TOWER_HEIGHT / 2, base.Z),
		steel
	)
	local deck = part(
		folder,
		"Roof",
		Vector3.new(DECK, 1, DECK),
		CFrame.new(base.X, deckY + 0.5, base.Z),
		Color3.fromRGB(96, 100, 106)
	)

	-- Vertical line on the east face, 2.5 studs out, foot at grab height. Poles stand
	-- 3.5 studs behind each cable end (an arm reaches over) so riders never hit them.
	local x = base.X + DECK / 2 + 2.5
	local footPole = part(
		folder,
		"VerticalFoot",
		Vector3.new(2, 9.5, 2),
		CFrame.new(x + 3.5, ground + 4.75, base.Z),
		steel
	)
	local footArm = part(
		folder,
		"VerticalFootArm",
		Vector3.new(4.5, 0.8, 0.8),
		CFrame.new(x + 1.75, ground + 9, base.Z),
		steel
	)
	footArm.CanCollide = false
	local head = part(
		folder,
		"VerticalHead",
		Vector3.new(2, 2, 2),
		CFrame.new(x, deckY + ZIP.HangOffset + 5, base.Z),
		steel
	)
	part(
		folder,
		"VerticalArm",
		Vector3.new(4, 1, 1),
		CFrame.new(x - 2, deckY + ZIP.HangOffset + 5, base.Z),
		steel
	)
	anchor(footPole, CFrame.new(x, ground + 8, base.Z), "Test.SliceTower")
	-- The upper anchor faces west, onto the roof: its LookVector is the roof push.
	local top = Vector3.new(x, deckY + ZIP.HangOffset + 3.5, base.Z)
	anchor(head, CFrame.lookAt(top, top + Vector3.new(-1, 0, 0)), "Test.SliceTower")

	-- A 160-stud line west from a roof pole down to a pole on the slope.
	local roofX = base.X - DECK / 2 + 2
	local roofPole =
		part(folder, "RoofPole", Vector3.new(2, 9.5, 2), CFrame.new(roofX, deckY + 1 + 4.75, base.Z), steel)
	local roofArm = part(
		folder,
		"RoofArm",
		Vector3.new(4.5, 0.8, 0.8),
		CFrame.new(roofX - 1.75, deckY + 1 + 9, base.Z),
		steel
	)
	roofArm.CanCollide = false
	anchor(roofPole, CFrame.new(roofX - 3.5, deckY + 1 + 8, base.Z), "Test.SliceLine")
	local lineEnd = TestRig.LineEnd
	local endGround = groundAt(lineEnd.X, lineEnd.Z, { folder }) or ground
	local endPole = part(
		folder,
		"LinePole",
		Vector3.new(2, 9.5, 2),
		CFrame.new(lineEnd.X - 3.5, endGround + 4.75, lineEnd.Z),
		steel
	)
	local endArm = part(
		folder,
		"LineArm",
		Vector3.new(4.5, 0.8, 0.8),
		CFrame.new(lineEnd.X - 1.75, endGround + 9, lineEnd.Z),
		steel
	)
	endArm.CanCollide = false
	local lowEnd = anchor(endPole, CFrame.new(lineEnd.X, endGround + 8, lineEnd.Z), "Test.SliceLine")
	lowEnd:SetAttribute("ZiplineSag", 2)

	local _ = deck
	folder.Parent = Workspace
	return folder
end

return TestRig
