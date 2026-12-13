--[[
	PingInput

	Ping buttons: mouse middle button, G, gamepad RB (ignored while LB is held:
	LB+RB is the ultimate) and a touch button. One classifier per press
	(PingGesture): tap = contextual ping at the crosshair, second tap within
	0.30 s = enemy ping, hold = wheel.

	Ignores input while the menu, main menu, stage or a TextBox is in use, or
	the match is ending. Does not touch AbilityInput.
]]

local ContextActionService = game:GetService("ContextActionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")

local PingConfig = require(ReplicatedStorage.Shared.Ping.PingConfig)
local PingGesture = require(ReplicatedStorage.Shared.Ping.PingGesture)
local PingKinds = require(ReplicatedStorage.Shared.Ping.PingKinds)
local MatchShared = require(ReplicatedStorage.Shared.Match.MatchShared)
local HudStyle = require(script.Parent.Parent.Hud.HudStyle)
local PingTarget = require(script.Parent.PingTarget)

local player = Players.LocalPlayer

local ACTION = "DriftlinePing"
local FREEZE_ACTION = "DriftlinePingFreezeLook"

local PingInput = {}
PingInput.__index = PingInput

function PingInput.new(client: any, wheel: any, markers: any, voice: any)
	local self = setmetatable({}, PingInput)
	self._client = client
	self._wheel = wheel
	self._markers = markers
	self._voice = voice
	self._gesture = PingGesture.new(PingConfig.Gesture)
	self._heldInput = nil :: InputObject?
	self._cursor = Vector2.zero
	self._startPosition = Vector2.zero
	self._aim = nil :: any -- ping target captured when the hold began
	self._lastPlaced = nil :: any -- { record, kind, pos, at }
	self._connections = {} :: { RBXScriptConnection }
	self._stepConnection = nil :: RBXScriptConnection?
	self._context = "Ground"

	ContextActionService:BindActionAtPriority(
		ACTION,
		function(_, state, input)
			return self:_onAction(state, input)
		end,
		true,
		PingConfig.InputPriority,
		PingConfig.Keys.Mouse,
		PingConfig.Keys.Keyboard[1],
		PingConfig.Keys.Gamepad
	)
	ContextActionService:SetTitle(ACTION, "PING")
	ContextActionService:SetPosition(ACTION, UDim2.new(1, -170, 1, -230))

	table.insert(
		self._connections,
		UserInputService.InputChanged:Connect(function(input)
			self:_onInputChanged(input)
		end)
	)
	return self
end

-- ─── State checks ───────────────────────────────────────────────────────────

local function character(): Model?
	return player.Character
end

function PingInput:_blocked(): boolean
	if player:GetAttribute("DL_MenuOpen") == true or HudStyle.presentationActive() then
		return true
	end
	if UserInputService:GetFocusedTextBox() ~= nil then
		return true
	end
	local folder = ReplicatedStorage:FindFirstChild(MatchShared.FOLDER_NAME)
	if folder and folder:GetAttribute("State") == MatchShared.States.Ending then
		return true
	end
	local model = character()
	local humanoid = model and model:FindFirstChildOfClass("Humanoid")
	local downed = model ~= nil and model:GetAttribute(PingConfig.Attributes.Downed) == true
	if not humanoid or (humanoid.Health <= 0 and not downed) then
		return true
	end
	-- Eliminated players spectate; they receive pings but cannot place them.
	if player:GetAttribute(MatchShared.PlayerAttributes.MatchAlive) == false and not downed then
		return true
	end
	return false
end

function PingInput:_currentContext(): string
	local model = character()
	local downed = model ~= nil and model:GetAttribute(PingConfig.Attributes.Downed) == true
	local skydiving = model ~= nil
		and (
			model:GetAttribute(PingConfig.Attributes.Skydiving) == true
			or model:GetAttribute(PingConfig.Attributes.InShip) == true
		)
	return PingKinds.contextFor(downed, skydiving)
