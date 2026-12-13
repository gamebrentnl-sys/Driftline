--[[
	LineupMath (pure)

	Slot order and framing numbers for the lobby's squad lineup (spec 11, 6.4).
	No engine calls, so the rules are Lune tests.
]]

local LineupMath = {}

export type Order = { centre: number, left: number?, right: number? }

-- You are always centre. The other members fill left, then right: the squad leader first,
-- then by user id, so the same people keep the same side on every client.
-- memberIds may include myUserId; at most two others are placed.
function LineupMath.order(myUserId: number, memberIds: { number }, leaderId: number?): Order
	local others: { number } = {}
	local seen: { [number]: boolean } = { [myUserId] = true }
	for _, userId in memberIds do
		if not seen[userId] then
			seen[userId] = true
			table.insert(others, userId)
		end
	end
	table.sort(others, function(a, b)
		local aLead = a == leaderId
		local bLead = b == leaderId
		if aLead ~= bLead then
			return aLead
		end
		return a < b
	end)
	return { centre = myUserId, left = others[1], right = others[2] }
end

-- Framing for the centre rig. rigHeight = studs from feet to head top. share = how much of the
-- viewport height the rig fills (0.72 to 0.76), feetShare = where the feet sit measured from
-- the top of the viewport (0.9 to 0.96).
-- Returns the vertical field the shot must show (studs) and the focus height above the feet.
function LineupMath.fit(
	rigHeight: number,
	share: number,
	feetShare: number
): { height: number, focusY: number }
	local height = rigHeight / share
	return { height = height, focusY = height * (feetShare - 0.5) }
end

-- Where the head top lands, as a share of the viewport height from the top, for a fit().
function LineupMath.headTopShare(rigHeight: number, share: number, feetShare: number): number
	return feetShare - rigHeight / (rigHeight / share)
end

return LineupMath
