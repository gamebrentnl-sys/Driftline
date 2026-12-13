--!strict
--[[
	HudLayout

	Pure layout engine for every in-play HUD element (no engine calls except
	Vector2), so Lune can test that nothing overlaps, everything stays inside
	the safe area and nothing sits under Roblox's top bar buttons.

	compute(canvas, safe, preset, state) -> { [ElementId]: Rect }
	  canvas  viewport / scale, in canvas pixels (UiScale.get())
	  safe    { left, top, right, bottom, topbar = { minX, maxX, bottom } } canvas px
	          (SafeArea.get()); left/top/right/bottom are edge margins,
	          topbar.bottom = 0 means no Roblox top bar controls.
	  preset  "Desktop" | "Compact" | "TenFoot"
	  state   LayoutState (see below)

	Modules read their rect from here once per layout change, never per frame.
	Spec: docs/specs/hud-interface.md section 7.
]]

export type Rect = { x: number, y: number, w: number, h: number }
export type Safe = {
	left: number,
	top: number,
	right: number,
	bottom: number,
	topbar: { minX: number, maxX: number, bottom: number },
}
export type LayoutState = {
	inMatch: boolean?,
	mapShown: boolean?,
	squadCount: number?, -- squad mates shown as cards (0-3)
	hasConsumables: boolean?,
	hasOrdnance: boolean?,
	skydiving: boolean?,
}

local HudLayout = {}

local S1, S2, S3, S4, S6 = 4, 8, 12, 16, 24

-- Compact is for phones and small tablets: type is boosted so the smallest
-- caption (15 design px at scale 0.55) still measures at least 11 px.
HudLayout.CompactTextBoost = 1.35
HudLayout.MinCaptionDesign = 15
HudLayout.MinPhysicalText = { Desktop = 12, TenFoot = 12, Compact = 11 }

-- Smallest text size (design px) an element draws; the layout test multiplies
-- by the scale. Everything a player reads is >= 15 (spec 4.1).
HudLayout.MinTextSize = {
	Minimap = 15,
	RingPanel = 15,
	AreaLine = 15,
	LobbyStatus = 16,
	Compass = 15,
	Banner = 15,
	SkydiveReadout = 15,
	Counters = 15,
	KillFeed = 18,
	RangeStatsStrip = 15,
	Portrait = 15,
	NameRow = 15,
	ShieldBar = 15,
	HealthBar = 15,
	VitalsNumbers = 20,
	Tactical = 15,
	SquadCards = 15,
	CommsFeed = 18,
	Ultimate = 15,
	Toast = 18,
	HintRow = 15,
	WeaponCard = 15,
	WeaponTabs = 15,
	Ordnance = 20,
	Consumables = 20,
	PickupFeed = 18,
	Prompt = 15,
	UseBar = 18,
}

-- Pairs of elements that are never on screen together (or are stacked by design).
HudLayout.AllowedOverlaps = {
	{ "Prompt", "UseBar" }, -- a prompt turns into the use bar while holding
	{ "Prompt", "SkydiveReadout" }, -- nothing to interact with while skydiving
	{ "UseBar", "SkydiveReadout" },
}

local function rect(x: number, y: number, w: number, h: number): Rect
	return { x = x, y = y, w = w, h = h }
end

function HudLayout.presetFor(displaySize: string?, touchOnly: boolean?): string
	if displaySize == "Small" or touchOnly == true then
		return "Compact"
	elseif displaySize == "Large" then
		return "TenFoot"
	end
	return "Desktop"
end

-- Top of the left column (canvas px): below the Roblox top bar when it sits
-- left of x = topbar.minX, otherwise the normal margin (spec 5.3).
function HudLayout.leftColumnTop(safe: Safe): number
	local bar = safe.topbar
	if bar.bottom > 0 and bar.minX > safe.left then
		return math.max(safe.top, bar.bottom + S3)
	end
	return safe.top
end