end

local function rootPosition(): Vector3?
	local model = character()
	local root = model and model:FindFirstChild("HumanoidRootPart")
	return if root and root:IsA("BasePart") then root.Position else nil
end

-- ─── Actions ────────────────────────────────────────────────────────────────

function PingInput:_onAction(state: Enum.UserInputState, input: InputObject): Enum.ContextActionResult
	if state == Enum.UserInputState.Begin then
		if input.KeyCode == PingConfig.Keys.Gamepad then
			-- LB held + RB is the ultimate, not a ping.
			if
				UserInputService:IsGamepadButtonDown(
					Enum.UserInputType.Gamepad1,
					PingConfig.Keys.GamepadComboBlocker
				)
			then
				return Enum.ContextActionResult.Pass
			end
		end
		if self:_blocked() then
			return Enum.ContextActionResult.Pass
		end
		self._heldInput = input
		self._startPosition = input.Position and Vector2.new(input.Position.X, input.Position.Y)
			or Vector2.zero
		self._gesture:press(os.clock())
		self:_startStepping()
		return Enum.ContextActionResult.Sink
	elseif state == Enum.UserInputState.End then
		if not self._gesture:isHeld() then
			return Enum.ContextActionResult.Pass
		end
		self:_finish(self._gesture:release(os.clock()))
		return Enum.ContextActionResult.Sink
	else -- Cancel
		self:_abort()
		return Enum.ContextActionResult.Pass
	end
end

function PingInput:_startStepping()
	if self._stepConnection then
		return
	end
	self._stepConnection = RunService.RenderStepped:Connect(function()
		if self:_blocked() then
			self:_abort()
			return
		end
		if self._gesture:update(os.clock()) == "OpenWheel" then
			self:_openWheel()
		end
	end)
end

function PingInput:_stopStepping()
	if self._stepConnection then
		self._stepConnection:Disconnect()
		self._stepConnection = nil
	end
end

function PingInput:_openWheel()
	self._context = self:_currentContext()
	self._aim = PingTarget.resolve() -- the point aimed at when the hold began
	self._cursor = Vector2.zero
	local kinds = PingKinds.wheel(self._context, PingConfig.Wheel.UseEnemyWasHere)
	self._wheel:open(kinds, HudStyle.scaleFor(Workspace.CurrentCamera.ViewportSize))
	self._wheel:setOffset(Vector2.zero)
	self._voice:playWheel("PingWheelOpen")
	-- Freeze camera look while the wheel is open (WASD keeps working).
	ContextActionService:BindActionAtPriority(FREEZE_ACTION, function()
		return Enum.ContextActionResult.Sink
	end, false, PingConfig.InputPriority + 100, Enum.UserInputType.MouseMovement)
	self._lastSector = nil
	self._lastTick = 0
end

function PingInput:_closeWheel()
	if self._wheel:isOpen() then
		self._wheel:close()
		ContextActionService:UnbindAction(FREEZE_ACTION)
	end
end

function PingInput:_onInputChanged(input: InputObject)
	if not self._wheel:isOpen() then
		return
	end
	local offset = nil
	local deadzone = PingConfig.Wheel.DeadzonePx
	if input.UserInputType == Enum.UserInputType.MouseMovement then
		local limit = PingConfig.Wheel.RadiusPx * 1.2
		local cursor = self._cursor + Vector2.new(input.Delta.X, input.Delta.Y)
		if cursor.Magnitude > limit then
			cursor = cursor.Unit * limit
		end
		self._cursor = cursor
		offset = cursor
	elseif input.KeyCode == Enum.KeyCode.Thumbstick2 then
		local stick = Vector2.new(input.Position.X, -input.Position.Y)
		if stick.Magnitude < PingConfig.Wheel.StickDeadzone then
			stick = Vector2.zero
		end
		self._cursor = stick * 100
		offset = self._cursor
	elseif input.UserInputType == Enum.UserInputType.Touch and input == self._heldInput then
		offset = Vector2.new(input.Position.X, input.Position.Y) - self._startPosition
		self._cursor = offset
	end
	if offset then
		local sector = self._wheel:setOffset(offset, deadzone)
		if sector ~= self._lastSector then
			self._lastSector = sector
			if sector ~= nil and os.clock() - self._lastTick > 0.05 then
				self._lastTick = os.clock()
				self._voice:playWheel("PingWheelTick")
			end
		end
	end
