-- Presentation only. No inventory mutations or distance exemptions.
local Focus = {}
function Focus.score(distance: number, alignment: number, limit: number): number
	if distance > limit or alignment < 0.80 or alignment ~= alignment then
		return math.huge
	end
	return distance + (1 - math.min(1, alignment)) * 42
end
return Focus
