--[[
	ViewmodelLooks

	Presentation details of a built viewmodel that are not motion:
	  - hero arms: the hero's own imported arm meshes replace the weapon's
	    (HeroArms), and gloves, sleeves and armor take the selected legend's colors
	    (from Shared.Characters.HeroVisuals when it exists, otherwise from
	    GunplayConfig.Viewmodel.Looks). Baked arm textures are neutral grey and
	    get tinted through SurfaceAppearance.Color.
	  - energy indicators: the coil (Gun Glow parts) warms toward white while
	    firing and cools down; the magazine window (Mag Glow) dims and turns
	    amber as the mag empties; everything glows a little softer during a
	    reload.
	  - a small live ammo counter screen on the gun (at Marker_Counter).

	Updates only write properties when a value actually changes, so the cost
	per frame is a few comparisons.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local GunplayConfig = require(ReplicatedStorage.Shared.Gunplay.GunplayConfig)
local GunplayNet = require(ReplicatedStorage.Shared.Gunplay.GunplayNet)
local HeroArms = require(script.Parent.HeroArms)
local SkinnedArms = require(script.Parent.SkinnedArms)

local YardFinish = require(script.Parent.YardFinish)
local VM = GunplayConfig.Viewmodel
local ENERGY = VM.Animation.Energy

local ViewmodelLooks = {}

local ARM_LOOKS = { Glove = true, Sleeve = true, Armor = true }

local heroVisuals = nil
local heroVisualsChecked = false
local function getHeroVisuals()
	if not heroVisualsChecked then
		heroVisualsChecked = true
		local shared = ReplicatedStorage:FindFirstChild("Shared")
		local folder = shared and shared:FindFirstChild("Characters")
		local module = folder and folder:FindFirstChild("HeroVisuals")
		if module and module:IsA("ModuleScript") then
			local ok, result = pcall(require, module)
			if ok and type(result) == "table" then
				heroVisuals = result
			end
		end
	end
	return heroVisuals
end

local function materialFrom(name: any): Enum.Material?
	if typeof(name) == "EnumItem" then
		return name :: Enum.Material
	end
	if type(name) == "string" then
		local ok, value = pcall(function()
			return (Enum.Material :: any)[name]
		end)
		if ok then
			return value
		end
	end
	return nil
end

-- The look for one arm part, for the player's current legend.
local function heroLook(player: Player?, lookName: string)
	local visuals = getHeroVisuals()
	local legend = player and player:GetAttribute("Legend")
	if visuals and type(legend) == "string" then
		local ok, look = pcall(function()
			if type(visuals.look) == "function" then
				return visuals.look(legend, lookName)
			end
			local hero = visuals.get and visuals.get(legend)
			return hero and hero.looks and hero.looks[lookName]
		end)
		if ok and type(look) == "table" and typeof(look.Color) == "Color3" then
			return look
		end
	end
	if lookName == "Energy" then
		return { Color = VM.DefaultGlowColor, Material = "Neon" }
	end
	return VM.Looks[lookName]
end

function ViewmodelLooks.applyHero(built, player: Player?)
	if not built.looks then
		return
	end
	for i, part in built.parts do
		local lookName = built.looks[i]
		if ARM_LOOKS[lookName] or part:GetAttribute("HeroArm") then
			local look = heroLook(player, lookName)
			if look and typeof(look.Color) == "Color3" then
				local appearance = part:FindFirstChildOfClass("SurfaceAppearance")
				if appearance and part:GetAttribute("HeroArm") then
					-- Retain baked fabric shading. Temper bright suit accents in the yard.
					if player and player:GetAttribute("DL_InPractice") and built.heroArms == "Kestrel" then
						if lookName == "Armor" then
							appearance.Color = Color3.fromRGB(209, 201, 187)
						elseif lookName == "Sleeve" then
							appearance.Color = Color3.fromRGB(198, 210, 220)
						elseif lookName == "Energy" then
							appearance.Color = Color3.fromRGB(144, 178, 180)
						end
					end
					continue
				elseif appearance then
					-- Baked arm maps are neutral grey: the tint gives the color.
					pcall(function()
						(appearance :: any).Color = look.Color
					end)
				else
					part.Color = look.Color
					local mat = materialFrom(look.Material)
					if mat then
						part.Material = mat
					end
				end
			end
		end
	end
end

local function makeCounter(built)
	if not built.counter then
		return
	end
	local screen = Instance.new("Part")
	screen.Name = "AmmoScreen"
	screen.Size = Vector3.new(0.01, ENERGY.CounterSize.Y, ENERGY.CounterSize.X)
	screen.Color = Color3.fromRGB(6, 10, 16)
	screen.Material = Enum.Material.SmoothPlastic
	screen.Anchored = true
	screen.CanCollide = false
	screen.CanQuery = false
	screen.CanTouch = false
	screen.CastShadow = false
	screen.CollisionGroup = GunplayNet.CollisionGroups.Effects
	screen.Parent = built.model

	local gui = Instance.new("SurfaceGui")
	gui.Face = Enum.NormalId.Left
	gui.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
	gui.PixelsPerStud = 600
	gui.LightInfluence = 0
	gui.Brightness = 1.6
	gui.AlwaysOnTop = false
	gui.Parent = screen

	local label = Instance.new("TextLabel")
	label.BackgroundTransparency = 1
	label.Size = UDim2.fromScale(1, 1)
	label.Font = Enum.Font.GothamBold
	label.TextScaled = true
	label.TextColor3 = ENERGY.CounterColor
	label.Text = ""
	label.Parent = gui

	table.insert(built.parts, screen)
	table.insert(built.offsets, CFrame.new(built.counter))
	table.insert(built.groups, "Gun")
	if built.looks then
		table.insert(built.looks, "Screen")
	end
	built.counterLabel = label
	if built.yard then
		YardFinish.display(built, gui, label)
	end
end

-- Call once after WeaponModels.build.
function ViewmodelLooks.prepare(built, weapon, player: Player?, id: string?)
	if not SkinnedArms.apply(built, player) then
		HeroArms.apply(built, player)
	end
	built.coilParts = {}
	built.magGlowParts = {}
	built.glowBase = weapon.GlowColor or VM.DefaultGlowColor
	if built.looks then
		for i, part in built.parts do
			if built.looks[i] == "Glow" then
				if built.groups[i] == "Mag" then
					table.insert(built.magGlowParts, part)
				else
					table.insert(built.coilParts, part)
				end
			end
		end
	end
	ViewmodelLooks.applyHero(built, player)
	if player and player:GetAttribute("DL_InPractice") then
		YardFinish.apply(built, id)
	end
	makeCounter(built)
	built.lastCoilKey = -1
	built.lastMagKey = -1
	built.lastCount = nil
end

local function quantize(x: number): number
	return math.floor(x * 40 + 0.5)
end

-- Per frame. heat 0..1, ammo/magSize may be nil (then the mag window stays full).
function ViewmodelLooks.updateEnergy(built, heat: number, ammo: number?, magSize: number?, reloading: boolean)
	local base: Color3 = built.glowBase or VM.DefaultGlowColor
	local dim = if reloading then ENERGY.ReloadDim else 1

	if built.coilParts and #built.coilParts > 0 then
		local key = quantize(heat) * 2 + (if reloading then 1 else 0)
		if key ~= built.lastCoilKey then
			built.lastCoilKey = key
			local hot = base:Lerp(ENERGY.HotColor, math.clamp(heat, 0, 1))
			local color = Color3.new(0, 0, 0):Lerp(hot, dim)
			for _, part in built.coilParts do
				part.Color = color
			end
		end
	end

	local fraction = 1
	if ammo and magSize and magSize > 0 then
		fraction = math.clamp(ammo / magSize, 0, 1)
	end
	if built.magGlowParts and #built.magGlowParts > 0 then
		local key = quantize(fraction)
		if key ~= built.lastMagKey then
			built.lastMagKey = key
			local color = if fraction <= ENERGY.LowAmmoFraction then ENERGY.LowColor else base
			color = Color3.new(0, 0, 0):Lerp(color, 0.35 + 0.65 * fraction)
			for _, part in built.magGlowParts do
				part.Color = color
			end
		end
	end

	local label = built.counterLabel
	if label and (ammo ~= built.lastCount or magSize ~= built.lastCapacity) then
		built.lastCapacity = magSize
		built.lastCount = ammo
		label.Text = if ammo then string.format("%02d", ammo) else ""
		label.TextColor3 = if ammo and fraction <= ENERGY.LowAmmoFraction
			then ENERGY.LowColor
			else ENERGY.CounterColor
		if built.dial then
			YardFinish.refresh(built.dial, fraction, magSize, label.TextColor3)
		end
	end
end

return ViewmodelLooks
