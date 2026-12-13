--[[
	GunplayHud

	Everything gunplay draws on screen:
	- hipfire crosshair whose ticks spread with your real bullet spread
	  (hidden while aiming; a small dot shows the aim point instead)
	- hitmarkers: white for body, yellow for heads, shield-colored when you break
	  a shield, red on an elimination
	- damage numbers at the hit point, colored by the shield tier you hit
	  (red once you reach health), stacking per target like Apex
	- ammo, weapon name and fire mode, reload bar
	- your own shield (in 25-point cells) and health
	- a red marker pointing to whoever just hit you
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local SoundService = game:GetService("SoundService")
local Workspace = game:GetService("Workspace")

local GunplayConfig = require(ReplicatedStorage.Shared.Gunplay.GunplayConfig)

local FEEDBACK = GunplayConfig.Feedback
local SHIELD_CELL = 25

local GunplayHud = {}
GunplayHud.__index = GunplayHud

local function frame(parent: Instance, props): Frame
	local f = Instance.new("Frame")
	f.BorderSizePixel = 0
	for key, value in props do
		(f :: any)[key] = value
	end
	f.Parent = parent
	return f
end

local function text(parent: Instance, props): TextLabel
	local label = Instance.new("TextLabel")
	label.BackgroundTransparency = 1
	label.Font = Enum.Font.GothamBold
	label.TextColor3 = Color3.new(1, 1, 1)
	label.TextStrokeTransparency = 0.5
	for key, value in props do
		(label :: any)[key] = value
	end
	label.Parent = parent
	return label
end

function GunplayHud.new(player: Player, effectsFolder: Folder)
	local self = setmetatable({}, GunplayHud)
	self._player = player
	self._effects = effectsFolder

	local gui = Instance.new("ScreenGui")
	gui.Name = "GunplayHud"
	gui.IgnoreGuiInset = true
	gui.ResetOnSpawn = false
	gui.DisplayOrder = 5
	gui.Parent = player:WaitForChild("PlayerGui")
	self._gui = gui

	-- Crosshair: four ticks around the center.
	local center = frame(gui, {
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromOffset(0, 0),
		BackgroundTransparency = 1,
	})
	self._center = center
	self._ticks = {}
	for i = 1, 4 do
		local vertical = i <= 2
		self._ticks[i] = frame(center, {
			AnchorPoint = Vector2.new(0.5, 0.5),
			Size = if vertical then UDim2.fromOffset(2, 9) else UDim2.fromOffset(9, 2),
			BackgroundColor3 = Color3.new(1, 1, 1),
			BackgroundTransparency = 0.1,
		})
	end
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
		})
		self._hitmarker[i] = { frame = stroke, angle = math.rad(angle) }
	end
	self._hitmarkerUntil = 0
	self._killText = text(center, {
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.fromOffset(0, 40),
		Size = UDim2.fromOffset(240, 22),
		TextSize = 18,
		TextColor3 = FEEDBACK.KillColor,
		Text = "",
	})

	-- Ammo (bottom right).
	local ammoPanel = frame(gui, {
		AnchorPoint = Vector2.new(1, 1),
		Position = UDim2.new(1, -36, 1, -32),
		Size = UDim2.fromOffset(240, 86),
		BackgroundTransparency = 1,
	})
	self._ammoText = text(ammoPanel, {
		Size = UDim2.new(1, 0, 0, 44),
		TextXAlignment = Enum.TextXAlignment.Right,
		TextSize = 40,
		Text = "",
	})
	self._weaponText = text(ammoPanel, {
		Position = UDim2.fromOffset(0, 46),
		Size = UDim2.new(1, 0, 0, 18),
		TextXAlignment = Enum.TextXAlignment.Right,
		TextSize = 15,
		Text = "",
	})
	self._modeText = text(ammoPanel, {
		Position = UDim2.fromOffset(0, 64),
		Size = UDim2.new(1, 0, 0, 16),
		TextXAlignment = Enum.TextXAlignment.Right,
		TextSize = 13,
		TextTransparency = 0.25,
		Text = "",
	})
	local reloadBack = frame(gui, {
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.new(0.5, 0, 0.5, 46),
		Size = UDim2.fromOffset(120, 4),
		BackgroundColor3 = Color3.fromRGB(20, 20, 24),
		BackgroundTransparency = 0.4,
		Visible = false,
	})
	self._reloadBack = reloadBack
	self._reloadFill = frame(reloadBack, {
		Size = UDim2.fromScale(0, 1),
		BackgroundColor3 = Color3.new(1, 1, 1),
	})

	-- Own shield and health (bottom left).
	local vitals = frame(gui, {
		AnchorPoint = Vector2.new(0, 1),
		Position = UDim2.new(0, 36, 1, -36),
		Size = UDim2.fromOffset(260, 30),
		BackgroundTransparency = 1,
	})
	self._vitals = vitals
	self._shieldCells = {}
	self._healthBack = frame(vitals, {
		Position = UDim2.fromOffset(0, 18),
		Size = UDim2.new(1, 0, 0, 10),
		BackgroundColor3 = Color3.fromRGB(20, 20, 24),
		BackgroundTransparency = 0.35,
	})
	self._healthFill = frame(self._healthBack, {
		Size = UDim2.fromScale(1, 1),
		BackgroundColor3 = Color3.fromRGB(240, 240, 240),
	})

	-- Damage direction indicator.
	self._damageIndicator = frame(center, {
		AnchorPoint = Vector2.new(0.5, 0.5),
		Size = UDim2.fromOffset(70, 6),
		BackgroundColor3 = Color3.fromRGB(255, 50, 50),
		Visible = false,
	})
	self._damageFrom = nil :: Vector3?
	self._damageUntil = 0

	self._stacks = {} :: { [Instance]: { anchor: BasePart, label: TextLabel, total: number, last: number } }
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
	for i, crosshairTick in self._ticks do
		crosshairTick.Position = UDim2.fromOffset(positions[i].X, positions[i].Y)
		crosshairTick.BackgroundTransparency = 1 - crosshairAlpha * 0.9
		crosshairTick.Visible = crosshairAlpha > 0.02 and not info.lowered
	end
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
	if t > (self._killTextUntil or 0) then
		self._killText.Text = ""
	end

	-- Ammo.
	self._ammoText.Text = string.format("%d / ∞", info.ammo)
	self._ammoText.TextColor3 = if info.ammo == 0
		then Color3.fromRGB(255, 80, 80)
		elseif info.ammo <= math.ceil(info.magSize * 0.25) then Color3.fromRGB(255, 200, 80)
		else Color3.new(1, 1, 1)
	self._weaponText.Text = info.weaponName
	self._modeText.Text = info.fireMode .. (if info.canToggleMode then "  [B]" else "")
	self._reloadBack.Visible = info.reloadProgress ~= nil
	if info.reloadProgress then
		self._reloadFill.Size = UDim2.fromScale(info.reloadProgress, 1)
	end

	-- Damage indicator.
	local camera = Workspace.CurrentCamera
	if self._damageFrom and t < self._damageUntil and camera then
		local toSource = self._damageFrom - camera.CFrame.Position
		local localDir = camera.CFrame:VectorToObjectSpace(toSource)
		local angle = math.atan2(localDir.X, -localDir.Z)
		self._damageIndicator.Visible = true
		self._damageIndicator.Position = UDim2.fromOffset(math.sin(angle) * 110, -math.cos(angle) * 110)
		self._damageIndicator.Rotation = math.deg(angle)
		self._damageIndicator.BackgroundTransparency = 1
			- math.clamp((self._damageUntil - t) / 0.4, 0, 1) * 0.8
	else
		self._damageIndicator.Visible = false
	end

	self:_updateVitals()
	self:_updateStacks(t)
