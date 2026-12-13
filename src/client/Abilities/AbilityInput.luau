--[[
	AbilityInput

	Keys for abilities (see AbilityConfig.Keys):
	  Q / LB          tactical
	  Z / LB + RB     ultimate (press both bumpers together, like Apex on controller)
	  E               Controller perk: pick up your deployable from range
	  L / D-pad up    legend select menu (debug)
]]

local Players = game:GetService("Players")
local UserInputService = game:GetService("UserInputService")

local AbilityConfig = require(game:GetService("ReplicatedStorage").Shared.Abilities.AbilityConfig)

local Keys = AbilityConfig.Keys

local AbilityInput = {}
AbilityInput.__index = AbilityInput

export type Callbacks = {
	onTactical: () -> (),
	onUltimate: () -> (),
	onPickup: () -> (),
	onMenu: () -> (),
}

local function toSet(list: { Enum.KeyCode }): { [Enum.KeyCode]: boolean }
	local set = {}
	for _, key in list do
		set[key] = true
	end
	return set
end

function AbilityInput.new(callbacks: Callbacks)
	local self = setmetatable({}, AbilityInput)
	self._callbacks = callbacks
	self._connections = {}
	self._controls = nil
	self._lbPressedAt = nil :: number?
	self._lbToken = 0

	local tactical = toSet(Keys.Tactical)
	local ultimate = toSet(Keys.Ultimate)
	local pickup = toSet(Keys.Pickup)
	local menu = toSet(Keys.LegendMenu)

	task.spawn(function()
		local playerScripts = Players.LocalPlayer:WaitForChild("PlayerScripts")
		local playerModule = playerScripts:WaitForChild("PlayerModule", 10)
		if playerModule then
			local ok, module = pcall(require, playerModule)
			if ok and module and module.GetControls then
				self._controls = module:GetControls()
			end
		end
	end)

	table.insert(
		self._connections,
		UserInputService.InputBegan:Connect(function(input, gameProcessed)
			if gameProcessed then
				return -- typing in chat, clicking UI, ...
			end
			local key = input.KeyCode
			if menu[key] then
				callbacks.onMenu()
			elseif tactical[key] then
				callbacks.onTactical()
			elseif ultimate[key] then
				callbacks.onUltimate()
			elseif pickup[key] then
				callbacks.onPickup()
			elseif key == Keys.GamepadTactical then
				-- Wait a moment: if RB follows, it's the ultimate instead.
				self._lbToken += 1
				local token = self._lbToken
				self._lbPressedAt = os.clock()
				task.delay(AbilityConfig.GamepadComboWindow, function()
					if self._lbToken == token and self._lbPressedAt then
						self._lbPressedAt = nil
						callbacks.onTactical()
					end
				end)
			elseif key == Keys.GamepadUltimateCombo then
				local pressedAt = self._lbPressedAt
				local lbHeld = UserInputService:IsGamepadButtonDown(input.UserInputType, Keys.GamepadTactical)
				if (pressedAt and os.clock() - pressedAt <= AbilityConfig.GamepadComboWindow) or lbHeld then
					self._lbPressedAt = nil
					self._lbToken += 1
					callbacks.onUltimate()
				end
			end
		end)
	)

	return self
end

-- World-space move direction from the player's input (flat, length 0-1).
function AbilityInput:getMoveDirection(camera: Camera): Vector3
	local vector = Vector3.zero
	if self._controls then
		local ok, result = pcall(function()
			return self._controls:GetMoveVector()
		end)
		if ok and typeof(result) == "Vector3" then
			vector = result
		end
	end
	if vector.Magnitude < 0.05 then
		return Vector3.zero
	end
	local look = camera.CFrame.LookVector
	local forward = Vector3.new(look.X, 0, look.Z)
	if forward.Magnitude < 1e-3 then
		return Vector3.zero
	end
	forward = forward.Unit
	local right = Vector3.new(-forward.Z, 0, forward.X)
	local direction = right * vector.X - forward * vector.Z
	return if direction.Magnitude > 1 then direction.Unit else direction
end

function AbilityInput:destroy()
	for _, connection in self._connections do
		connection:Disconnect()
	end
end

return AbilityInput
