--[[
	Placement

	Where ground-placed abilities (gate, wall) go. Shared so the client's
	predicted preview and the server's real object use the same spot.
]]

local Placement = {}

local MAX_DROP = 30 -- studs: how far down we look for ground in front of you
local MIN_UP = 0.7 -- surface must be at most ~45° steep

local function flatLook(direction: Vector3): Vector3?
	local flat = Vector3.new(direction.X, 0, direction.Z)
	if flat.Magnitude < 1e-3 then
		return nil
	end
	return flat.Unit
end

--[[
	Finds standable ground `distance` studs in front of `feet` along `direction`.
	Returns a CFrame on the ground facing the same way as `direction`, or nil
	(no ground, too steep, or a wall in the way).
]]
function Placement.groundInFront(
	feet: Vector3,
	direction: Vector3,
	distance: number,
	params: RaycastParams
): CFrame?
	local forward = flatLook(direction)
	if not forward then
		return nil
	end
	local chest = feet + Vector3.new(0, 3, 0)
	-- Stop early if a wall is in the way, so we never place through it.
	local blocked = workspace:Raycast(chest, forward * distance, params)
	local reach = distance
	if blocked then
		reach = math.max(0, (blocked.Position - chest).Magnitude - 2)
	end
	local above = chest + forward * reach
	local ground = workspace:Raycast(above, Vector3.new(0, -(3 + MAX_DROP), 0), params)
	if not ground or ground.Normal.Y < MIN_UP then
		return nil
	end
	return CFrame.lookAt(ground.Position, ground.Position + forward)
end

return Placement