end

function GunplayHud:_updateVitals()
	local character = self._player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	if not character or not humanoid then
		return
	end
	local shield = character:GetAttribute("Shield") or 0
	local maxShield = character:GetAttribute("MaxShield") or 0
	local tier = character:GetAttribute("ShieldTier") or 0
	local cells = math.ceil(maxShield / SHIELD_CELL)
	-- Rebuild cells when the tier changes.
	if #self._shieldCells ~= cells then
		for _, cell in self._shieldCells do
			cell.back:Destroy()
		end
		self._shieldCells = {}
		local gap = 4
		local width = (260 - gap * (cells - 1)) / math.max(cells, 1)
		for i = 1, cells do
			local back = frame(self._vitals, {
				Position = UDim2.fromOffset((i - 1) * (width + gap), 0),
				Size = UDim2.fromOffset(width, 12),
				BackgroundColor3 = Color3.fromRGB(20, 20, 24),
				BackgroundTransparency = 0.35,
			})
			local fill = frame(back, { Size = UDim2.fromScale(1, 1) })
			self._shieldCells[i] = { back = back, fill = fill }
		end
	end
	local color = GunplayConfig.ShieldTiers[tier] and GunplayConfig.ShieldTiers[tier].Color
		or Color3.new(1, 1, 1)
	for i, cell in self._shieldCells do
		local amount = math.clamp(shield - (i - 1) * SHIELD_CELL, 0, SHIELD_CELL)
		cell.fill.Size = UDim2.fromScale(amount / SHIELD_CELL, 1)
		cell.fill.BackgroundColor3 = color
	end
	self._healthFill.Size = UDim2.fromScale(math.clamp(humanoid.Health / humanoid.MaxHealth, 0, 1), 1)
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
		billboard.Size = UDim2.fromOffset(90, 34)
		billboard.AlwaysOnTop = true
		billboard.LightInfluence = 0
		billboard.Adornee = anchor
		billboard.Parent = anchor
		local label = text(billboard, {
			Size = UDim2.fromScale(1, 1),
			TextScaled = true,
			TextStrokeTransparency = 0.2,
		})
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
	s.label.Parent.Size = if big then UDim2.fromOffset(110, 40) else UDim2.fromOffset(90, 34)
