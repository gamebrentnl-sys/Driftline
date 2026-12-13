--[[
	ViewCoverage

	How much of the screen the viewmodel covers (spec 10, section 5.1). Pure maths:
	project camera-space points with a vertical FOV, rasterise the 2D convex hull of
	every part's points onto a small grid, return the filled fraction. The in-game
	debug tool (ViewmodelDebug) and the Lune framing tests share this.
]]

local ViewCoverage = {}

-- Camera space (x right, y up, -z forward) -> normalised screen (0..1, y down), or nil behind the camera.
function ViewCoverage.project(point: Vector3, verticalFov: number, aspect: number): (number?, number?)
	if point.Z >= -0.01 then
		return nil, nil
	end
	local t = math.tan(math.rad(verticalFov) / 2)
	local nx = point.X / (-point.Z * t * aspect)
	local ny = point.Y / (-point.Z * t)
	return 0.5 + nx * 0.5, 0.5 - ny * 0.5
end

-- Convex hull (monotone chain) of { {x, y}, ... }.
function ViewCoverage.hull(points: { { number } }): { { number } }
	local pts = table.clone(points)
	table.sort(pts, function(a, b)
		if a[1] == b[1] then
			return a[2] < b[2]
		end
		return a[1] < b[1]
	end)
	local n = #pts
	if n < 3 then
		return pts
	end
	local function cross(o, a, b)
		return (a[1] - o[1]) * (b[2] - o[2]) - (a[2] - o[2]) * (b[1] - o[1])
	end
	local lower = {}
	for _, p in pts do
		while #lower >= 2 and cross(lower[#lower - 1], lower[#lower], p) <= 0 do
			table.remove(lower)
		end
		table.insert(lower, p)
	end
	local upper = {}
	for i = n, 1, -1 do
		local p = pts[i]
		while #upper >= 2 and cross(upper[#upper - 1], upper[#upper], p) <= 0 do
			table.remove(upper)
		end
		table.insert(upper, p)
	end
	table.remove(lower)
	table.remove(upper)
	for _, p in upper do
		table.insert(lower, p)
	end
	return lower
end

local function inside(hull: { { number } }, x: number, y: number): boolean
	local count = #hull
	if count < 3 then
		return false
	end
	for i = 1, count do
		local a, b = hull[i], hull[i % count + 1]
		if (b[1] - a[1]) * (y - a[2]) - (b[2] - a[2]) * (x - a[1]) < 0 then
			return false
		end
	end
	return true
end

-- Filled fraction (0..1) of a cols x rows grid covered by the hulls of the point sets.
function ViewCoverage.fraction(pointSets: { { { number } } }, cols: number?, rows: number?): number
	cols = cols or 96
	rows = rows or 54
	local hulls = {}
	for _, set in pointSets do
		local hull = ViewCoverage.hull(set)
		if #hull >= 3 then
			table.insert(hulls, hull)
		end
	end
	local filled = 0
	for row = 0, rows - 1 do
		local y = (row + 0.5) / rows
		for col = 0, cols - 1 do
			local x = (col + 0.5) / cols
			for _, hull in hulls do
				if inside(hull, x, y) then
					filled += 1
					break
				end
			end
		end
	end
	return filled / (cols * rows)
end

return ViewCoverage
