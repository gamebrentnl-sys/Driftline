--[[
	WeaponPreview

	Shows a weapon on the hangar's inspection plinth. It builds the exact same
	model the player holds in first person (Gunplay/WeaponModels: the imported
	Blender model when it is in DriftlineAssets, otherwise the block
	prototype), minus the arms, so the menu can never show a nicer gun than
	the one you play with.

	Controls (handled by Stage): drag to turn, wheel / pinch / triggers to
	zoom, focus points for a closer look at the muzzle, the magazine well
	and the sights. With reduced motion the idle turntable stays still.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local GunplayConfig = require(ReplicatedStorage.Shared.Gunplay.GunplayConfig)
local FrontendSettings = require(script.Parent.FrontendSettings)
local WeaponModels = require(script.Parent.Parent.Gunplay.WeaponModels)

local WeaponPreview = {}
WeaponPreview.__index = WeaponPreview

local GUN_GROUPS = { Gun = true, Mag = true, Pump = true }
local ARM_NAMES = { "Hand", "Sleeve", "Arm", "Glove", "Marker", "Finger", "Thumb" }
local IDLE_TURN_SPEED = math.rad(10) -- radians per second when nobody is dragging
local IDLE_DELAY = 3 -- seconds after the last drag before the turntable resumes
local MIN_ZOOM, MAX_ZOOM = 0.45, 1.25

local function isGunPart(group: string?, name: string): boolean
	if group and not GUN_GROUPS[group] then
		return false
	end
	for _, word in ARM_NAMES do
		if string.find(name, word) then
			return false
		end
	end
	return true
end

function WeaponPreview.new(parent: Instance, center: CFrame)
	local self = setmetatable({}, WeaponPreview)
	self._parent = parent
	self._center = center
	self._yaw = 0
	self._pitch = 0
	self._lastInput = -math.huge
	self._clock = 0
	self.zoom = 1
	self.focus = "Overview"
	self.weaponId = nil :: string?
	self.imported = false
	self._parts = {} :: { BasePart }
	self._offsets = {} :: { CFrame }
	self._pivotOffset = CFrame.identity
	self._points = {} :: { [string]: Vector3 }
	self.length = 3
	self:_buildLights()
	return self
end

-- The hangar's inspection room is dark blue; the gun gets its own key and rim light so the
-- model reads against it (spec 11 polish). Two invisible anchors carrying spot-like point lights.
function WeaponPreview:_buildLights()
	local function anchor(name: string, offset: Vector3, color: Color3, brightness: number, range: number)
		local part = Instance.new("Part")
		part.Name = name
		part.Anchored = true
		part.CanCollide = false
		part.CanQuery = false
		part.CanTouch = false
		part.Transparency = 1
		part.Size = Vector3.one * 0.2
		part.CFrame = self._center * CFrame.new(offset)
		local light = Instance.new("PointLight")
		light.Color = color
		light.Brightness = brightness
		light.Range = range
		light.Shadows = false
		light.Parent = part
		part.Parent = self._parent
		return part
	end
	self._lightParts = {
		anchor("WeaponKey", Vector3.new(-2.5, 3.2, 4), Color3.fromRGB(255, 244, 228), 3.2, 16),
		anchor("WeaponRim", Vector3.new(3.5, 2, -3.5), Color3.fromRGB(120, 220, 255), 2.4, 14),
		anchor("WeaponFill", Vector3.new(0, -1.2, 4), Color3.fromRGB(190, 205, 255), 1.1, 12),
	}
end

function WeaponPreview:setWeapon(weaponId: string)
	local weapon = GunplayConfig.Weapons[weaponId]
	if not weapon then
		return
	end
	self:_clear()
	self.weaponId = weaponId
	local ok, built = pcall(WeaponModels.build, weaponId, weapon)
	if not ok or not built then
		warn("[Driftline] Weapon preview could not build " .. weaponId .. ": " .. tostring(built))
		return
	end
	self.imported = built.imported == true
	local model = built.model
	model.Name = "DriftlinePreviewWeapon"

	-- Keep only the gun's own parts.
	local minV = Vector3.new(math.huge, math.huge, math.huge)
	local maxV = -minV
	for i, part in built.parts do
		local group = built.groups[i]
		if isGunPart(group, part.Name) and part.Transparency < 1 then
			part.CastShadow = true
			part.Anchored = true
			table.insert(self._parts, part)
			table.insert(self._offsets, built.offsets[i])
			local offset = built.offsets[i]
			local half = part.Size / 2
			for _, corner in
				{
					Vector3.new(half.X, half.Y, half.Z),
					Vector3.new(-half.X, -half.Y, -half.Z),
					Vector3.new(half.X, -half.Y, half.Z),
					Vector3.new(-half.X, half.Y, -half.Z),
				}
			do
				local p = offset * corner
				minV = minV:Min(p)
				maxV = maxV:Max(p)
			end
		else
			part:Destroy()
		end
	end
	if #self._parts == 0 then
		model:Destroy()
		return
	end
	local middle = (minV + maxV) / 2
	self.length = math.max(maxV.Z - minV.Z, 1)
	self.height = math.max(maxV.Y - minV.Y, 0.5)
	-- Centre the gun on the plinth.
	self._pivotOffset = CFrame.new(-middle)
	-- Focus points in gun space (before centring): muzzle, magazine well, sights.
	self._points = {
		Overview = middle,
		Muzzle = built.muzzle,
		Magazine = Vector3.new(0, minV.Y + self.height * 0.3, middle.Z + self.length * 0.08),
		Sights = built.aim,
	}
	model.Parent = self._parent
	self._model = model
	self:_place()
end

function WeaponPreview:_clear()
	if self._model then
		self._model:Destroy()
		self._model = nil
	end
	self._parts = {}
	self._offsets = {}
end

-- The gun's orientation: muzzle to screen right, plus the player's turn.
function WeaponPreview:_rotation(): CFrame
	return CFrame.Angles(0, -math.pi / 2, 0)
		* CFrame.Angles(0, self._yaw, 0)
		* CFrame.Angles(0, 0, self._pitch)
end

function WeaponPreview:_place()
	local base = self._center * self:_rotation() * self._pivotOffset
	for i, part in self._parts do
		part.CFrame = base * self._offsets[i]
	end
end

-- World position of a focus point ("Overview", "Muzzle", "Magazine", "Sights").
function WeaponPreview:focusPoint(): Vector3
	local point = self._points[self.focus] or self._points.Overview or Vector3.zero
	return (self._center * self:_rotation() * self._pivotOffset) * point
end

function WeaponPreview:rotate(deltaYaw: number, deltaPitch: number)
	self._yaw += deltaYaw
	self._pitch = math.clamp(self._pitch + deltaPitch, math.rad(-35), math.rad(35))
	self._lastInput = self._clock
end

function WeaponPreview:addZoom(delta: number)
	self.zoom = math.clamp(self.zoom + delta, MIN_ZOOM, MAX_ZOOM)
	self._lastInput = self._clock
end

function WeaponPreview:setFocus(name: string)
	self.focus = if self._points[name] then name else "Overview"
	self.zoom = if self.focus == "Overview" then 1 else 0.55
	self._lastInput = self._clock
end

function WeaponPreview:resetView()
	self._yaw = 0
	self._pitch = 0
	self.zoom = 1
	self.focus = "Overview"
end

function WeaponPreview:step(dt: number)
	self._clock += dt
	if not self._model then
		return
	end
	local idle = self._clock - self._lastInput > IDLE_DELAY
	if idle and self.focus == "Overview" and not FrontendSettings.reducedMotion() then
		self._yaw += IDLE_TURN_SPEED * dt
		self._pitch *= math.exp(-dt)
	end
	self:_place()
end

function WeaponPreview:destroy()
	self:_clear()
	for _, part in self._lightParts or {} do
		part:Destroy()
	end
	self._lightParts = nil
end

return WeaponPreview
