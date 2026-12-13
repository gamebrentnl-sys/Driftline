--[[
	Markers

	Invisible gameplay markers that other systems read (the contract is in
	docs/specs/full-map.md section 7, agreed with the loot and downed specs):

	  DriftlineLootSpot            attrs LootKind, LootTier, Poi
	  DriftlineRespawnBeaconSite   attr Poi (CFrame = base, LookVector = front)
	  DriftlineRingConsoleSite     attr Poi
	  DriftlineSurveyBeaconSite    attr Poi

	Markers never collide or get queried. Set Workspace attribute
	DriftlineShowMarkers = true (Studio) to see them as small coloured cubes:
	Low grey, Mid blue, High purple; beacons green, consoles orange, survey teal.
]]

local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local MarkerPlan = require(ReplicatedStorage.Shared.Map.MarkerPlan)

local Markers = {}

Markers.LootTag = "DriftlineLootSpot"
Markers.BeaconTag = "DriftlineRespawnBeaconSite"
Markers.ConsoleTag = "DriftlineRingConsoleSite"
Markers.SurveyTag = "DriftlineSurveyBeaconSite"

local TIER_COLORS = {
	Low = Color3.fromRGB(150, 150, 156),
	Mid = Color3.fromRGB(70, 130, 230),
	High = Color3.fromRGB(160, 90, 230),
}
local SITE_COLORS = {
	[Markers.BeaconTag] = Color3.fromRGB(60, 220, 110),
	[Markers.ConsoleTag] = Color3.fromRGB(245, 150, 40),
	[Markers.SurveyTag] = Color3.fromRGB(50, 200, 200),
}

local function base(parent: Instance, name: string, cframe: CFrame, tag: string): Part
	local part = Instance.new("Part")
	part.Name = name
	part.Anchored = true
	part.Size = Vector3.one
	part.CFrame = cframe
	part.Transparency = 1
	part.CanCollide = false
	part.CanQuery = false
	part.CanTouch = false
	part.CastShadow = false
	part:SetAttribute("DriftlineMinimapIgnore", true)
	part.Parent = parent
	part:AddTag(tag)
	return part
end

-- Shows or hides a marker for the debug view.
local function paint(part: BasePart, show: boolean)
	if not show then
		part.Transparency = 1
		return
	end
	local tag = if part:HasTag(Markers.LootTag) then Markers.LootTag else nil
	local color = if tag
		then TIER_COLORS[part:GetAttribute("LootTier") :: string] or TIER_COLORS.Low
		else Color3.new(1, 1, 1)
	for siteTag, siteColor in SITE_COLORS do
		if part:HasTag(siteTag) then
			color = siteColor
		end
	end
	if part:GetAttribute("LootKind") == "CarePackageSite" then
		color = Color3.fromRGB(240, 220, 60)
	end
	part.Color = color
	part.Material = Enum.Material.Neon
	part.Size = if part:GetAttribute("LootKind") == "Bin"
		then Vector3.new(4, 2.5, 2.5)
		else Vector3.new(1.5, 1.5, 1.5)
	part.Transparency = 0.3
end

-- A loot spot. kind: Floor / Bin / Rack / Vault / CarePackageSite. tier: Low / Mid / High.
function Markers.loot(parent: Instance, cframe: CFrame, kind: string, tier: string, poi: string): Part
	local part = base(parent, "LootSpot_" .. kind, cframe, Markers.LootTag)
	part:SetAttribute("LootKind", kind)
	part:SetAttribute("LootTier", tier)
	part:SetAttribute("Poi", poi)
	paint(part, Workspace:GetAttribute("DriftlineShowMarkers") == true)
	return part
end

-- A site marker: tag is Markers.BeaconTag, ConsoleTag or SurveyTag.
function Markers.site(parent: Instance, cframe: CFrame, tag: string, poi: string): Part
	local part = base(parent, tag, cframe, tag)
	part:SetAttribute("Poi", poi)
	paint(part, Workspace:GetAttribute("DriftlineShowMarkers") == true)
	return part
end

