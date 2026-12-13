--[[
	MovementInput

	Reads the player's movement input:
	- Move direction comes from Roblox's default control module, so keyboard,
	  gamepad and touch all work. Falls back to WASD if that module is missing.
	- Sprint: Left Shift (keyboard) or left stick click (gamepad).
	- Crouch / slide: Left Ctrl or C (keyboard), B / circle (gamepad).
	Ground jumps are left to the default controls; jump presses are also tracked
	here for air techniques (coyote jump, wall bounce, superglide).
]]

local Players = game:GetService("Players")
local UserInputService = game:GetService("UserInputService")

local SPRINT_KEYS = {
	[Enum.KeyCode.LeftShift] = true,
	[Enum.KeyCode.ButtonL3] = true,
}

local CROUCH_KEYS = {
	[Enum.KeyCode.LeftControl] = true,
	[Enum.KeyCode.C] = true,
	[Enum.KeyCode.ButtonB] = true,
}

local JUMP_KEYS = {
	[Enum.KeyCode.Space] = true,
	[Enum.KeyCode.ButtonA] = true,
}

-- How long after the in-game menu closes its closing key is still ignored here
-- (gamepad B closes the menu and is also crouch; handler order isn't guaranteed).
local MENU_CLOSE_GRACE = 0.2

-- True while the in-game menu (Menu/Menu.luau) is open or has only just closed.
local function menuBlocksInput(): boolean
	local player = Players.LocalPlayer
	if player:GetAttribute("DL_MenuOpen") == true then
		return true
	end
	local closedAt = player:GetAttribute("DL_MenuClosedAt")
	return type(closedAt) == "number" and os.clock() - closedAt < MENU_CLOSE_GRACE
end

local MovementInput = {}
MovementInput.__index = MovementInput

function MovementInput.new(config)
	local self = setmetatable({}, MovementInput)
	self._config = config
	self._sprintHeld = false
	self._sprintToggled = false
	self._crouchHeld = false
	self._crouchToggled = false
	self._crouchPressed = false
	self._jumpPressed = false
	self._controls = nil
	self._connections = {}

	-- The default PlayerModule gives us a move vector for every input type.
	task.spawn(function()
		local playerScripts = Players.LocalPlayer:WaitForChild("PlayerScripts")
		local playerModule = playerScripts:WaitForChild("PlayerModule", 10)
		if playerModule then
			local ok, module = pcall(require, playerModule)
			if ok and module and module.GetControls then
				self._controls = module:GetControls()
			end
		end
		if not self._controls then
			warn("[Driftline] PlayerModule controls not found; using WASD fallback for movement input")
		end
	end)

	table.insert(
		self._connections,
		UserInputService.InputBegan:Connect(function(input, gameProcessed)
			if gameProcessed or menuBlocksInput() then
				return
			end
			if SPRINT_KEYS[input.KeyCode] then
				self._sprintHeld = true
				self._sprintToggled = not self._sprintToggled
			elseif CROUCH_KEYS[input.KeyCode] then
				self._crouchHeld = true
				self._crouchToggled = not self._crouchToggled
				self._crouchPressed = true
			elseif JUMP_KEYS[input.KeyCode] then
				self._jumpPressed = true
			end
		end)
	)

	table.insert(
		self._connections,
		UserInputService.InputEnded:Connect(function(input)
			if SPRINT_KEYS[input.KeyCode] then
				self._sprintHeld = false
			elseif CROUCH_KEYS[input.KeyCode] then
				self._crouchHeld = false
			end
		end)
	)

	-- Touch devices: the on-screen jump button only reports JumpRequest.
	-- (Keyboard and gamepad use real key presses above, because JumpRequest
	-- repeats while the key is held, and wall bounces need a fresh press.)
	table.insert(
		self._connections,
		UserInputService.JumpRequest:Connect(function()
			if UserInputService.TouchEnabled and not UserInputService.KeyboardEnabled then
				self._jumpPressed = true
			end
		end)
	)

	return self
end

-- Move input relative to the camera: X = right, Z = back (so -Z is forward).
function MovementInput:getMoveVector(): Vector3
	if self._controls then
		local ok, vector = pcall(function()
			return self._controls:GetMoveVector()
		end)
		if ok and typeof(vector) == "Vector3" then
			return vector
		end
	end

	-- Keyboard fallback.
	local x, z = 0, 0
	if UserInputService:IsKeyDown(Enum.KeyCode.W) then
		z -= 1
	end
	if UserInputService:IsKeyDown(Enum.KeyCode.S) then
		z += 1
	end
	if UserInputService:IsKeyDown(Enum.KeyCode.A) then
		x -= 1
	end
	if UserInputService:IsKeyDown(Enum.KeyCode.D) then
		x += 1
	end
	local v = Vector3.new(x, 0, z)
	return if v.Magnitude > 1 then v.Unit else v
end

function MovementInput:wantsSprint(): boolean
	if self._config.SprintToggle then
		return self._sprintToggled
	end
	return self._sprintHeld
end

-- Call when the player stops moving, so toggle-sprint switches off like in Apex.
function MovementInput:cancelSprintToggle()
	self._sprintToggled = false
end

function MovementInput:wantsCrouch(): boolean
	if self._config.CrouchToggle then
		return self._crouchToggled
	end
	return self._crouchHeld
end

function MovementInput:setCrouchToggled(value: boolean)
	self._crouchToggled = value
end

--[[
	After a zipline ride: crouch presses were taken by the zipline's own exit keys
	(ContextActionService), so re-read whether a crouch key is held now. A crouch-off
	exit with toggle crouch turns crouch on, so you land into a slide like in Apex.
]]
function MovementInput:syncAfterRide(crouchExit: boolean)
	local held = false
	for key in CROUCH_KEYS do
		local ok, down = pcall(function()
			if string.sub(key.Name, 1, 6) == "Button" then
				return UserInputService:IsGamepadButtonDown(Enum.UserInputType.Gamepad1, key)
			end
			return UserInputService:IsKeyDown(key)
		end)
		if ok and down then
			held = true
		end
	end
	self._crouchHeld = held
	if crouchExit then
		self._crouchToggled = true
	end
	self._crouchPressed = false
	self._jumpPressed = false
end

-- True once per crouch key press.
function MovementInput:consumeCrouchPressed(): boolean
	local pressed = self._crouchPressed
	self._crouchPressed = false
	return pressed
end

-- True if jump was requested since the last call (used for coyote-time jumps).
function MovementInput:consumeJumpPressed(): boolean
	local pressed = self._jumpPressed
	self._jumpPressed = false
	return pressed
end

function MovementInput:destroy()
	for _, connection in self._connections do
		connection:Disconnect()
	end
	table.clear(self._connections)
end

return MovementInput