function HudLayout.compute(
	canvas: Vector2,
	safe: Safe,
	preset: string,
	state: LayoutState
): { [string]: Rect }
	local compact = preset == "Compact"
	local out: { [string]: Rect } = {}
	local L = safe.left
	local R = canvas.X - safe.right
	local T = safe.top
	local B = canvas.Y - safe.bottom
	local cx = canvas.X / 2
	local cy = canvas.Y / 2
	local inMatch = state.inMatch == true
	local mates = math.clamp(state.squadCount or 0, 0, 3)

	-- Compact: raise the bottom blocks clear of Roblox's touch thumbstick and jump button.
	local liftLeft = if compact then 150 else 0
	local liftRight = if compact then 130 else 0
	local BL = B - liftLeft
	local BR = B - liftRight

	-- ── Top left column ───────────────────────────────────────────────
	local Tl = HudLayout.leftColumnTop(safe)
	local mapSize = if compact then 176 else 240
	if inMatch or state.mapShown == true then
		out.Minimap = rect(L, Tl, mapSize, mapSize)
		out.RingPanel = rect(L, Tl + mapSize + S2, mapSize, 56)
		out.AreaLine = rect(L, Tl + mapSize + S2 + 56 + S1, mapSize, 20)
	else
		out.LobbyStatus = rect(L, Tl, 360, 56)
	end

	-- ── Top centre ────────────────────────────────────────────────────
	local compassW = if compact then 360 else 600
	out.Compass = rect(cx - compassW / 2, T, compassW, 44)
	-- 600 wide (spec says 720): at the 1600 px minimum canvas 720 would hit the kill feed.
	local bannerW = if compact then 480 else 600
	out.Banner = rect(cx - bannerW / 2, T + 44 + S6, bannerW, 72)
	if state.skydiving == true then
		out.SkydiveReadout = rect(cx - 180, canvas.Y - 260, 360, 44)
	end

	-- ── Top right ─────────────────────────────────────────────────────
	if inMatch then
		out.Counters = rect(R - 318, T, 318, 44)
		local feedLines = if compact then 3 else 5
		out.KillFeed = rect(R - 460, T + 44 + S2, 460, feedLines * 30)
	else
		out.RangeStatsStrip = rect(R - 320, T, 320, 120)
	end

	-- ── Bottom left: vitals, squad cards, comms ───────────────────────
	out.Portrait = rect(L, BL - 64, 64, 64)
	out.NameRow = rect(L + 76, BL - 64, 300, 22)
	out.ShieldBar = rect(L + 76, BL - 40, 300, 14)
	out.HealthBar = rect(L + 76, BL - 20, 300, 12)
	out.VitalsNumbers = rect(L + 76 + 300 + S1, BL - 40, 64, 32)
	out.Tactical = rect(L + 76 + 300 + S4 + 64 + S4, BL - 64, 64, 64)
	-- Tactical sits after the numbers column so the two never overlap.
	local above = BL - 64 - S4
	local commsLines = if compact then 2 else 4
	if compact then
		-- Short touch screens: squad cards and comms sit at the top, right of the minimap column,
		-- so the thumbstick and the vitals at the bottom left never collide.
		local hasMap = out.Minimap ~= nil
		local columnX = if hasMap then L + mapSize + S4 else L
		local columnTop = if hasMap then Tl else Tl + 56 + S2
		local belowCards = columnTop
		if mates > 0 then
			local h = mates * 46 + (mates - 1) * S2
			out.SquadCards = rect(columnX, columnTop, 280, h)
			belowCards = columnTop + h + S2
		end
		out.CommsFeed = rect(columnX, belowCards, 300, commsLines * 24)
	else
		if mates > 0 then
			local h = mates * 46 + (mates - 1) * S2
			out.SquadCards = rect(L, above - h, 280, h)
			above -= h + S2
		end
		out.CommsFeed = rect(L, above - commsLines * 24, 420, commsLines * 24)
	end

	-- ── Bottom centre ─────────────────────────────────────────────────
	local ult = if compact then 64 else 80
	out.Ultimate = rect(cx - ult / 2, B - ult, ult, ult)
	local toastBottom = B - ult - S6
	if not inMatch and not compact then -- touch players have no key hints
		out.HintRow = rect(cx - 320, toastBottom - 24, 640, 24)
		toastBottom -= 24 + S2
	end
	out.Toast = rect(cx - 180, toastBottom - 32, 360, 32)

	-- ── Bottom right ──────────────────────────────────────────────────
	local cardW = if compact then 280 else 340
	local cardH = if compact then 80 else 92
	out.WeaponCard = rect(R - cardW, BR - cardH, cardW, cardH)
	out.WeaponTabs = rect(R - cardW, BR - cardH - S1 - 28, cardW, 28)
	out.PickupFeed = rect(R - cardW, BR - cardH - S1 - 28 - S2 - 72, cardW, 72)
	local x = R - cardW - S2
	if state.hasOrdnance == true then
		out.Ordnance = rect(x - 56, BR - 56, 56, 56)
		x -= 56 + S2
	end
	if state.hasConsumables == true and not compact then
		out.Consumables = rect(x - 204, BR - 48, 204, 48)
	end

	-- ── Centre ────────────────────────────────────────────────────────
	out.Prompt = rect(cx - 180, cy + 110, 360, 56)
	out.UseBar = rect(cx - 120, cy + 126, 240, 40)

	-- Everything must be right of the top bar when it shares a row with it.
	return out
end

local function intersects(a: Rect, b: Rect): boolean
	return a.x < b.x + b.w and b.x < a.x + a.w and a.y < b.y + b.h and b.y < a.y + a.h
end
HudLayout.intersects = intersects

local function isAllowed(a: string, b: string): boolean
	for _, pair in HudLayout.AllowedOverlaps do
		if (pair[1] == a and pair[2] == b) or (pair[1] == b and pair[2] == a) then
			return true
		end
	end
	return false
end

-- Problems with a computed layout (empty = fine): outside the safe area,
-- overlapping another element, or inside the top bar's band.
function HudLayout.validate(rects: { [string]: Rect }, canvas: Vector2, safe: Safe): { string }
	local problems = {}
	local names = {}
	for name in rects do
		table.insert(names, name)
	end
	table.sort(names)
	local eps = 0.01
	for _, name in names do
		local r = rects[name]
		if
			r.x < safe.left - eps
			or r.y < safe.top - eps
			or r.x + r.w > canvas.X - safe.right + eps
			or r.y + r.h > canvas.Y - safe.bottom + eps
		then
			-- The centre prompt may sit anywhere inside the canvas; everything else obeys the safe area.
			table.insert(problems, `{name} is outside the safe area`)
		end
		local bar = safe.topbar
		if bar.bottom > 0 and r.y < bar.bottom and r.x < bar.minX then
			table.insert(problems, `{name} is inside the top bar band`)
		end
	end
	for i = 1, #names do
		for j = i + 1, #names do
			local a, b = names[i], names[j]
			if intersects(rects[a], rects[b]) and not isAllowed(a, b) then
				table.insert(problems, `{a} overlaps {b}`)
			end
		end
	end
	return problems
end

return HudLayout
