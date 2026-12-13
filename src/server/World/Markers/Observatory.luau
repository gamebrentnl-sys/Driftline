--[[
	Marker placement for Old Observatory (built location).

	Counts come from MarkerPlan (full-map section 7.1). Positions are a first pass:
	spots are scattered between `inner` and `outer` studs from the centre and
	snapped to the first surface under a downward ray (roofs, floors under open
	sky, yards). Interiors need a hand pass in Studio with
	Workspace attribute DriftlineShowMarkers = true; move or add spots here.
]]

return {
	name = "Old Observatory",
	inner = 20,
	outer = 140,
	-- Extra hand-placed spots in the location's local frame: { kind, tier, x, y, z }. Add yours here.
	extra = {} :: { { string | number } },
}
