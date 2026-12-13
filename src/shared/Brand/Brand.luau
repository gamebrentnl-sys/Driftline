--[[
	Brand

	Driftline's visual identity in one place: name, palette, typography,
	symbols (logo, role, manufacturer and faction marks) and the small UI
	building blocks every frontend screen uses, so the menu, loading screen
	and HUD read as one product.

	The palette matches the HUD's style (src/client/Hud/HudStyle.luau):
	  Ink      #0D1118  deepest background
	  Panel    #151B24  dark panels
	  Cyan     #48DDF4  primary accent: interactive, friendly, "you"
	  Amber    #FFC04A  secondary accent: highlights, rewards, warnings
	  Red      #ED4545  danger, enemies, defeat
	Accents are used sparingly: most of a screen is dark neutral with white
	text, and one accent tells you where to look.

	Shapes are angular: slanted cuts, thin rules and corner ticks. No rounded
	pills, no gradients beyond a subtle panel fade, no glow on text.

	Everything here is original. Do not add anything that imitates another
	game's logo, typeface pairing or HUD artwork.
]]

local Brand = {}

Brand.Name = "DRIFTLINE"
Brand.Tagline = "Ride the edge. Outlast the storm."

-- ─── Palette ────────────────────────────────────────────────────────────────
Brand.Colors = {
	Ink = Color3.fromRGB(13, 17, 24),
	Panel = Color3.fromRGB(21, 27, 36),
	PanelRaised = Color3.fromRGB(29, 37, 49),
	Line = Color3.fromRGB(44, 55, 70),
	Muted = Color3.fromRGB(138, 151, 168),
	Text = Color3.fromRGB(232, 237, 243),
	White = Color3.new(1, 1, 1),
	Cyan = Color3.fromRGB(72, 221, 244),
	CyanDeep = Color3.fromRGB(28, 127, 146),
	Amber = Color3.fromRGB(255, 192, 74),
	Red = Color3.fromRGB(237, 69, 69),
	Green = Color3.fromRGB(91, 224, 140),
}
local C = Brand.Colors

-- ─── Typography ─────────────────────────────────────────────────────────────
-- Titillium Web for everything you read (same as the HUD), Michroma only for
-- the wordmark and big display titles. Both ship with Roblox.
local TITILLIUM = "rbxasset://fonts/families/TitilliumWeb.json"
local MICHROMA = "rbxasset://fonts/families/Michroma.json"

Brand.Fonts = {
	Display = Font.new(MICHROMA, Enum.FontWeight.Regular),
	Title = Font.new(TITILLIUM, Enum.FontWeight.Bold),
	Heading = Font.new(TITILLIUM, Enum.FontWeight.SemiBold),
	Body = Font.new(TITILLIUM, Enum.FontWeight.Regular),
	Light = Font.new(TITILLIUM, Enum.FontWeight.Light),
}

Brand.TextSize = {
	Hero = 64,
	Title = 34,
	Heading = 22,
	Body = 17,
	Small = 14,
	Micro = 12,
}

-- Spacing scale (pixels at 100% UI scale).
Brand.Space = { XS = 4, S = 8, M = 14, L = 22, XL = 36 }

