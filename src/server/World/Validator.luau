--[[
	Validator

	Level-design checks for the authored locations, run on Play in Studio
	only (never on live servers). Prints one report per location:

	  - Routes: every probe route is swept with a character-sized box
	    (2.2 x 4.4 x 2.2 standing, 2.2 x 2.4 x 2.2 for "crouch" routes)
	    starting 1.0 above the feet, against colliding geometry only. A hit
	    means the route is blocked: something too low, too narrow or in
	    the way. The report names the part that blocked it.
	  - Ramps: every ramp built by WorldKit.ramp records its slope; any
	    above 35 degrees is reported (walk limit is ~45, slides need margin).
	  - Detail collision: parts tagged DriftlineDecor that still collide.

	These checks catch layout mistakes. They do not replace playing it: feel,
	sightlines and fights still need a human in Studio.
]]

local CollectionService = game:GetService("CollectionService")
local Workspace = game:GetService("Workspace")

local Validator = {}

local STAND = Vector3.new(2.2, 4.4, 2.2)
local CROUCH = Vector3.new(2.2, 2.4, 2.2)
local FOOT_CLEARANCE = 1.0 -- covers a 35-degree slope under the box edge

type Probe = { name: string, points: { { number } }, crouch: boolean? }

local function sweep(params: RaycastParams, from: Vector3, to: Vector3, size: Vector3): RaycastResult?
	local lift = Vector3.new(0, FOOT_CLEARANCE + size.Y / 2, 0)
	local a, b = from + lift, to + lift
	local direction = b - a
	if direction.Magnitude < 0.05 then
		return nil
	end
	-- Start inside nothing: check the start box first, then sweep.
	local overlap = OverlapParams.new()
	overlap.FilterType = params.FilterType
	overlap.FilterDescendantsInstances = params.FilterDescendantsInstances
	overlap.RespectCanCollide = true
	local inside = Workspace:GetPartBoundsInBox(CFrame.lookAt(a, b), size, overlap)
	if #inside > 0 then
		return { Instance = inside[1], Position = a, Normal = Vector3.yAxis, Distance = 0 } :: any
	end
	return Workspace:Blockcast(CFrame.lookAt(a, b), size, direction, params)
end

function Validator.run(name: string, origin: CFrame, probes: { Probe }, roots: { Instance })
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Include
	params.FilterDescendantsInstances = roots
	params.RespectCanCollide = true

	local lines = {}
	local failures = 0
	for _, probe in probes do
		local size = if probe.crouch then CROUCH else STAND
		local blocked: string? = nil
		for i = 1, #probe.points - 1 do
			local p0, p1 = probe.points[i], probe.points[i + 1]
			local a = (origin * CFrame.new(p0[1], p0[2], p0[3])).Position
			local b = (origin * CFrame.new(p1[1], p1[2], p1[3])).Position
			-- Rising legs (ramps) are checked in short steps so the box
			-- follows the slope instead of cutting through it.
			local steps = math.max(1, math.ceil(math.abs(b.Y - a.Y) / 0.5))
			for s = 1, steps do
				local s0 = a:Lerp(b, (s - 1) / steps)
				local s1 = a:Lerp(b, s / steps)
				local hit = sweep(params, s0, s1, size)
				if hit then
					local local0 = origin:PointToObjectSpace(hit.Position)
					blocked = string.format(
						"leg %d blocked by %s near (%.0f, %.0f, %.0f)",
						i,
						hit.Instance:GetFullName(),
						local0.X,
						local0.Y,
						local0.Z
					)
					break
				end
			end
			if blocked then
				break
			end
		end
		if blocked then
			failures += 1
			table.insert(lines, "  FAIL  " .. probe.name .. ": " .. blocked)
		else
			table.insert(lines, "  ok    " .. probe.name)
		end
	end

	local steep, decorColliding = 0, 0
	for _, root in roots do
		for _, item in root:GetDescendants() do
			local slope = item:GetAttribute("SlopeDegrees")
			if slope and slope > 35 then
				steep += 1
				table.insert(
					lines,
					string.format("  FAIL  ramp %s is %.1f degrees", item:GetFullName(), slope)
				)
			end
			if
				item:IsA("BasePart")
				and item.CanCollide
				and CollectionService:HasTag(item, "DriftlineDecor")
			then
				decorColliding += 1
			end
		end
	end
	if decorColliding > 0 then
		table.insert(lines, string.format("  FAIL  %d decor parts collide", decorColliding))
	end
	print(
		string.format(
			"[World] %s validation: %d/%d routes clear, %d steep ramps, %d colliding decor\n%s",
			name,
			#probes - failures,
			#probes,
			steep,
			decorColliding,
			table.concat(lines, "\n")
		)
	)
	return failures + steep + decorColliding == 0
end

return Validator
