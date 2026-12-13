--[[
	Vitals

	Your own shield and health, bottom left: shield in 25-point slanted cells
	coloured by tier, a slanted health bar, a trailing "chip" that shows damage
	you just took (drains after a short delay), a brighter pulse while shields
	or health regenerate, and small numbers above the bar.

	Also the screen-edge feedback: a short flash when you are hit (blue while
	shields hold, red on health), and a soft red edge at low health (no pulse
	with reduced effects on, see HudConfig).

	Reads the character attributes Shield / MaxShield / ShieldTier and the
	Humanoid; it changes nothing.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local GunplayConfig = require(ReplicatedStorage.Shared.Gunplay.GunplayConfig)
local HudConfig = require(ReplicatedStorage.Shared.Hud.HudConfig)
local HudStyle = require(script.Parent.HudStyle)
local UiTheme = require(ReplicatedStorage.Shared.Ui.UiTheme)
local HudRects = require(script.Parent.Parent.Ui.HudRects)

local DAMAGE = HudConfig.Damage
local COLORS = HudStyle.Colors
local SHIELD_CELL = 25
local SLANT = 12 -- degrees (spec 7.5)
local VITALS_WIDTH = 300
local CHIP_DELAY = 0.45 -- seconds before the damage chip starts to drain
local CHIP_SPEED = 0.9 -- share of the bar per second

local frame = HudStyle.frame
local text = HudStyle.text

local Vitals = {}
Vitals.__index = Vitals

-- Edge glow: four gradient strips around the screen.
local function buildEdges(parent: Instance)
	local edges = {}
	local specs = {
		{ AnchorPoint = Vector2.new(0, 0), Size = UDim2.fromScale(1, 0.16), Rotation = 90 },
		{
			AnchorPoint = Vector2.new(0, 1),
			Position = UDim2.fromScale(0, 1),
			Size = UDim2.fromScale(1, 0.16),
			Rotation = -90,
		},
		{ AnchorPoint = Vector2.new(0, 0), Size = UDim2.fromScale(0.1, 1), Rotation = 0 },
		{
			AnchorPoint = Vector2.new(1, 0),
			Position = UDim2.fromScale(1, 0),
			Size = UDim2.fromScale(0.1, 1),
			Rotation = 180,
		},
	}
	for _, spec in specs do
		local edge = frame(parent, {
			Name = "Edge",
			AnchorPoint = spec.AnchorPoint,
			Position = spec.Position or UDim2.new(),
			Size = spec.Size,
			BackgroundColor3 = COLORS.Red,
			BackgroundTransparency = 0,
			Visible = false,
			ZIndex = 0,
		})
		local gradient = Instance.new("UIGradient")
		gradient.Rotation = spec.Rotation
		gradient.Transparency = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 0.2),
			NumberSequenceKeypoint.new(0.45, 0.75),
			NumberSequenceKeypoint.new(1, 1),
		})
		gradient.Parent = edge
		table.insert(edges, edge)
	end
	return edges
end

