--[[
	GunplayHud

	Everything gunplay draws on screen, in the Driftline HUD style (Hud/HudStyle):
	- hipfire crosshair whose ticks spread with your real bullet spread
	  (hidden while aiming; a small dot shows the aim point instead)
	- hitmarkers: white for body, yellow for heads, shield-colored when you break
	  a shield, red on an elimination
	- damage numbers at the hit point, colored by the shield tier you hit
	  (red once you reach health), stacking per target
	- bottom right: weapon slots, magazine (large) and reserve, weapon name,
	  fire mode, reload progress, low-ammo warning
	- bottom left: your shield in 25-point slanted cells and your health bar,
	  with a trailing "chip" that shows the damage you just took
	- direction arcs around the crosshair pointing at whoever hit you
	- subtle screen-edge feedback: hit flash, shield break, low health
	  (calmer with reduced effects on, see HudConfig)

	The crosshair layer is drawn in real screen pixels (the spread radius is
	in pixels); the panels scale with the screen height.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local SoundService = game:GetService("SoundService")
local Workspace = game:GetService("Workspace")

local GunplayConfig = require(ReplicatedStorage.Shared.Gunplay.GunplayConfig)
local HudConfig = require(ReplicatedStorage.Shared.Hud.HudConfig)
local HudStyle = require(script.Parent.Parent.Hud.HudStyle)
local UiTheme = require(game:GetService("ReplicatedStorage").Shared.Ui.UiTheme)
local Vitals = require(script.Parent.Parent.Hud.Vitals)
local Icon = require(script.Parent.Parent.Ui.Icon)
local UiScale = require(script.Parent.Parent.Ui.UiScale)
local WeaponPanel = require(script.Parent.Parent.Hud.WeaponPanel)

local FEEDBACK = GunplayConfig.Feedback
local DAMAGE = HudConfig.Damage
local COLORS = HudStyle.Colors
local T = UiTheme.Color

-- Damage number modes (DL_DamageNumbers, spec 9): Stacking is the default.
local NUMBER_MODES = { Stacking = true, Floating = true, Both = true, Off = true }
local FLOAT_TIME = 0.7

local GunplayHud = {}
GunplayHud.__index = GunplayHud

local frame = HudStyle.frame
local text = HudStyle.text

function GunplayHud.new(player: Player, effectsFolder: Folder)
	local self = setmetatable({}, GunplayHud)
	self._player = player
	self._effects = effectsFolder

	-- Real-pixel layer: crosshair, hitmarker, damage arcs, edge feedback.
	local overlay = HudStyle.screenGui(player, "GunplayHud", UiTheme.Layer.HudFront, false)
	self._gui = overlay

	local center = frame(overlay, {
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromOffset(0, 0),
		BackgroundTransparency = 1,
	})
	self._center = center

	-- Crosshair: four ticks with a thin dark outline for contrast on bright skies.
	self._ticks = {}
	for i = 1, 4 do
		local vertical = i <= 2
		local outline = frame(center, {
			AnchorPoint = Vector2.new(0.5, 0.5),
			Size = if vertical then UDim2.fromOffset(4, 12) else UDim2.fromOffset(12, 4),
			BackgroundColor3 = T.Ink,
			BackgroundTransparency = 0.6,
		})
		outline:SetAttribute("Vertical", vertical)
		frame(outline, {
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromScale(0.5, 0.5),
			Size = UDim2.new(1, -2, 1, -2),
			BackgroundColor3 = Color3.new(1, 1, 1),
		})
		self._ticks[i] = outline
	end
	-- Tick thickness follows the UI scale: max(2, round(2 * scale)) px, plus the 1 px outline.
	local function resizeTicks()
		local thickness = math.max(2, math.floor(2 * UiScale.get() + 0.5)) + 2
		for _, tick in self._ticks do
			tick.Size = if tick:GetAttribute("Vertical")
				then UDim2.fromOffset(thickness, 12)
				else UDim2.fromOffset(12, thickness)
		end
	end
	resizeTicks()
	UiScale.Changed:Connect(resizeTicks)
	self._centerDot = frame(center, {
		AnchorPoint = Vector2.new(0.5, 0.5),
		Size = UDim2.fromOffset(2, 2),
		BackgroundColor3 = Color3.new(1, 1, 1),
		BackgroundTransparency = 0.25,
	})
	self._adsDot = frame(center, {
		AnchorPoint = Vector2.new(0.5, 0.5),
		Size = UDim2.fromOffset(4, 4),
		BackgroundColor3 = Color3.fromRGB(255, 70, 70),
		Visible = false,
	})
	local dotCorner = Instance.new("UICorner")
	dotCorner.CornerRadius = UDim.new(1, 0)
	dotCorner.Parent = self._adsDot

	-- Hitmarker: four diagonal strokes.
	self._hitmarker = {}
	for i = 1, 4 do
		local angle = 45 + (i - 1) * 90
		local stroke = frame(center, {
			AnchorPoint = Vector2.new(0.5, 0.5),
			Size = UDim2.fromOffset(10, 2),
			Rotation = angle,
			BackgroundColor3 = Color3.new(1, 1, 1),
			Visible = false,
			ZIndex = 3,
		})
		local outline = Instance.new("UIStroke")
		outline.Color = Color3.new(0, 0, 0)
		outline.Transparency = 0.55
		outline.Parent = stroke
		self._hitmarker[i] = { frame = stroke, angle = math.rad(angle) }
	end
	self._hitmarkerUntil = 0
	self._killText = text(center, {
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.fromOffset(0, 44),
		Size = UDim2.fromOffset(260, 24),
		TextSize = 20,
		TextColor3 = FEEDBACK.KillColor,
		TextStrokeTransparency = 0.5,
		Text = "",
	})
	self._killTextUntil = 0
	-- Shield-break glyph above the crosshair, tinted with the tier colour that broke.
	self._breakIcon = Icon.new(center, "shield_break", 24, T.TextPrimary)
	self._breakIcon.AnchorPoint = Vector2.new(0.5, 0.5)
	self._breakIcon.Position = UDim2.fromOffset(0, -40)
	self._breakIcon.ZIndex = 4
	self._breakIcon.Visible = false
	self._breakIconUntil = 0
	self._floaters = {} :: { any }
	-- Studio only: a small note when the server refused shots or hits, so a
	-- tester can tell "missed" from "not registered". Players never see it.
	self._rejectText = text(center, {
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.fromOffset(0, 70),
		Size = UDim2.fromOffset(320, 18),
		TextSize = 13,
		TextColor3 = COLORS.TextDim,
		Text = "",
		Visible = false,
	})
	self._rejectUntil = 0

	-- Reload bar and prompts under the crosshair.
	local reloadBack = frame(center, {
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.fromOffset(0, 56),
		Size = UDim2.fromOffset(110, 3),
		BackgroundColor3 = Color3.new(0, 0, 0),
		BackgroundTransparency = 0.45,
		Visible = false,
	})
	self._reloadBack = reloadBack
	self._reloadFill = frame(reloadBack, {
		Size = UDim2.fromScale(0, 1),
		BackgroundColor3 = COLORS.Accent,
	})
	self._reloadLabel = text(reloadBack, {
		AnchorPoint = Vector2.new(0.5, 1),
		Position = UDim2.new(0.5, 0, 0, -3),
		Size = UDim2.fromOffset(140, 16),
		TextSize = 13,
		FontFace = HudStyle.font(Enum.FontWeight.SemiBold),
		Text = "RELOADING",
	})
	-- Damage direction arcs.
	self._arcs = {}
	for i = 1, DAMAGE.MaxIndicators do
		local pivot = frame(center, {
			Name = "DamageArc",
			BackgroundTransparency = 1,
			Size = UDim2.fromOffset(0, 0),
			Visible = false,
		})
		for k = -3, 3 do
			local a = math.rad(k * 5)
			frame(pivot, {
				AnchorPoint = Vector2.new(0.5, 0.5),
				Position = UDim2.fromOffset(
					math.sin(a) * DAMAGE.IndicatorRadius,
					-math.cos(a) * DAMAGE.IndicatorRadius
				),
				Size = UDim2.fromOffset(11, if k == 0 then 6 else 4),
				Rotation = k * 5,
				BackgroundColor3 = COLORS.Red,
			})
		end
		self._arcs[i] = { pivot = pivot, from = Vector3.zero, untilTime = 0 }
	end

	-- Scaled layer: weapon panel and vitals.
	local panels = HudStyle.screenGui(player, "GunplayPanels", UiTheme.Layer.Hud, true)
	self._panels = panels
	self._weaponPanel = WeaponPanel.new(panels)
	self._vitals = Vitals.new(player, panels, overlay)

	self._stacks = {} :: { [Instance]: { anchor: BasePart, label: TextLabel, total: number, last: number } }
	self._lastAmmo = nil :: number?
	return self
end

function GunplayHud:_playSound(id: string, pitch: number)
	if id == "" then
		return
	end
	local sound = Instance.new("Sound")
	sound.SoundId = id
	sound.Volume = 0.6
	sound.PlaybackSpeed = pitch
	sound.Parent = SoundService
	sound:Play()
	sound.Ended:Once(function()
		sound:Destroy()
	end)
	task.delay(2, function()
		if sound.Parent then
			sound:Destroy()
		end
	end)
end

--[[
	Per-frame update.
	  spreadRadiusPx  current spread radius on screen in pixels
	  ads             0..1
]]
-- No weapon in hand (loot match, fists): hide the crosshair and show the fists panel.
function GunplayHud:setUnarmed(slotNames: { string }?)
	for _, crosshairTick in self._ticks do
		crosshairTick.Visible = false
	end
	self._centerDot.Visible = false
	self._adsDot.Visible = false
	self._reloadBack.Visible = false
	self._weaponPanel:setUnarmed(slotNames)
end

function GunplayHud:update(info)
	local t = os.clock()

	-- Crosshair.
	local radius = math.max(info.spreadRadiusPx, 4) + 3
	local crosshairAlpha = math.clamp(1 - info.ads * 2, 0, 1)
	local positions = {
		Vector2.new(0, -radius - 4),
		Vector2.new(0, radius + 4),
		Vector2.new(-radius - 4, 0),
		Vector2.new(radius + 4, 0),
	}
	local showCrosshair = crosshairAlpha > 0.02 and not info.lowered
	for i, crosshairTick in self._ticks do
		crosshairTick.Position = UDim2.fromOffset(positions[i].X, positions[i].Y)
		crosshairTick.BackgroundTransparency = 1 - crosshairAlpha * 0.4
		crosshairTick:FindFirstChildOfClass("Frame").BackgroundTransparency = 1 - crosshairAlpha * 0.95
		crosshairTick.Visible = showCrosshair
	end
	self._centerDot.Visible = showCrosshair
	self._adsDot.Visible = info.ads > 0.85

	-- Hitmarker fade.
	local markerLeft = self._hitmarkerUntil - t
	for _, stroke in self._hitmarker do
		stroke.frame.Visible = markerLeft > 0
		if markerLeft > 0 then
			local spread = 9 + (1 - markerLeft / FEEDBACK.HitmarkerTime) * 3
			stroke.frame.Position =
				UDim2.fromOffset(math.cos(stroke.angle) * spread, math.sin(stroke.angle) * spread)
		end
	end
	self._killText.Visible = t < self._killTextUntil
	self._breakIcon.Visible = t < self._breakIconUntil
	self._rejectText.Visible = t < self._rejectUntil

	self._weaponPanel:update(info)

	local reloading = info.reloadProgress ~= nil
	self._reloadBack.Visible = reloading
	if reloading then
		self._reloadFill.Size = UDim2.fromScale(info.reloadProgress, 1)
	end

	self:_updateDamageArcs(t)
	self._vitals:update(t)
	self:_updateStacks(t)
end

function GunplayHud:_updateDamageArcs(t: number)
	local camera = Workspace.CurrentCamera
	for _, arc in self._arcs do
		local left = arc.untilTime - t
		if left > 0 and camera then
			local toSource = arc.from - camera.CFrame.Position
			local localDir = camera.CFrame:VectorToObjectSpace(toSource)
			local angle = math.atan2(localDir.X, -localDir.Z)
			arc.pivot.Visible = true
			arc.pivot.Rotation = math.deg(angle)
			local alpha = math.clamp(left / 0.45, 0, 1)
			for _, piece in arc.pivot:GetChildren() do
				if piece:IsA("Frame") then
					piece.BackgroundTransparency = 1 - alpha * 0.85
				end
			end
		else
			arc.pivot.Visible = false
		end
	end
end

function GunplayHud:_showHitmarker(color: Color3, thickness: number)
	self._hitmarkerUntil = os.clock() + FEEDBACK.HitmarkerTime
	for _, stroke in self._hitmarker do
		stroke.frame.BackgroundColor3 = color
		stroke.frame.Size = UDim2.fromOffset(10, thickness)
	end
end

-- A floating damage number at a world position; stacks per target.
function GunplayHud:_damageNumber(
	target: Instance,
	position: Vector3,
	amount: number,
	color: Color3,
	big: boolean
)
	if not FEEDBACK.DamageNumbers then
		return
	end
	local mode = self._player:GetAttribute("DL_DamageNumbers")
	if type(mode) ~= "string" or not NUMBER_MODES[mode] then
		mode = "Stacking"
	end
	if mode == "Off" then
		return
	end
	if mode == "Floating" or mode == "Both" then
		self:_floatingNumber(position, amount, color, big)
		if mode == "Floating" then
			return
		end
	end
	local t = os.clock()
	local stack = self._stacks[target]
	if not (FEEDBACK.StackDamageNumbers and stack and t - stack.last < FEEDBACK.StackWindow) then
		local anchor = Instance.new("Part")
		anchor.Name = "DamageNumber"
		anchor.Anchored = true
		anchor.CanCollide = false
		anchor.CanQuery = false
		anchor.CanTouch = false
		anchor.Transparency = 1
		anchor.Size = Vector3.new(0.1, 0.1, 0.1)
		anchor.Parent = self._effects
		local billboard = Instance.new("BillboardGui")
		billboard.Size = UDim2.fromOffset(120, 44)
		billboard.AlwaysOnTop = true
		billboard.LightInfluence = 0
		billboard.Adornee = anchor
		billboard.Parent = anchor
		local label = self:_numberLabel(billboard, big)
		if stack and stack.anchor.Parent then
			stack.anchor:Destroy()
		end
		stack = { anchor = anchor, label = label, total = 0, last = t, born = t }
		self._stacks[target] = stack
	end
	local s = stack :: any
	s.total += amount
	s.last = t
	s.anchor.CFrame = CFrame.new(position + Vector3.new(math.random() - 0.5, 1.2, 0))
	s.basePosition = s.anchor.Position
	s.label.Text = tostring(math.floor(s.total + 0.5))
	s.label.TextColor3 = color
	UiTheme.applyType(s.label, "NumeralM")
	s.label.TextSize = math.floor((22 + if big then 2 else 0) * UiScale.get() + 0.5)
end

-- A damage number label: Numeral face, 22 design px (scaled), Ink stroke.
function GunplayHud:_numberLabel(parent: Instance, headshot: boolean): TextLabel
	local label = text(parent, { Size = UDim2.fromScale(1, 1), TextStrokeTransparency = 1 })
	UiTheme.applyType(label, "NumeralM")
	label.TextSize = math.floor((22 + if headshot then 2 else 0) * UiScale.get() + 0.5)
	local stroke = Instance.new("UIStroke")
	stroke.Color = T.Ink
	stroke.Thickness = 2
	stroke.Transparency = 0.3
	stroke.Parent = label
	return label
end

-- Floating mode: one number per hit, rising and fading over 0.7 s.
function GunplayHud:_floatingNumber(position: Vector3, amount: number, color: Color3, headshot: boolean)
	local anchor = Instance.new("Part")
	anchor.Name = "DamageNumber"
	anchor.Anchored = true
	anchor.CanCollide = false
	anchor.CanQuery = false
	anchor.CanTouch = false
	anchor.Transparency = 1
	anchor.Size = Vector3.new(0.1, 0.1, 0.1)
	anchor.CFrame = CFrame.new(position + Vector3.new((math.random() - 0.5) * 1.5, 1.2, 0))
	anchor.Parent = self._effects
	local billboard = Instance.new("BillboardGui")
	billboard.Size = UDim2.fromOffset(120, 44)
	billboard.AlwaysOnTop = true
	billboard.LightInfluence = 0
	billboard.Adornee = anchor
	billboard.Parent = anchor
	local label = self:_numberLabel(billboard, headshot)
	label.Text = tostring(math.floor(amount + 0.5))
	label.TextColor3 = if headshot then T.Warn else color
	table.insert(self._floaters, { anchor = anchor, label = label, billboard = billboard, born = os.clock() })
end

function GunplayHud:_updateStacks(t: number)
	for i = #self._floaters, 1, -1 do
		local floater = self._floaters[i]
		local age = (t - floater.born) / FLOAT_TIME
		if age >= 1 then
			floater.anchor:Destroy()
			table.remove(self._floaters, i)
		else
			floater.billboard.StudsOffsetWorldSpace = Vector3.new(0, age * 3, 0)
			floater.label.TextTransparency = age * age
		end
	end
	for target, stack in self._stacks do
		local s = stack :: any
		local age = t - s.last
		if age > FEEDBACK.DamageNumberLifetime then
			s.anchor:Destroy()
			self._stacks[target] = nil
		else
			local fade = math.clamp(
				(age - FEEDBACK.DamageNumberLifetime * 0.6) / (FEEDBACK.DamageNumberLifetime * 0.4),
				0,
				1
			)
			s.label.TextTransparency = fade
			s.label.TextStrokeTransparency = 0.2 + fade * 0.8
			s.anchor.CFrame = CFrame.new(s.basePosition + Vector3.new(0, age * 1.5, 0))
		end
	end
end

-- Server confirmed hits from our shots.
function GunplayHud:onHitsConfirmed(confirms)
	-- Hitmarker priority: elimination (red) > shield break (tier color, thick)
	-- > headshot (yellow) > health hit (white) > shield-only hit (tier color).
	-- Everything here is server-confirmed; nothing is shown on the local shot.
	local bestColor = T.TextPrimary
	local thickness = 2
	local anyHead, anyBreak, anyKill, anyHealth = false, false, false, false
	local shieldColor = nil
	local killedDeployable = false
	local breakColor = nil
	for _, confirm in confirms do
		local color
		if confirm.shieldDamage > 0 and confirm.healthDamage == 0 then
			local tier = GunplayConfig.ShieldTiers[confirm.tierBefore]
			color = if tier then tier.Color else Color3.new(1, 1, 1)
			shieldColor = shieldColor or color
		else
			anyHealth = true
			color = GunplayConfig.HealthDamageColor
		end
		self:_damageNumber(
			confirm.target,
			confirm.position,
			confirm.damage,
			if confirm.headshot then T.Warn else color,
			confirm.headshot
		)
		anyHead = anyHead or confirm.headshot
		anyBreak = anyBreak or confirm.shieldBroken
		anyKill = anyKill or confirm.killed
		killedDeployable = killedDeployable or (confirm.killed and confirm.deployable == true)
		if confirm.shieldBroken then
			local tier = GunplayConfig.ShieldTiers[confirm.tierBefore]
			bestColor = if tier then tier.Color else bestColor
			breakColor = bestColor
		end
	end
	if anyKill then
		bestColor = T.Danger
		thickness = 5
		self._killText.Text = if killedDeployable then "DESTROYED" else "ELIMINATED"
		self._killTextUntil = os.clock() + 1.2
	elseif anyBreak then
		thickness = 4
		self._killText.Text = "SHIELD BROKEN"
		self._killText.TextColor3 = breakColor or Color3.new(1, 1, 1)
		self._killTextUntil = os.clock() + 0.8
		Icon.setColor(self._breakIcon, breakColor or T.TextPrimary)
		self._breakIconUntil = os.clock() + 0.5
	elseif anyHead then
		bestColor = T.Warn
		thickness = 3
	elseif not anyHealth and shieldColor then
		bestColor = shieldColor:Lerp(Color3.new(1, 1, 1), 0.35)
	end
	if anyKill then
		self._killText.TextColor3 = T.Danger
	end
	self:_showHitmarker(bestColor, thickness)

	if anyBreak then
		self:_playSound(FEEDBACK.ShieldBreakSound, FEEDBACK.ShieldBreakSoundPitch)
	end
	self:_playSound(FEEDBACK.HitSound, if anyHead then FEEDBACK.HeadshotSoundPitch else 1)
end

-- The server refused shots or hits (count in the last ~0.2 s). Shown in Studio
-- only; damage numbers and hitmarkers are never shown for refused hits.
function GunplayHud:onRejected(reason: string, count: number)
	if not RunService:IsStudio() then
		return
	end
	-- An empty magazine is the player's own doing, not something to flag.
	if string.lower(tostring(reason)) == "empty" then
		return
	end
	self._rejectText.Text = string.format("server refused %d × %s", count, reason)
	local until_ = os.clock() + 1.5
	self._rejectUntil = until_
	-- update() only runs with a weapon in hand; make sure the note cannot get stuck.
	self._rejectText.Visible = true
	task.delay(1.55, function()
		if self._rejectUntil == until_ then
			self._rejectText.Visible = false
		end
	end)
end

function GunplayHud:onDamageTaken(_amount: number, from: Vector3)
	local t = os.clock()
	-- Reuse the arc already pointing that way, else the oldest one.
	local chosen = nil
	for _, arc in self._arcs do
		if arc.untilTime > t and (arc.from - from).Magnitude < 6 then
			chosen = arc
			break
		end
	end
	if not chosen then
		chosen = self._arcs[1]
		for _, arc in self._arcs do
			if arc.untilTime < chosen.untilTime then
				chosen = arc
			end
		end
	end
	chosen.from = from
	chosen.untilTime = t + DAMAGE.IndicatorTime
	self._vitals:flash(if self._vitals:shieldUp() then COLORS.Electric else COLORS.Red, 0.22, 0.3)
end

function GunplayHud:destroy()
	self._gui:Destroy()
	self._panels:Destroy()
end

return GunplayHud
