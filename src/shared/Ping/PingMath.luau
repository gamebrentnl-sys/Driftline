--[[
	PingMath

	Pure maths for the ping UI (no engine calls, tested in Lune).

	  wheelSector(offset, sectors, deadzone)  which wheel sector an offset points at
	  clampToEdge(point, depth, viewport, inset)  keep an off-screen marker on the screen edge
	  formatDistance(studs)                    "12 m", "105 m"
]]

local PingMath = {}

-- Sector 0 is straight up, increasing clockwise. Offsets are screen pixels
-- (+x right, +y DOWN). nil inside the deadzone.
function PingMath.wheelSector(offset: Vector2, sectors: number, deadzone: number): number?
	if offset.Magnitude < deadzone or sectors < 1 then
		return nil
	end
	local degrees = math.deg(math.atan2(offset.X, -offset.Y)) % 360
	local size = 360 / sectors
	return math.floor((degrees + size / 2) / size) % sectors
end

-- Angle (degrees, 0 = up, clockwise) of a sector's centre.
function PingMath.sectorAngle(sector: number, sectors: number): number
	return sector * 360 / sectors
end

-- point: projected position in pixels; depth: >0 in front of the camera, <0 behind
-- (WorldToViewportPoint's Z). Behind-camera points are mirrored through the
-- centre, so the marker sits at the edge on the side you must turn towards.
-- Returns position, onScreen (true only when in front and inside the inset
-- ellipse), and arrow angle (degrees, 0 = up, clockwise).
function PingMath.clampToEdge(
	point: Vector2,
	depth: number,
	viewport: Vector2,
	inset: number
): (Vector2, boolean, number)
	local centre = viewport / 2
	local d = point - centre
	local behind = depth < 0
	if behind then
		d = -d
		if d.Magnitude < 1 then
			d = Vector2.new(0, 1) -- exactly behind: put it at the bottom
		end
	end
	local hx = math.max(1, centre.X * (1 - inset))
	local hy = math.max(1, centre.Y * (1 - inset))
	local k = (d.X / hx) ^ 2 + (d.Y / hy) ^ 2
	local angle = math.deg(math.atan2(d.X, -d.Y)) % 360
	if not behind and k <= 1 then
		return point, true, angle
	end
	local scale = 1 / math.sqrt(math.max(k, 1e-6))
	return centre + d * scale, false, angle
end

-- 0.28 m per stud; 1 m steps under 100 m, 5 m steps above.
function PingMath.formatDistance(studs: number, studsToMetres: number?): string
	local metres = studs * (studsToMetres or 0.28)
	if metres < 100 then
		return string.format("%d m", math.floor(metres + 0.5))
	end
	return string.format("%d m", math.floor(metres / 5 + 0.5) * 5)
end

return PingMath
