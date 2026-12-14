--[[
	LobbyLayout (pure)

	Where every piece of the lobby UI sits (spec 11, 6.5), in design pixels. A pure function
	of the viewport, the safe area, the Roblox top bar and whether the side panel is open, so
	every resolution is a Lune test.

	  local layout = LobbyLayout.solve(width, height, safe, topbarInset, panelOpen)

	topbarInset = how many design px at the top of the viewport are covered by Roblox's own
	buttons (0 when the ScreenGui already starts below them). The tab bar always sits below it.
]]

local LobbyConfig = require(script.Parent.LobbyConfig)

local LobbyLayout = {}

export type Rect = { x: number, y: number, w: number, h: number }
export type Safe = { top: number, left: number, right: number, bottom: number }
export type Layout = {
	mode: string, -- "full" | "narrow" | "compact"
	tabBar: Rect,
	logo: Rect,
	tabsArea: Rect,
	tabs: { Rect },
	tabsScroll: boolean,
	squad: Rect,
	settings: Rect,
	play: Rect, -- the whole stack: mode card, big button, fill chip
	card: Rect,
	button: Rect,
	chip: Rect,
	sidePanel: Rect,
	chat: Rect,
	lineupScreenX: number,
}

local S2, S3, S4 = 8, 12, 16
local TAB_COUNT = 3
local COLLAPSED_PANEL = 48

local function rect(x: number, y: number, w: number, h: number): Rect
	return { x = x, y = y, w = math.max(w, 0), h = math.max(h, 0) }
end

function LobbyLayout.solve(
	width: number,
	height: number,
	safe: Safe,
	topbarInset: number,
	panelOpen: boolean
): Layout
	local ui = LobbyConfig.Ui
	local mode = if width < ui.CompactWidth
		then "compact"
		elseif width < ui.NarrowWidth then "narrow"
		else "full"
	local compact = mode == "compact"
	-- Short screens (phone landscape) get the small stack and tab bar whatever their width.
	local short = compact or height < 520
	local edge = if mode == "full" then 32 elseif mode == "narrow" then 24 else 16
	local tabHeight = if short then 48 else ui.TabHeight
	local tabWidth = if mode == "full" then ui.TabMinWidth elseif mode == "narrow" then 140 else 120
	local iconWidth = if mode == "full" then 150 elseif mode == "narrow" then 56 else 44
	local logoWidth = if mode == "full" then 170 elseif mode == "narrow" then 48 else 0

	local left = safe.left + edge
	local right = width - safe.right - edge
	local bottom = height - safe.bottom - edge
	local top = topbarInset + S2 + safe.top

	local panelWidth = if panelOpen then math.min(ui.PanelWidth, math.floor(width * 0.36)) else 0

	-- Tab bar.
	local barRight = right - panelWidth - (if panelOpen then S4 else 0)
	local bar = rect(left, top, barRight - left, tabHeight)
	local logo = rect(left, top, logoWidth, tabHeight)
	local settings = rect(bar.x + bar.w - iconWidth, top, iconWidth, tabHeight)
	local squad = rect(settings.x - S2 - iconWidth, top, iconWidth, tabHeight)
	local tabsX = logo.x + logo.w + (if logoWidth > 0 then S3 else 0)
	local available = math.max(0, squad.x - S2 - tabsX)
	local strip = math.min(available, TAB_COUNT * tabWidth)
	local start = math.clamp((width - strip) * 0.5, tabsX, math.max(tabsX, tabsX + available - strip))
	local tabsArea = rect(math.floor(start), top, strip, tabHeight)
	local tabs = {}
	for index = 1, TAB_COUNT do
		table.insert(tabs, rect(tabsArea.x + (index - 1) * tabWidth, top, tabWidth, tabHeight))
	end
	local tabsScroll = TAB_COUNT * tabWidth > tabsArea.w

	-- Play panel (bottom left).
	local cardHeight = if short then 100 else ui.CardHeight
	local buttonHeight = if short then 72 else ui.ButtonHeight
	local chipHeight = if short then 32 else 36
	local gap = if short then S2 else S3
	local playWidth = math.min(ui.PlayWidth, right - left, math.max(266, math.floor(width * 0.34)))
	local stack = cardHeight + gap + buttonHeight + gap + chipHeight
	local playTop = bottom - stack
	local card = rect(left, playTop, playWidth, cardHeight)
	local button = rect(left, card.y + cardHeight + gap, playWidth, buttonHeight)
	local chip = rect(left, button.y + buttonHeight + gap, playWidth, chipHeight)
	local play = rect(left, playTop, playWidth, stack)

	-- Side panel (right). Collapsed it is a small tab under the top row.
	local side
	if panelOpen then
		side = rect(right - panelWidth, top, panelWidth, bottom - top)
	else
		side = rect(right - COLLAPSED_PANEL, top + tabHeight + S2, COLLAPSED_PANEL, 120)
	end

	-- Chat line: bottom, between the play panel and the side panel.
	local chatLeft = play.x + play.w + S4
	local chatRight = (if panelOpen then side.x else right) - S4
	local chatWidth = chatRight - chatLeft
	local chat = if chatWidth >= 200 and not compact
		then rect(chatRight - math.min(355, chatWidth), bottom - 40, math.min(355, chatWidth), 40)
		else rect(chatLeft, bottom - 40, 0, 0)

	return {
		mode = mode,
		tabBar = bar,
		logo = logo,
		tabsArea = tabsArea,
		tabs = tabs,
		tabsScroll = tabsScroll,
		squad = squad,
		settings = settings,
		play = play,
		card = card,
		button = button,
		chip = chip,
		sidePanel = side,
		chat = chat,
		lineupScreenX = if panelOpen then LobbyConfig.Lineup.ScreenXPanelOpen else 0.5,
	}
end

function LobbyLayout.picker(width: number, height: number, count: number)
	local vertical = width < 690 and height >= 440
	local gap = 12
	local n = math.max(1, count)
	local w = math.min(
		410,
		math.floor((width - 36 - (if vertical then 0 else gap * (n - 1))) / (if vertical then 1 else n))
	)
	local h = math.min(
		242,
		math.floor((height - 110 - (if vertical then gap * (n - 1) else 0)) / (if vertical then n else 1))
	)
	return {
		vertical = vertical,
		w = w,
		h = h,
		width = if vertical then w else n * w + (n - 1) * gap,
		height = if vertical then n * h + (n - 1) * gap else h,
	}
end

return LobbyLayout