--[[
	Places the section 7.1 counts inside a greybox location: 60% of the floor spots on floors inside
	buildings, 25% in yards beside them, 15% on roofs; bins against inner walls; racks in the first
	block; one beacon (and console / survey beacon where the plan says so) in the yard.
	`blocks` come from Greybox.build; positions are in local studs, `centre` is the arena centre.
]]
function Markers.scatterGreybox(
	parent: Instance,
	centre: Vector3,
	name: string,
	class: string,
	tier: string,
	blocks: {
		{
			x: number,
			z: number,
			w: number,
			d: number,
			floors: number,
			baseY: number,
		}
	},
	groundAt: (x: number, z: number) -> number
)
	local rng = Random.new(MarkerPlan.seed(name) + 7)
	local counts = MarkerPlan.counts(class, name, rng:NextNumber())
	local function world(x: number, y: number, z: number): Vector3
		return centre + Vector3.new(x, y, z)
	end
	local function yardPoint(block): (number, number)
		local angle = rng:NextNumber(0, math.pi * 2)
		local reach = math.max(block.w, block.d) / 2 + rng:NextNumber(8, 30)
		return block.x + math.cos(angle) * reach, block.z + math.sin(angle) * reach
	end
	if #blocks == 0 then
		return counts
	end
	for i = 1, counts.floor do
		local block = blocks[rng:NextInteger(1, #blocks)]
		local roll = (i - 1) / counts.floor
		local position
		if roll < 0.6 and block.floors >= 1 then
			local level = rng:NextInteger(0, block.floors - 1)
			position = world(
				block.x + rng:NextNumber(-block.w / 2 + 4, block.w / 2 - 4),
				block.baseY + level * 12 + 0.5 + 0.5,
				block.z + rng:NextNumber(-block.d / 2 + 4, block.d / 2 - 4)
			)
		elseif roll < 0.85 or block.floors == 0 then
			local x, z = yardPoint(block)
			position = world(x, groundAt(x, z) + 1, z)
		else
			position = world(
				block.x + rng:NextNumber(-block.w / 2 + 3, block.w / 2 - 3),
				block.baseY + block.floors * 12 + 1,
				block.z + rng:NextNumber(-block.d / 2 + 3, block.d / 2 - 3)
			)
		end
		Markers.loot(parent, CFrame.new(position), "Floor", tier, name)
	end
	for _ = 1, counts.bins do
		local block = blocks[rng:NextInteger(1, #blocks)]
		-- Against the inside of the west wall, facing into the room.
		local z = block.z + rng:NextNumber(-block.d / 2 + 6, block.d / 2 - 6)
		local position = world(block.x - block.w / 2 + 3.5, block.baseY + 1.25 + 0.5, z)
		Markers.loot(parent, CFrame.lookAt(position, position + Vector3.new(1, 0, 0)), "Bin", tier, name)
	end
	for _ = 1, counts.racks do
		local block = blocks[1]
		local position = world(block.x, block.baseY + 1.5, block.z + block.d / 2 - 4)
		Markers.loot(parent, CFrame.new(position), "Rack", tier, name)
	end
	local first = blocks[1]
	local function yardSite(tag: string, index: number)
		local x, z = first.x + (index - 1) * 14 - 7, first.z - first.d / 2 - 12
		local position = world(x, groundAt(x, z) + 0.5, z)
		Markers.site(parent, CFrame.lookAt(position, position + Vector3.new(0, 0, -1)), tag, name)
	end
	local index = 0
	for _ = 1, counts.beacons do
		index += 1
		yardSite(Markers.BeaconTag, index)
	end
	for _ = 1, counts.consoles do
		index += 1
		yardSite(Markers.ConsoleTag, index)
	end
	for _ = 1, counts.survey do
		index += 1
		yardSite(Markers.SurveyTag, index)
	end
	return counts
end

--[[
	Markers for a built location (Tidewall, Glasshouse, Old Observatory). `params` comes from
	src/server/World/Markers/<Location>.luau. Spots are scattered in a ring around the centre and
	snapped onto the first surface below (a ray from 80 studs up that ignores existing markers).
]]
function Markers.scatterBuilt(
	parent: Instance,
	centre: Vector3,
	location: {
		name: string,
		x: number,
		z: number,
		groundY: number,
		class: string,
		tier: string,
	},
	params: { inner: number, outer: number, extra: { { string | number } } }
)
	local rng = Random.new(MarkerPlan.seed(location.name) + 7)
	local counts = MarkerPlan.counts(location.class, location.name, rng:NextNumber())
	local origin = centre + Vector3.new(location.x, location.groundY, location.z)
	local rayParams = RaycastParams.new()
	rayParams.FilterType = Enum.RaycastFilterType.Exclude
	rayParams.FilterDescendantsInstances = { parent }
	local function snap(x: number, z: number): Vector3
		local from = Vector3.new(x, origin.Y + 80, z)
		local hit = Workspace:Raycast(from, Vector3.new(0, -160, 0), rayParams)
		return if hit then hit.Position + Vector3.new(0, 1, 0) else Vector3.new(x, origin.Y + 1, z)
	end
	local function ringPoint(): (number, number)
		local angle = rng:NextNumber(0, math.pi * 2)
		local distance = params.inner + (params.outer - params.inner) * math.sqrt(rng:NextNumber())
		return origin.X + math.cos(angle) * distance, origin.Z + math.sin(angle) * distance
	end
	for _ = 1, counts.floor do
		local x, z = ringPoint()
		Markers.loot(parent, CFrame.new(snap(x, z)), "Floor", location.tier, location.name)
	end
	for _ = 1, counts.bins do
		local x, z = ringPoint()
		Markers.loot(
			parent,
			CFrame.new(snap(x, z) + Vector3.new(0, 0.25, 0)),
			"Bin",
			location.tier,
			location.name
		)
	end
	for _ = 1, counts.racks do
		local x, z = ringPoint()
		Markers.loot(parent, CFrame.new(snap(x, z)), "Rack", location.tier, location.name)
	end
	local tags = {}
	for _ = 1, counts.beacons do
		table.insert(tags, Markers.BeaconTag)
	end
	for _ = 1, counts.consoles do
		table.insert(tags, Markers.ConsoleTag)
	end
	for _ = 1, counts.survey do
		table.insert(tags, Markers.SurveyTag)
	end
	for _, tag in tags do
		local x, z = ringPoint()
		Markers.site(parent, CFrame.new(snap(x, z)), tag, location.name)
	end
	for _, spot in params.extra do
		local position = origin + Vector3.new(spot[3] :: number, spot[4] :: number, spot[5] :: number)
		Markers.loot(parent, CFrame.new(position), spot[1] :: string, spot[2] :: string, location.name)
	end
	return counts
end

--[[
	Markers for a built location from explicit walkable zones (no ray snapping), so spots land where
	a player can actually stand. `plan` comes from src/server/World/Markers/<Location>.luau:
	  floorZones = { { group = "indoor" | "yard" | "high", x0, x1, z0, z1, y } }  (local studs, y above ground)
	  bins, racks = { { x, y, z, yaw? } } (first N used)   beacon, console, survey = { x, y, z, yaw? }
	Floor spots split 60% indoor / 25% yard / 15% high, spread by zone area; deterministic.
]]
function Markers.scatterZones(
	parent: Instance,
	centre: Vector3,
	location: {
		name: string,
		x: number,
		z: number,
		groundY: number,
		class: string,
		tier: string,
	},
	plan: any
)
	local rng = Random.new(MarkerPlan.seed(location.name) + 7)
	local counts = MarkerPlan.counts(location.class, location.name, rng:NextNumber())
	local origin = centre + Vector3.new(location.x, location.groundY, location.z)
	local function world(x: number, y: number, z: number, yaw: number?): CFrame
		return CFrame.new(origin + Vector3.new(x, y, z)) * CFrame.Angles(0, yaw or 0, 0)
	end
	local shares = { indoor = 0.6, yard = 0.25, high = 0.15 }
	for group, share in shares do
		local zones = {}
		local total = 0
		for _, zone in plan.floorZones do
			if zone.group == group then
				table.insert(zones, zone)
				total += (zone.x1 - zone.x0) * (zone.z1 - zone.z0)
			end
		end
		local n = math.floor(counts.floor * share + 0.5)
		if group == "indoor" then
			n = counts.floor - math.floor(counts.floor * 0.25 + 0.5) - math.floor(counts.floor * 0.15 + 0.5)
		end
		for _ = 1, if #zones > 0 then n else 0 do
			local pick = rng:NextNumber() * total
			local zone = zones[#zones]
			for _, candidate in zones do
				pick -= (candidate.x1 - candidate.x0) * (candidate.z1 - candidate.z0)
				if pick <= 0 then
					zone = candidate
					break
				end
			end
			local x = rng:NextNumber(zone.x0, zone.x1)
			local z = rng:NextNumber(zone.z0, zone.z1)
			Markers.loot(parent, world(x, zone.y + 0.8, z), "Floor", location.tier, location.name)
		end
	end
	for i = 1, math.min(counts.bins, #plan.bins) do
		local b = plan.bins[i]
		Markers.loot(parent, world(b[1], b[2] + 0.25, b[3], b[4]), "Bin", location.tier, location.name)
	end
	for i = 1, math.min(counts.racks, #plan.racks) do
		local r = plan.racks[i]
		Markers.loot(parent, world(r[1], r[2], r[3], r[4]), "Rack", location.tier, location.name)
	end
	local function site(tag: string, spot: { number }?, wanted: number)
		if spot and wanted > 0 then
			Markers.site(parent, world(spot[1], spot[2], spot[3], spot[4]), tag, location.name)
		end
	end
	if plan.vault then
		Markers.loot(
			parent,
			world(plan.vault[1], plan.vault[2], plan.vault[3]),
			"Vault",
			location.tier,
			location.name
		)
	end
	site(Markers.BeaconTag, plan.beacon, counts.beacons)
	site(Markers.ConsoleTag, plan.console, counts.consoles)
	site(Markers.SurveyTag, plan.survey, counts.survey)
	return counts
end

--[[
	Care package sites: open flat ground at least 150 studs from every location, no water, no road,
	with open sky (a ray 300 studs up hits nothing). Deterministic.
]]
function Markers.carePackages(
	parent: Instance,
	centre: Vector3,
	count: number,
	groundIfGood: (x: number, z: number) -> number?
): number
	local rng = Random.new(1207 + 99)
	local made = 0
	local placed: { { number } } = {}
	local rayParams = RaycastParams.new()
	for _ = 1, count * 80 do
		if made >= count then
			break
		end
		local half = 1900
		local x, z = rng:NextNumber(-half, half), rng:NextNumber(-half, half)
		local tooClose = false
		for _, other in placed do
			if (other[1] - x) ^ 2 + (other[2] - z) ^ 2 < 250 ^ 2 then
				tooClose = true
			end
		end
		local ground = if tooClose then nil else groundIfGood(x, z)
		if ground then
			local y = centre.Y + ground + 0.5
			local position = Vector3.new(centre.X + x, y, centre.Z + z)
			local from = position + Vector3.new(0, 20, 0)
			local blocked = Workspace:Raycast(from, Vector3.new(0, 300, 0), rayParams)
			if not blocked then
				Markers.loot(parent, CFrame.new(position), "CarePackageSite", "High", "Open ground")
				table.insert(placed, { x, z })
				made += 1
			end
		end
	end
	return made
end

-- Follows the Studio debug attribute so markers can be toggled while playing.
function Markers.watchDebug()
	local function refresh()
		local show = Workspace:GetAttribute("DriftlineShowMarkers") == true
		for _, tag in { Markers.LootTag, Markers.BeaconTag, Markers.ConsoleTag, Markers.SurveyTag } do
			for _, instance in CollectionService:GetTagged(tag) do
				if instance:IsA("BasePart") then
					paint(instance, show)
				end
			end
		end
	end
	Workspace:GetAttributeChangedSignal("DriftlineShowMarkers"):Connect(refresh)
	refresh()
end

return Markers
