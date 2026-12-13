--[[
	ShipRules (pure)

	Two small rules of the drop ship, kept free of Roblox so they can be tested:

	  nextJumpmaster  who gets the jumpmaster role when it is handed off
	  shouldUnlink    when the server cuts a follower loose from a leader that is
	                  too far away (a stuck formation after lag)
]]

local ShipRules = {}

export type Candidate = { userId: number, slot: number }

-- The linked passenger whose squad slot comes next after the current jumpmaster's,
-- wrapping around. nil when nobody else is linked.
function ShipRules.nextJumpmaster(linked: { Candidate }, currentSlot: number): number?
	local best: Candidate? = nil
	local bestDistance = math.huge
	for _, candidate in linked do
		if candidate.slot ~= currentSlot then
			-- Distance forward from the current slot, wrapping at the largest slot.
			local distance = candidate.slot - currentSlot
			if distance < 0 then
				distance += 1000
			end
			if distance < bestDistance then
				best = candidate
				bestDistance = distance
			end
		end
	end
	return if best then best.userId else nil
end

-- Returns (unlink, overSince): call each check with the previous overSince (nil when
-- the follower was in range). The follower is unlinked once it has been further than
-- maxGap for `grace` seconds in a row.
function ShipRules.shouldUnlink(
	gapMeters: number,
	overSince: number?,
	now: number,
	maxGap: number,
	grace: number
): (boolean, number?)
	if gapMeters <= maxGap then
		return false, nil
	end
	local since = overSince or now
	return now - since >= grace, since
end

return ShipRules
