--[[
	HudConfig

	Every tunable number for the player interface: minimap, compass, location
	announcements, screen effects and the developer overlay. Change a value,
	save, and press Play again.

	Player settings (written by the settings menu as LocalPlayer attributes)
	override some of these: DL_ReducedFlashes (calmer screen effects),
	DL_UiScale (HUD size, 1 = 100%), DL_MinimapRotate, DL_ShowCompass.
]]

local HudConfig = {}

-- The HUD is designed at this screen height and scaled to the real one.
HudConfig.ReferenceHeight = 1080
-- scale = clamp(min(x / 1920, y / 1080), MinScale, MaxScale). The 0.80 floor keeps
-- 15 px captions at 12 px or more in a small Studio window.
HudConfig.ReferenceWidth = 1920
HudConfig.MinScale = 0.80
HudConfig.MaxScale = 2.0
-- The corners need this much canvas (viewport / scale) to sit side by side. In a
-- window too small for that at MinScale the HUD shrinks further, down to
-- FitFloorScale, instead of letting elements overlap.
HudConfig.MinCanvasWidth = 1600
HudConfig.MinCanvasHeight = 900
HudConfig.FitFloorScale = 0.6

-- Calmer screen feedback: no pulsing low-health edge, softer flashes.
HudConfig.ReducedEffects = false

HudConfig.Minimap = {
	SizePx = 236, -- width and height on a 1080p screen
	RangeStuds = 760, -- world distance across the minimap
	Rotate = true, -- true: the map turns so you always face up; false: north up
	PoiLabels = true, -- show area names on the minimap
	MinPartFootprint = 5, -- skip parts smaller than this (studs) when drawing the map
	MaxParts = 2500, -- safety cap on drawn map pieces
	ForceFrameFallback = false, -- true: draw the terrain base layer as a grid of Frames (for testing the fallback)
	-- Places outside the match map that get their own minimap while you are
	-- inside them. name = an Instance anywhere in Workspace (first match),
	-- range = zoom (studs across), ceiling = leave out parts that start this
	-- high above the zone floor (so roofs don't cover interiors).
	Zones = {
		{ name = "CoilStation", label = "Coil Station", range = 260, ceiling = 14 },
		{ name = "DriftlineMapSlice", label = "Map slice", range = 760 },
	},
}

HudConfig.Compass = {
	Enabled = true,
	WidthPx = 600,
	DegreesVisible = 150,
}

HudConfig.Locations = {
	AnnounceRadius = 190, -- studs from an area's centre that count as "inside" it
	AnnounceTime = 3.2, -- seconds the "entering" banner stays up
}

HudConfig.Damage = {
	IndicatorTime = 1.1, -- seconds a damage direction arc stays up
	IndicatorRadius = 118, -- pixels from the screen centre
	MaxIndicators = 4,
	LowHealthFraction = 0.3, -- red screen edge below this share of health
}

-- Developer overlay (movement numbers, frame rate, ping, quality tier).
-- Hidden by default. Press the key to show or hide it. It works in Studio,
-- for the place owner, and for anyone whose Player has the boolean
-- attribute "DriftlineDeveloper".
HudConfig.Debug = {
	ToggleKey = Enum.KeyCode.F3,
	StartVisible = false,
	AllowEveryone = false, -- true lets every player open it (playtests)
}

return HudConfig