-- Motion: short and calm. Reduced motion turns these into instant changes.
Brand.Motion = {
	Fast = TweenInfo.new(0.14, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
	Normal = TweenInfo.new(0.28, Enum.EasingStyle.Quart, Enum.EasingDirection.Out),
	Slow = TweenInfo.new(0.6, Enum.EasingStyle.Quart, Enum.EasingDirection.Out),
}

-- ─── Roles, manufacturers, factions (original) ──────────────────────────────
-- Role marks are drawn by Brand.roleMark. The class colours come from
-- Shared.Abilities.Classes; this only names the symbol shape.
Brand.RoleSymbols = {
	Assault = "Spearhead", -- a forward wedge
	Skirmisher = "Chevrons", -- two stacked chevrons
	Recon = "Arcs", -- a dot with two sonar arcs
	Support = "Cross", -- a squared cross
	Controller = "Bulwark", -- three stacked slabs
}

-- Weapon makers in the Driftline world. Keyed by weapon id in GunplayConfig.
Brand.Manufacturers = {
	Halvard = {
		name = "Halvard Kinetics",
		blurb = "Coastal arms foundry. Rugged rifles built to shrug off salt and sand.",
		color = C.Cyan,
	},
	Corvane = {
		name = "Corvane Arms",
		blurb = "Compact close-quarters hardware for courier crews.",
		color = C.Amber,
	},
	Brackwater = {
		name = "Brackwater Foundry",
		blurb = "Heavy-gauge breaching tools turned sidearms.",
		color = C.Red,
	},
}
Brand.WeaponMaker = {
	Kestrel = "Halvard",
	Wisp = "Corvane",
	Breaker = "Brackwater",
}

-- Factions of the setting (used by menus and loading art captions).
Brand.Factions = {
	Meridian = {
		name = "Meridian Directorate",
		blurb = "Runs the research and defence sites along the storm coast.",
	},
	Couriers = { name = "Free Couriers", blurb = "Move anything through the storm belt, for a price." },
	Saltline = { name = "Saltline Syndicate", blurb = "Salvagers who strip what the storm leaves behind." },
}

-- Loading and menu tips. Only things that are true in the current build.
Brand.Tips = {
	"Slide down slopes to build speed: gravity keeps adding to your slide.",
	"Jump at the end of a slide to carry its speed into the air.",
	"Kestrel's Tailwind works in the air and recharges twice as fast while you move faster than a sprint.",
	"Crosswind Gate throws anyone who runs through it forward, enemies included. Shoot it down if it helps them.",
	"Ring damage ignores shields. Watch the timer at the top of the screen.",
	"The jumpmaster launches the whole squad. Press X while skydiving to break off and fly solo.",
	"Look straight down and hold W to dive faster; look level to glide further.",
	"Reload early: a tactical reload is faster than reloading an empty magazine.",
	"Headshots deal more damage, but only within each weapon's headshot range.",
	"Press B to switch fire mode on weapons that have more than one.",
}

-- ─── UI building blocks ─────────────────────────────────────────────────────

function Brand.frame(parent: Instance?, name: string, props: { [string]: any }?): Frame
	local f = Instance.new("Frame")
	f.Name = name
	f.BorderSizePixel = 0
	f.BackgroundColor3 = C.Panel
	if props then
		for key, value in props do
			(f :: any)[key] = value
		end
	end
	f.Parent = parent
	return f
end

function Brand.text(
	parent: Instance?,
	name: string,
	content: string,
	font: Font,
	size: number,
	color: Color3?,
	props: { [string]: any }?
): TextLabel
	local t = Instance.new("TextLabel")
	t.Name = name
	t.BackgroundTransparency = 1
	t.FontFace = font
	t.TextSize = size
	t.TextColor3 = color or C.Text
	t.Text = content
	t.TextXAlignment = Enum.TextXAlignment.Left
	t.TextYAlignment = Enum.TextYAlignment.Center
	t.Size = UDim2.new(1, 0, 0, size + 6)
	if props then
		for key, value in props do
			(t :: any)[key] = value
		end
	end
	t.Parent = parent
	return t
end

function Brand.stroke(parent: Instance, color: Color3?, transparency: number?, thickness: number?): UIStroke
	local s = Instance.new("UIStroke")
	s.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	s.Color = color or C.Line
	s.Transparency = transparency or 0
	s.Thickness = thickness or 1
	s.Parent = parent
	return s
end

function Brand.padding(parent: Instance, x: number, y: number?)
	local p = Instance.new("UIPadding")
	p.PaddingLeft = UDim.new(0, x)
	p.PaddingRight = UDim.new(0, x)
	p.PaddingTop = UDim.new(0, y or x)
	p.PaddingBottom = UDim.new(0, y or x)
	p.Parent = parent
	return p
end

function Brand.list(parent: Instance, gap: number, horizontal: boolean?): UIListLayout
	local l = Instance.new("UIListLayout")
	l.SortOrder = Enum.SortOrder.LayoutOrder
	l.Padding = UDim.new(0, gap)
	if horizontal then
		l.FillDirection = Enum.FillDirection.Horizontal
	end
	l.Parent = parent
	return l
end

-- A slanted cut: a small rotated square that "cuts" a panel corner. Corner is
-- "TopRight" or "BottomLeft". The cut takes the colour behind the panel.
function Brand.cut(panel: GuiObject, corner: string, size: number, behind: Color3?)
	local square = Instance.new("Frame")
	square.Name = "Cut" .. corner
	square.BorderSizePixel = 0
	square.BackgroundColor3 = behind or C.Ink
	square.Size = UDim2.fromOffset(size * 1.42, size * 1.42)
	square.Rotation = 45
	square.AnchorPoint = Vector2.new(0.5, 0.5)
	square.Position = if corner == "TopRight" then UDim2.fromScale(1, 0) else UDim2.fromScale(0, 1)
	square.ZIndex = panel.ZIndex + 1
	square.Parent = panel
	return square
end

-- Corner ticks: four short L marks around a frame, the "targeting bracket"
-- used on focused items.
function Brand.ticks(parent: GuiObject, color: Color3?, length: number?): Frame
	local holder = Instance.new("Frame")
	holder.Name = "Ticks"
	holder.BackgroundTransparency = 1
	holder.Size = UDim2.fromScale(1, 1)
	holder.ZIndex = parent.ZIndex + 2
	holder.Parent = parent
	local len = length or 10
	local col = color or C.Cyan
	for _, corner in { Vector2.new(0, 0), Vector2.new(1, 0), Vector2.new(0, 1), Vector2.new(1, 1) } do
		for _, horizontal in { true, false } do
			local bar = Instance.new("Frame")
			bar.BorderSizePixel = 0
			bar.BackgroundColor3 = col
			bar.AnchorPoint = corner
			bar.Position = UDim2.fromScale(corner.X, corner.Y)
			bar.Size = if horizontal then UDim2.fromOffset(len, 2) else UDim2.fromOffset(2, len)
			bar.ZIndex = holder.ZIndex
			bar.Parent = holder
		end
	end
	return holder
end

-- Thin horizontal rule with an accent tick on the left.
function Brand.rule(parent: Instance, accent: Color3?, layoutOrder: number?): Frame
	local rule = Brand.frame(parent, "Rule", {
		Size = UDim2.new(1, 0, 0, 1),
		BackgroundColor3 = C.Line,
		LayoutOrder = layoutOrder or 0,
	})
	Brand.frame(rule, "Tick", {
		Size = UDim2.fromOffset(28, 3),
		Position = UDim2.fromOffset(0, -1),
		BackgroundColor3 = accent or C.Cyan,
	})
	return rule
end

-- ─── Symbols ────────────────────────────────────────────────────────────────

local function bar(parent: Instance, color: Color3, size: UDim2, position: UDim2, rotation: number, z: number)
	local b = Instance.new("Frame")
	b.BorderSizePixel = 0
	b.BackgroundColor3 = color
	b.AnchorPoint = Vector2.new(0.5, 0.5)
	b.Size = size
	b.Position = position
	b.Rotation = rotation
	b.ZIndex = z
	b.Parent = parent
	return b
end

--[[
	The Driftline mark: three slanted "drift lines" stepping down to the right,
	the last one amber, like a vehicle's wake cutting across a storm front.
	Built from frames so it scales cleanly and needs no uploaded image.
	Returns a square frame `size` pixels high.
]]
function Brand.mark(parent: Instance?, size: number, z: number?): Frame
	local holder = Instance.new("Frame")
	holder.Name = "DriftlineMark"
	holder.BackgroundTransparency = 1
	holder.Size = UDim2.fromOffset(size, size)
	holder.ZIndex = z or 1
	holder.Parent = parent
	local zi = holder.ZIndex + 1
	local thickness = math.max(2, math.floor(size * 0.13))
	local lines = {
		{ len = 0.95, x = 0.47, y = 0.26, color = C.Cyan },
		{ len = 0.72, x = 0.55, y = 0.5, color = C.Cyan },
		{ len = 0.46, x = 0.66, y = 0.74, color = C.Amber },
	}
	for _, line in lines do
		bar(
			holder,
			line.color,
			UDim2.new(line.len, 0, 0, thickness),
			UDim2.fromScale(line.x, line.y),
			-18,
			zi
		)
	end
	return holder
end

-- The full logo: mark + wordmark + a thin rule with the tagline under it.
-- Returns the holder (auto-sized horizontally) and its height in pixels.
function Brand.logo(parent: Instance?, height: number, withTagline: boolean?, z: number?): Frame
	local holder = Instance.new("Frame")
	holder.Name = "DriftlineLogo"
	holder.BackgroundTransparency = 1
	holder.AutomaticSize = Enum.AutomaticSize.X
	holder.Size = UDim2.fromOffset(0, height + (if withTagline then math.floor(height * 0.45) else 0))
	holder.ZIndex = z or 1
	holder.Parent = parent

	local zi = holder.ZIndex + 1
	local mark = Brand.mark(holder, height, zi)
	mark.Position = UDim2.fromOffset(0, 0)

	local word =
		Brand.text(holder, "Wordmark", Brand.Name, Brand.Fonts.Display, math.floor(height * 0.62), C.White, {
			AutomaticSize = Enum.AutomaticSize.X,
			Size = UDim2.fromOffset(0, height),
			Position = UDim2.fromOffset(math.floor(height * 1.18), 0),
			ZIndex = zi,
		})
	-- Wide tracking: Roblox has no letter spacing, so space the letters out.
	word.Text = table.concat(string.split(Brand.Name, ""), " ")

	if withTagline then
		local tag = Brand.text(
			holder,
			"Tagline",
			string.upper(Brand.Tagline),
			Brand.Fonts.Heading,
			math.max(11, math.floor(height * 0.22)),
			C.Muted,
			{
				AutomaticSize = Enum.AutomaticSize.X,
				Size = UDim2.fromOffset(0, math.floor(height * 0.35)),
				Position = UDim2.fromOffset(math.floor(height * 1.2), height + 2),
				ZIndex = zi,
			}
		)
		tag.TextTransparency = 0.1
	end
	return holder
end

-- Class/role mark, drawn from frames. `class` is a Classes id.
function Brand.roleMark(parent: Instance?, class: string, size: number, color: Color3, z: number?): Frame
	local holder = Instance.new("Frame")
	holder.Name = "RoleMark"
	holder.BackgroundTransparency = 1
	holder.Size = UDim2.fromOffset(size, size)
	holder.ZIndex = z or 1
	holder.Parent = parent
	local zi = holder.ZIndex + 1
	local t = math.max(2, math.floor(size * 0.14))
	local symbol = Brand.RoleSymbols[class]

	if symbol == "Chevrons" then
		for i, y in { 0.36, 0.66 } do
			local alpha = if i == 1 then 0 else 0.35
			bar(holder, color, UDim2.new(0.5, 0, 0, t), UDim2.fromScale(0.34, y), 40, zi).BackgroundTransparency =
				alpha
			bar(holder, color, UDim2.new(0.5, 0, 0, t), UDim2.fromScale(0.66, y), -40, zi).BackgroundTransparency =
				alpha
		end
	elseif symbol == "Arcs" then
		local d = bar(holder, color, UDim2.fromScale(0.24, 0.24), UDim2.fromScale(0.5, 0.66), 0, zi)
		local corner = Instance.new("UICorner")
		corner.CornerRadius = UDim.new(0.5, 0)
		corner.Parent = d
		-- Upper halves of two rings: a clipping box cut at the dot's centre.
		local clip = Instance.new("Frame")
		clip.BackgroundTransparency = 1
		clip.ClipsDescendants = true
		clip.Size = UDim2.fromScale(1, 0.62)
		clip.ZIndex = zi
		clip.Parent = holder
		for i, scale in { 0.6, 0.96 } do
			local ring = Instance.new("Frame")
			ring.BackgroundTransparency = 1
			ring.AnchorPoint = Vector2.new(0.5, 0.5)
			ring.SizeConstraint = Enum.SizeConstraint.RelativeXX
			ring.Size = UDim2.fromScale(scale, scale)
			ring.Position = UDim2.new(0.5, 0, 0, size * 0.66)
			ring.ZIndex = zi
			ring.Parent = clip
			local rc = Instance.new("UICorner")
			rc.CornerRadius = UDim.new(0.5, 0)
			rc.Parent = ring
			Brand.stroke(ring, color, (i - 1) * 0.35, math.max(1, t * 0.7))
		end
	elseif symbol == "Cross" then
		bar(holder, color, UDim2.new(0.7, 0, 0, t * 1.4), UDim2.fromScale(0.5, 0.5), 0, zi)
		bar(holder, color, UDim2.new(0, t * 1.4, 0.7, 0), UDim2.fromScale(0.5, 0.5), 0, zi)
	elseif symbol == "Bulwark" then
		for i, w in { 0.78, 0.62, 0.46 } do
			local b = bar(
				holder,
				color,
				UDim2.new(w, 0, 0, t * 1.2),
				UDim2.fromScale(0.5, 0.78 - (i - 1) * 0.24),
				0,
				zi
			)
			b.BackgroundTransparency = (i - 1) * 0.2
		end
	else -- Spearhead (Assault) and anything unknown
		bar(holder, color, UDim2.new(0.62, 0, 0, t), UDim2.fromScale(0.36, 0.34), 35, zi)
		bar(holder, color, UDim2.new(0.62, 0, 0, t), UDim2.fromScale(0.36, 0.66), -35, zi)
		bar(holder, color, UDim2.new(0.42, 0, 0, t), UDim2.fromScale(0.72, 0.5), 0, zi)
	end
	return holder
end

-- Manufacturer mark: the maker's initial in a slanted frame with a colour tick.
function Brand.makerMark(parent: Instance?, makerId: string, size: number, z: number?): Frame
	local maker = Brand.Manufacturers[makerId]
	local holder = Instance.new("Frame")
	holder.Name = "MakerMark"
	holder.BackgroundColor3 = C.PanelRaised
	holder.BorderSizePixel = 0
	holder.Size = UDim2.fromOffset(size, size)
	holder.ZIndex = z or 1
	holder.Parent = parent
	Brand.stroke(holder, if maker then maker.color else C.Line, 0.2, 1)
	Brand.text(
		holder,
		"Initial",
		if maker then string.sub(maker.name, 1, 1) else "?",
		Brand.Fonts.Display,
		math.floor(size * 0.5),
		if maker then maker.color else C.Muted,
		{
			Size = UDim2.fromScale(1, 1),
			TextXAlignment = Enum.TextXAlignment.Center,
			ZIndex = holder.ZIndex + 1,
		}
	)
	return holder
end

return Brand
