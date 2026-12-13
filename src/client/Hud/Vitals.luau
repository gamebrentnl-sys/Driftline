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

local DAMAGE = HudConfig.Damage
local COLORS = HudStyle.Colors
local LAYOUT = HudStyle.Layout
local SHIELD_CELL = 25
local SLANT = 18 -- degrees
local VITALS_WIDTH = LAYOUT.VitalsWidth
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
		Position = UDim2.new(0, HudStyle.Margin, 1, -LAYOUT.VitalsBottom),
		Size = UDim2.fromOffset(VITALS_WIDTH, 34),
	})
	self._vitals = vitals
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
	self._healthNumber = text(vitals, {
		AnchorPoint = Vector2.new(1, 1),
		Position = UDim2.new(1, 0, 0, -4),
		Size = UDim2.fromOffset(120, 16),
		TextSize = 13,
		FontFace = HudStyle.font(Enum.FontWeight.SemiBold),
		TextColor3 = COLORS.TextDim,
		TextXAlignment = Enum.TextXAlignment.Right,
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
	local gap = 5
	local width = (VITALS_WIDTH - gap * (cells - 1)) / cells
	for i = 1, cells do
		local slant = HudStyle.slant(self._shieldRow, Vector2.new(width, 14), SLANT, {
			Name = "Cell" .. i,
			Position = UDim2.fromOffset((i - 1) * (width + gap), 0),
		})
		self._shieldCells[i] = {
			slant = slant,
			back = slant:layer(COLORS.Empty, 0.25, 1),
			chip = slant:layer(COLORS.Ghost, 0, 2),
			fill = slant:layer(Color3.new(1, 1, 1), 0, 3),
			chipValue = 0,
		}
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
	if shield < self._lastShield - 0.5 then
		self._shieldHoldUntil = t + CHIP_DELAY
	end
	for i, cell in self._shieldCells do
		local amount = math.clamp(shield - (i - 1) * SHIELD_CELL, 0, SHIELD_CELL) / SHIELD_CELL
		cell.slant:place(cell.fill, 0, amount)
		cell.fill.BackgroundColor3 = if regenerating
				and amount < 1
				and amount > 0
			then color:Lerp(Color3.new(1, 1, 1), 0.35 + 0.25 * math.sin(t * 12))
			else color
		-- Damage chip trails behind the fill.
		if amount >= cell.chipValue or t < (self._shieldHoldUntil or 0) then
			cell.chipValue = math.max(cell.chipValue, amount)
		else
			cell.chipValue = math.max(amount, cell.chipValue - CHIP_SPEED * 2 * (t - (self._lastT or t)))
		end
		if amount >= cell.chipValue then
			cell.chipValue = amount
		end
		cell.slant:place(cell.chip, amount, cell.chipValue)
	end
	self._lastShield = shield

	local h = self._health
	local fraction = math.clamp(humanoid.Health / math.max(humanoid.MaxHealth, 1), 0, 1)
	if fraction < h.last - 0.001 then
		h.chipHoldUntil = t + CHIP_DELAY
	end
	if fraction > h.last + 0.001 then
		h.flashUntil = t + 0.25
	end
	h.last = fraction
	if t >= h.chipHoldUntil then
		h.chipValue = math.max(fraction, h.chipValue - CHIP_SPEED * (t - (self._lastT or t)))
	end
	h.chipValue = math.max(h.chipValue, fraction)
	h.slant:place(h.fill, 0, fraction)
	h.slant:place(h.chip, fraction, h.chipValue)
	local low = fraction <= DAMAGE.LowHealthFraction
	h.fill.BackgroundColor3 = if t < h.flashUntil
		then COLORS.Accent:Lerp(COLORS.Health, 0.5)
		elseif low then COLORS.Red:Lerp(COLORS.Health, 0.35)
		else COLORS.Health
	self._healthNumber.Text = if maxShield > 0
		then string.format("%d  ·  %d", math.ceil(shield), math.ceil(humanoid.Health))
		else tostring(math.ceil(humanoid.Health))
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
