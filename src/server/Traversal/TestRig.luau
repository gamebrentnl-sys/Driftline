--[[
	TestRig (server, Studio testing)

	A small test structure in the map slice (next to Relay Post, where the
	"TO MAP SLICE" pad drops you): a 36-stud steel tower with a vertical
	zipline up its side (anchor pair "Test.SliceTower", acceptance criterion 4)
	and a 160-stud line from its roof down the hill (anchor pair
	"Test.SliceLine"). Everything is tagged DriftlineTestOnly. It uses the same
	ZiplineAnchor contract location builders use, so it also proves that path.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local Cable = require(ReplicatedStorage.Shared.Traversal.Cable)
local Balloons = require(script.Parent.Balloons)
local MovementMonitor = require(script.Parent.Parent.Security.MovementMonitor)
local Ziplines = require(script.Parent.Ziplines)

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

--[[
	Studio test commands without a keyboard. From the command bar, use the Workspace
	attribute (the command bar has its own module cache, so require() there sees no cables):

	  workspace:SetAttribute("DriftlineTraversalTest", "tower")       -- test tower foot, grab, ride up
	  workspace:SetAttribute("DriftlineTraversalTest", "line")        -- roof line start, grab
	  workspace:SetAttribute("DriftlineTraversalTest", "Z1")          -- any cable id: high end, grab
	  workspace:SetAttribute("DriftlineTraversalTest", "balloon U6")  -- balloon ring, grab
	  workspace:SetAttribute("DriftlineTraversalTest", "grab")        -- nearest cable where you stand
	  workspace:SetAttribute("DriftlineTraversalTest", "jump")        -- or crouch / detach while riding
	  workspace:SetAttribute("DriftlineTraversalTest", "list")        -- print every cable id
	Add "#2", "#3"... to send the same command twice. Server scripts can call
	TestRig.command(what, player?) directly. The client prints [Traversal] lines.
]]
local counter = 0
-- Seconds the movement monitor skips a player after a test teleport: the client keeps
-- reporting its old position for a moment, which looked like a teleport back and forth.
local TELEPORT_GRACE = 3

-- "line #2" -> "line": drop the repeat counter and surrounding spaces.
function TestRig.parse(value: string): string
	local command = string.split(value, "#")[1]
	return (string.gsub(command, "^%s*(.-)%s*$", "%1"))
end

local function send(player: Player, command: string)
	counter += 1
	player:SetAttribute("DriftlineTraversalTest", command .. "#" .. counter)
end

-- Puts the player so their reach point is just under the cable at parameter t.
local function placeAt(player: Player, cable: Cable.Cable, t: number): boolean
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	if not character or not root or not root:IsA("BasePart") then
		return false
	end
	local point = Cable.point(cable, t)
	local target = point - Vector3.new(0, ZIP.ReachHeight + 1, 0)
	-- Never inside the ground: stand on it if the spot is underground.
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = { character }
	local hit = Workspace:Raycast(point, Vector3.new(0, -20, 0), params)
	if hit and target.Y < hit.Position.Y + 3 then
		target = Vector3.new(target.X, hit.Position.Y + 3, target.Z)
	end
	root.AssemblyLinearVelocity = Vector3.zero
	MovementMonitor.grace(player, TELEPORT_GRACE)
	character:PivotTo(CFrame.new(target))
	return true
end

function TestRig.list()
	local ids = {}
	for id in Ziplines.all() do
		table.insert(ids, id)
	end
	table.sort(ids)
	print("[Traversal] cables:", table.concat(ids, ", "))
end

function TestRig.command(raw: string, player: Player?): boolean
	local what = TestRig.parse(raw)
	if not RunService:IsStudio() then
		warn("[Traversal] TestRig.command only works in Studio")
		return false
	end
	local target = player or game:GetService("Players"):GetPlayers()[1]
	if not target then
		warn("[Traversal] no player")
		return false
	end
	if what == "grab" or what == "jump" or what == "crouch" or what == "detach" then
		send(target, what)
		return true
	end

	local balloonId = string.match(what, "^balloon%s+(%S+)$")
	if balloonId then
		local balloon = Balloons.get(balloonId)
		if not balloon then
			warn("[Traversal] no balloon " .. balloonId)
			return false
		end
		local character = target.Character
		if not character then
			return false
		end
		MovementMonitor.grace(target, TELEPORT_GRACE)
		character:PivotTo(CFrame.new(balloon.ring + Vector3.new(2, 3, 0)))
		task.delay(0.3, send, target, "grab")
		return true
	end

	local cableId = if what == "tower"
		then "Test.SliceTower"
		elseif what == "line" then "Test.SliceLine"
		else what
	local entry = Ziplines.get(cableId)
	if not entry then
		warn("[Traversal] no cable " .. cableId .. " (TestRig.list() prints them)")
		return false
	end
	-- Start at the high end of sloped lines (that's where you ride from), the bottom of vertical ones.
	local cable = entry.cable
	local t = if cable.vertical
		then (if cable.a.Y <= cable.b.Y then 0.01 else 0.99)
		elseif cable.a.Y >= cable.b.Y then 0.02
		else 0.98
	if not placeAt(target, cable, t) then
		return false
	end
	task.delay(0.25, send, target, "grab")
	return true
end

return TestRig
