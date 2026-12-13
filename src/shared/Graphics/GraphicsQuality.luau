--[[
	GraphicsQuality

	Three quality tiers that scale our own post-processing on top of what
	Roblox already does. Roblox itself lowers shadow distance, lighting
	detail and draw distance as a player's graphics level drops; we only
	trim the extras we add (sun rays, bloom), which matter most on phones.

	What we never cut, on any tier, because gameplay depends on it:
	  - Atmosphere (haze): it is cheap, and it is what gives depth and
	    separates near from far.
	  - Color correction: one cheap full-screen pass. Keeping it means a
	    phone player sees the same colors and contrast as a PC player.
	  - Sun and ambient light settings.

	How the tier is picked (client side, see Graphics.client.luau):
	  1. The player's graphics slider (Esc > Settings > Graphics Quality) if
	     it is set manually: 1-3 Low, 4-7 Medium, 8-10 High.
	  2. If it is on Automatic: phones and tablets start on Medium, others
	     on High.
	  3. Either way, if the frame rate stays under LowFpsThreshold for
	     LowFpsSeconds, we step down one tier (once per step, never back up
	     on its own, so it doesn't flicker).
	  [ in Play mode cycles the tier by hand for testing.
]]

export type Tier = "High" | "Medium" | "Low"

export type TierSettings = {
	BloomScale: number, -- Multiplies preset bloom intensity. 0 turns bloom off.
	SunRaysScale: number, -- Multiplies preset sun ray intensity. 0 turns them off.
}

local GraphicsQuality = {}

GraphicsQuality.Order = { "High", "Medium", "Low" } :: { Tier }

GraphicsQuality.Tiers = {
	High = { BloomScale = 1, SunRaysScale = 1 },
	Medium = { BloomScale = 0.8, SunRaysScale = 0.5 },
	Low = { BloomScale = 0, SunRaysScale = 0 },
} :: { [Tier]: TierSettings }

-- Step down a tier when the average frame rate stays below this...
GraphicsQuality.LowFpsThreshold = 40
-- ...for this many seconds in a row.
GraphicsQuality.LowFpsSeconds = 6
-- Don't judge the frame rate in the first seconds after joining (loading hitches).
GraphicsQuality.WarmupSeconds = 8

-- Maps the Roblox graphics slider (1-10) to a tier.
function GraphicsQuality.tierFromLevel(level: number): Tier
	if level <= 3 then
		return "Low"
	elseif level <= 7 then
		return "Medium"
	end
	return "High"
end

function GraphicsQuality.lower(tier: Tier): Tier
	if tier == "High" then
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

return GraphicsQuality
