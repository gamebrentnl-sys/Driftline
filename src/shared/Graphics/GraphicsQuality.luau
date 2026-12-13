--[[
	GraphicsQuality

	Five quality presets that scale the extras Driftline adds on top of what
	Roblox already does. Roblox itself lowers shadow distance, lighting detail
	and draw distance as a player's graphics level drops; a LocalScript can't
	override that, and we don't try to. We only scale our own content:

	  BloomScale / SunRaysScale   post-processing intensity
	  ShadowLights                how many nearby local lights may cast
	                              shadows (the main cost in lit interiors).
	                              Capped at 12 on every tier: the engine
	                              flickers above ~16 shadowed lights.
	  EffectScale                 particle counts of combat effects (sparks,
	                              smoke, dust); casings and scorch marks too
	  Decor                       decorative detail parts tagged "DriftlineDecor"
	                              (cables, bolts, small trims) are hidden below this
	  Clouds                      the cloud layer
	  CinematicPost               allows the stronger cinematic grade (Cinematic
	                              only; meant for screenshots and menus)

	What we never cut, on any preset, because gameplay depends on it:
	  - Atmosphere (haze): cheap, and it gives depth and separates near/far.
	  - Color correction: one full-screen pass, so every device sees the same
	    colors and contrast.
	  - Sun and ambient light, muzzle flashes, tracers, hit sparks on players,
	    shields. Every preset shows the same combat information.

	How the preset is picked (client side, see Graphics.client.luau):
	  1. The player's graphics slider (Esc > Settings > Graphics Quality) if it
	     is set manually: 1-3 Low, 4-6 Medium, 7-8 High, 9-10 Ultra.
	  2. On Automatic: phones and tablets start on Medium, others on High.
	  3. If the frame rate stays under LowFpsThreshold for LowFpsSeconds, step
	     down one preset (never back up on its own, so it doesn't flicker).
	  [ in Play mode cycles presets by hand, including Cinematic.
]]

export type Tier = "Cinematic" | "Ultra" | "High" | "Medium" | "Low"

export type TierSettings = {
	BloomScale: number,
	SunRaysScale: number,
	EffectScale: number,
	Decor: boolean,
	Clouds: boolean,
	CinematicPost: boolean,
	ShadowLights: number, -- max local lights casting shadows near the camera (see ShadowBudget)
}

local GraphicsQuality = {}

GraphicsQuality.Order = { "Ultra", "High", "Medium", "Low", "Cinematic" } :: { Tier }

-- The settings menu (HUD, P key) shows a preset picker when this is true.
-- It writes ChoiceAttribute on the LocalPlayer: "Auto" or a name from Order.
-- Graphics.client applies it ("Auto" = device-based pick + fps watchdog).
GraphicsQuality.SupportsPlayerChoice = true
GraphicsQuality.ChoiceAttribute = "DL_GraphicsQuality"

GraphicsQuality.Tiers = {
	Cinematic = {
		BloomScale = 1.25,
		SunRaysScale = 1.5,
		EffectScale = 1.5,
		Decor = true,
		Clouds = true,
		CinematicPost = true,
		ShadowLights = 12,
	},
	Ultra = {
		BloomScale = 1,
		SunRaysScale = 1,
		EffectScale = 1.3,
		Decor = true,
		Clouds = true,
		CinematicPost = false,
		ShadowLights = 12,
	},
	High = {
		BloomScale = 1,
		SunRaysScale = 1,
		EffectScale = 1,
		Decor = true,
		Clouds = true,
		CinematicPost = false,
		ShadowLights = 10,
	},
	Medium = {
		BloomScale = 0.8,
		SunRaysScale = 0.5,
		EffectScale = 0.7,
		Decor = true,
		Clouds = true,
		CinematicPost = false,
		ShadowLights = 5,
	},
	Low = {
		BloomScale = 0,
		SunRaysScale = 0,
		EffectScale = 0.4,
		Decor = false,
		Clouds = false,
		CinematicPost = false,
		ShadowLights = 0,
	},
} :: { [Tier]: TierSettings }

-- Attribute on the local player that other client systems (effects) read.
GraphicsQuality.Attribute = "DriftlineQuality"
-- CollectionService tag for purely decorative parts that Low hides.
GraphicsQuality.DecorTag = "DriftlineDecor"

-- Step down a preset when the average frame rate stays below this...
GraphicsQuality.LowFpsThreshold = 40
-- ...for this many seconds in a row.
GraphicsQuality.LowFpsSeconds = 6
-- Don't judge the frame rate in the first seconds after joining (loading hitches).
GraphicsQuality.WarmupSeconds = 8

-- Maps the Roblox graphics slider (1-10) to a preset.
function GraphicsQuality.tierFromLevel(level: number): Tier
	if level <= 3 then
		return "Low"
	elseif level <= 6 then
		return "Medium"
	elseif level <= 8 then
		return "High"
	end
	return "Ultra"
end

function GraphicsQuality.lower(tier: Tier): Tier
	if tier == "Cinematic" then
		return "Ultra"
	elseif tier == "Ultra" then
		return "High"
	elseif tier == "High" then
		return "Medium"
	end
	return "Low"
end

function GraphicsQuality.next(tier: Tier): Tier
	local order = GraphicsQuality.Order
	for i, name in order do
		if name == tier then
			return order[i % #order + 1]
		end
	end
	return order[1]
end

-- Effect multiplier for the local player's preset (1 when unknown / on the server).
function GraphicsQuality.effectScale(player: Player?): number
	if not player then
		return 1
	end
	local tier = player:GetAttribute(GraphicsQuality.Attribute)
	local settings = if typeof(tier) == "string" then (GraphicsQuality.Tiers :: any)[tier] else nil
	return if settings then settings.EffectScale else 1
end

return GraphicsQuality