end

function PingInput:_abort()
	self._gesture:reset()
	self._heldInput = nil
	self:_stopStepping()
	self:_closeWheel()
end

-- ─── Outcomes ───────────────────────────────────────────────────────────────

function PingInput:_finish(result: string?)
	self:_stopStepping()
	self._heldInput = nil
	if result == "WheelSelect" then
		local sector = self._wheel.selected
		local kindId = self._wheel:kindAt(sector)
		self:_closeWheel()
		if kindId then
			self:_placeFromWheel(kindId)
		end
	elseif result == "Tap" then
		self:_tap()
	elseif result == "DoubleTap" then
		self:_doubleTap()
	end
end

function PingInput:_placeFromWheel(kindId: string)
	local kind = PingKinds.List[kindId]
	local aim = self._aim
	local pos = if aim then aim.pos else rootPosition()
	if kind.atOwner then
		pos = rootPosition() or pos
	end
	if not pos then
		self._voice:onDenied()
		return
	end
	self._client.request(kindId, pos, nil, true)
end

-- The ping marker under the crosshair answers or cancels it.
function PingInput:_markerUnderCrosshair(): any?
	local camera = Workspace.CurrentCamera
	if not camera then
		return nil
	end
	local viewport = camera.ViewportSize
	local radius = PingConfig.MarkerHitRadiusPx * HudStyle.scaleFor(viewport)
	return self._markers:markerAt(viewport / 2, radius)
end

function PingInput:_tap()
	local marker = self:_markerUnderCrosshair()
	if marker then
		if marker.ownerUserId == player.UserId then
			self._client.cancel(marker)
			self._voice:onCancelled()
		elseif not marker.localOnly then
			self._client.reply(marker)
		end
		self._lastPlaced = nil
		return
	end
	if self:_currentContext() == "Downed" then
		local pos = rootPosition()
		if pos then
			self._lastPlaced = nil
			self._client.request("Help", pos, nil, false)
		end
		return
	end
	local result, reason = PingTarget.resolve()
	if not result then
		if reason == "nothing" then
			self._voice:onDenied()
		end
		self._lastPlaced = nil
		return
	end
	local record = self._client.request(result.kind, result.pos, result.target, false)
	self._lastPlaced = if record
		then { record = record, kind = result.kind, pos = result.pos, at = os.clock() }
		else nil
end

-- A second tap turns the first ping into an enemy ping at the same spot.
function PingInput:_doubleTap()
	local last = self._lastPlaced
	self._lastPlaced = nil
	if last and last.kind == "Enemy" then
		return -- the first tap was already an enemy ping
	end
	if self:_currentContext() == "Downed" then
		return
	end
	local pos = nil
	if last and os.clock() - last.at <= PingConfig.Gesture.DoubleTapWindow + 0.5 then
		self._client.cancel(last.record)
		pos = last.pos
	else
		local result = PingTarget.resolve()
		pos = if result then result.pos else nil
	end
	if not pos then
		self._voice:onDenied()
		return
	end
	local record = self._client.request("Enemy", pos, nil, false)
	if record then
		self._lastPlaced = { record = record, kind = "Enemy", pos = pos, at = os.clock() }
	end
end

function PingInput:destroy()
	self:_abort()
	ContextActionService:UnbindAction(ACTION)
	for _, connection in self._connections do
		connection:Disconnect()
	end
end

return PingInput