function Vitals.new(player: Player, gui: Instance, overlay: Instance)
	local self = setmetatable({}, Vitals)
	self._player = player
	self._edges = buildEdges(overlay)
	self._edgeFlash = { color = COLORS.Red, untilTime = 0, strength = 0, length = 0.3 }
	local vitals = frame(gui, {
		Name = "Vitals",
		BackgroundTransparency = 1,
		AnchorPoint = Vector2.new(0, 1),
		Size = UDim2.fromOffset(VITALS_WIDTH, 32),
	})
	self._vitals = vitals
	frame(vitals, {
		Name = "Backing",
		Position = UDim2.fromOffset(-6, -4),
		Size = UDim2.new(1, 12, 1, 10),
		BackgroundColor3 = COLORS.Empty,
		BackgroundTransparency = 0.16,
		ZIndex = 0,
	})
	-- ShieldBar and HealthBar rects come from HudLayout (shield row on top, health under it).
	local function place()
		local shield = HudRects.get("ShieldBar")
		if shield then
			vitals.AnchorPoint = Vector2.zero
			vitals.Position = UDim2.fromOffset(shield.x, shield.y)
		end
	end
	place()
	HudRects.Changed:Connect(place)
	self._shieldCells = {}
	self._shieldRow = frame(vitals, {
		Name = "Shield",
		BackgroundTransparency = 1,
		Size = UDim2.fromOffset(VITALS_WIDTH, 14),
	})
	local health = HudStyle.slant(vitals, Vector2.new(VITALS_WIDTH, 12), SLANT, {
		Name = "Health",
		Position = UDim2.fromOffset(0, 20),
	})
	self._noArmor = text(vitals, {
		Name = "NoArmor",
		Size = UDim2.fromOffset(VITALS_WIDTH, 14),
		Text = "NO ARMOR",
		TextSize = 15,
		FontFace = UiTheme.font("Label", Enum.FontWeight.SemiBold),
		TextColor3 = COLORS.TextDim,
		TextXAlignment = Enum.TextXAlignment.Left,
		Visible = false,
	})
	self._noArmor.TextStrokeTransparency = 0.35
	self._shieldBreakUntil = 0
	self._health = {
		slant = health,
		back = health:layer(COLORS.Empty, 0.25, 1),
		chip = health:layer(COLORS.Ghost, 0, 2),
		fill = health:layer(COLORS.Health, 0, 3),
		shown = 1,
		chipValue = 1,
		chipHoldUntil = 0,
		last = 1,
		flashUntil = 0,
	}
	-- Optional numbers (DL_VitalsNumbers, default off), right of the bars.
	self._healthNumber = text(vitals, {
		Position = UDim2.fromOffset(VITALS_WIDTH + 4, -2),
		Size = UDim2.fromOffset(60, 34),
		TextSize = 20,
		FontFace = UiTheme.font("Numeral", Enum.FontWeight.SemiBold),
		TextColor3 = COLORS.TextDim,
		TextXAlignment = Enum.TextXAlignment.Left,
		Visible = false,
	})
	self._lastShield = 0
	self._lastHealth = 0
	return self
end

function Vitals:flash(color: Color3, strength: number, length: number)
	local reduced = HudStyle.reducedEffects()
	self._edgeFlash = {
		color = color,
		untilTime = os.clock() + length,
		strength = if reduced then strength * 0.4 else strength,
		length = length,
	}
end

function Vitals:_rebuildShieldCells(cells: number)
	for _, cell in self._shieldCells do
		cell.slant.root:Destroy()
	end
	self._shieldCells = {}
	if cells <= 0 then
		return
	end
	local gap = 3
	local width = (VITALS_WIDTH - gap * (cells - 1)) / cells
	for i = 1, cells do
		local slant = HudStyle.slant(self._shieldRow, Vector2.new(width, 14), SLANT, {
			Name = "Cell" .. i,
			Position = UDim2.fromOffset((i - 1) * (width + gap), 0),
		})
		self._shieldCells[i] = {
			slant = slant,
			back = slant:layer(UiTheme.Color.Track, 0.35, 1),
			chip = slant:layer(COLORS.Ghost, 0, 2),
			fill = slant:layer(Color3.new(1, 1, 1), 0, 3),
			chipValue = 0,
		}
		-- Top highlight on the fill: bright at the top, 20 % darker at the bottom.
		local gradient = Instance.new("UIGradient")
		gradient.Rotation = 90
		gradient.Color = ColorSequence.new(Color3.new(1, 1, 1), Color3.new(0.8, 0.8, 0.8))
		gradient.Parent = self._shieldCells[i].fill
		-- Capacity outline: empty cells show their tier colour as a 1 px line.
		local outline = Instance.new("UIStroke")
		outline.Thickness = 1
		outline.Transparency = 0.4
		outline.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
		outline.Parent = self._shieldCells[i].back
		self._shieldCells[i].outline = outline
	end
end