end

function GunplayHud:_updateStacks(t: number)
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
	local bestColor = Color3.new(1, 1, 1)
	local thickness = 2
	local anyHead, anyBreak, anyKill = false, false, false
	local killedDeployable = false
	for _, confirm in confirms do
		local color
		if confirm.shieldDamage > 0 and confirm.healthDamage == 0 then
			local tier = GunplayConfig.ShieldTiers[confirm.tierBefore]
			color = if tier then tier.Color else Color3.new(1, 1, 1)
		else
			color = GunplayConfig.HealthDamageColor
		end
		self:_damageNumber(confirm.target, confirm.position, confirm.damage, color, confirm.headshot)
		anyHead = anyHead or confirm.headshot
		anyBreak = anyBreak or confirm.shieldBroken
		anyKill = anyKill or confirm.killed
		killedDeployable = killedDeployable or (confirm.killed and confirm.deployable == true)
		if confirm.shieldBroken then
			local tier = GunplayConfig.ShieldTiers[confirm.tierBefore]
			bestColor = if tier then tier.Color else bestColor
		end
	end
	if anyKill then
		bestColor = FEEDBACK.KillColor
		thickness = 4
		self._killText.Text = if killedDeployable then "DESTROYED" else "ELIMINATED"
		self._killTextUntil = os.clock() + 1.2
	elseif anyBreak then
		thickness = 4
	elseif anyHead then
		bestColor = FEEDBACK.HeadshotColor
		thickness = 3
	end
	self:_showHitmarker(bestColor, thickness)

	if anyBreak then
		self:_playSound(FEEDBACK.ShieldBreakSound, FEEDBACK.ShieldBreakSoundPitch)
	end
	self:_playSound(FEEDBACK.HitSound, if anyHead then FEEDBACK.HeadshotSoundPitch else 1)
end

function GunplayHud:onDamageTaken(_amount: number, from: Vector3)
	self._damageFrom = from
	self._damageUntil = os.clock() + 1.0
end

function GunplayHud:destroy()
	self._gui:Destroy()
end

return GunplayHud