function Vitals:_updateBars(t: number)
	local character = self._player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	if not character or not humanoid then
		return
	end
	local shield = character:GetAttribute("Shield") or 0
	local maxShield = character:GetAttribute("MaxShield") or 0
	local tier = character:GetAttribute("ShieldTier") or 0
	local cells = math.ceil(maxShield / SHIELD_CELL)
	if #self._shieldCells ~= cells then
		self:_rebuildShieldCells(cells)
	end
	local tierInfo = GunplayConfig.ShieldTiers[tier]
	local color = if tierInfo then tierInfo.Color else Color3.new(1, 1, 1)
	local regenerating = shield > self._lastShield + 0.01
	if self._lastShield > 0.5 and shield <= 0.01 and maxShield > 0 then
		self._shieldBreakUntil = t + 0.1 -- whole bar flashes white, then the cells are empty
	end
	self._noArmor.Visible = maxShield <= 0
	local breaking = t < self._shieldBreakUntil
	-- Only the first hit of a burst holds the chip; repeated hits (ring ticks, fire) must not
	-- keep resetting the hold or the chip never drains and the bar looks full.
	if shield < self._lastShield - 0.5 and t >= (self._shieldHoldUntil or 0) then
		self._shieldHoldUntil = t + CHIP_DELAY
	end
	for i, cell in self._shieldCells do
		local amount = math.clamp(shield - (i - 1) * SHIELD_CELL, 0, SHIELD_CELL) / SHIELD_CELL
		cell.slant:place(cell.fill, 0, amount)
		cell.outline.Color = color
		cell.fill.BackgroundColor3 = if breaking
			then Color3.new(1, 1, 1)
			elseif regenerating and amount < 1 and amount > 0 then color:Lerp(
				Color3.new(1, 1, 1),
				0.35 + 0.25 * math.sin(t * 12)
			)
			else color
		-- Damage chip trails behind the fill.
		if amount >= cell.chipValue or t < (self._shieldHoldUntil or 0) then
			cell.chipValue = math.max(cell.chipValue, amount)
		else
			local gap = cell.chipValue - amount
			cell.chipValue = math.max(
				amount,
				cell.chipValue - math.max(CHIP_SPEED * 2, gap * 3) * (t - (self._lastT or t))
			)
		end
		if amount >= cell.chipValue then
			cell.chipValue = amount
		end
		cell.slant:place(cell.chip, amount, cell.chipValue)
	end
	self._lastShield = shield

	local h = self._health
	local fraction = math.clamp(humanoid.Health / math.max(humanoid.MaxHealth, 1), 0, 1)
	if fraction < h.last - 0.001 and t >= h.chipHoldUntil then
		h.chipHoldUntil = t + CHIP_DELAY
	end
	if fraction > h.last + 0.001 then
		h.flashUntil = t + 0.25
	end
	h.last = fraction
	if t >= h.chipHoldUntil then
		-- Drain faster the bigger the gap, so a long burst catches up within about a second.
		local gap = h.chipValue - fraction
		h.chipValue =
			math.max(fraction, h.chipValue - math.max(CHIP_SPEED, gap * 2) * (t - (self._lastT or t)))
	end
	h.chipValue = math.max(h.chipValue, fraction)
	h.slant:place(h.fill, 0, fraction)
	h.slant:place(h.chip, fraction, h.chipValue)
	local low = fraction <= DAMAGE.LowHealthFraction
	h.fill.BackgroundColor3 = if t < h.flashUntil
		then COLORS.Accent:Lerp(COLORS.Health, 0.5)
		elseif low then COLORS.Red:Lerp(COLORS.Health, 0.35)
		else COLORS.Health
	local numbers = self._player:GetAttribute("DL_VitalsNumbers") == true
	self._healthNumber.Visible = numbers
	if numbers then
		self._healthNumber.Text = if maxShield > 0
			then string.format("%d\n%d", math.ceil(humanoid.Health), math.ceil(shield))
			else tostring(math.ceil(humanoid.Health))
	end
	self._lowHealth = low and humanoid.Health > 0
	self._lastT = t
end

function Vitals:_updateEdges(t: number)
	local flash = self._edgeFlash
	local alpha = 0
	local color = flash.color
	if t < flash.untilTime then
		alpha = flash.strength * math.clamp((flash.untilTime - t) / flash.length, 0, 1)
	end
	if self._lowHealth then
		local pulse = if HudStyle.reducedEffects() then 0.25 else 0.22 + 0.12 * math.sin(t * 4.5)
		if pulse > alpha then
			alpha = pulse
			color = COLORS.Red
		end
	end
	for _, edge in self._edges do
		edge.Visible = alpha > 0.01
		edge.BackgroundColor3 = color
		edge.BackgroundTransparency = 1 - alpha
	end
end

function Vitals:update(t: number)
	self:_updateBars(t)
	self:_updateEdges(t)
end

function Vitals:shieldUp(): boolean
	local character = self._player.Character
	return character ~= nil and (character:GetAttribute("Shield") or 0) > 0
end

return Vitals
