--[[
	MovementLink

	The small interface between abilities and the movement controller (client
	only). Abilities never set the character's velocity themselves when the
	movement controller is listening; they ask through here, so dashes,
	launches and slows go through one place that can later be predicted and
	checked by Server Authority.

	For abilities:
	  MovementLink.applyImpulse({ velocity = Vector3, mode = "Set" | "Add", source = "Tailwind" })
	      "Set" replaces your velocity, "Add" adds to it. The movement controller
	      should put you in the air state and keep the speed (air rules apply after).
	  MovementLink.getSpeedMultiplier() -> number
	      Product of every active ability slow/haste on the local character (1 = none).
	  MovementLink.getState() -> "Ground" | "Slide" | "Air" | "Mantle" | "Unknown"

	For the movement controller (to add on the movement side):
	  local unbind = MovementLink.bind({
	      applyImpulse = function(impulse) ... end, -- queue it; apply on the next step
	      getState = function() return controller.state end,
	  })
	  and multiply the ground target speed by MovementLink.getSpeedMultiplier().

	Until the controller binds, a fallback applies impulses straight to the
	HumanoidRootPart and holds the horizontal speed for a few frames, long
	enough for the controller's air state to pick it up. It works for launches
	that leave the ground (every current ability adds lift), but not for slows.
]]

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")

local MovementLink = {}

export type Impulse = {
	velocity: Vector3,
	mode: "Set" | "Add",
	source: string,
}

export type Consumer = {
	applyImpulse: ((Impulse) -> ())?,
	getState: (() -> string)?,
}

local consumer: Consumer? = nil
local speedModifiers: { [string]: { multiplier: number, untilTime: number } } = {}

local FALLBACK_HOLD_FRAMES = 5
local SLOW_MULTIPLIER_ATTR = "AbilitySlowMultiplier"
local SLOW_UNTIL_ATTR = "AbilitySlowUntil"

-- Called by the movement controller. Returns a function that unbinds it.
function MovementLink.bind(newConsumer: Consumer): () -> ()
	consumer = newConsumer
	return function()
		if consumer == newConsumer then
			consumer = nil
		end
	end
end

function MovementLink.isBound(): boolean
	return consumer ~= nil
end

local function localCharacter(): (Model?, Humanoid?, BasePart?)
	local player = Players.LocalPlayer
	local character = player and player.Character
	if not character then
		return nil, nil, nil
	end
	local humanoid = character:FindFirstChildOfClass("Humanoid")
	local root = character:FindFirstChild("HumanoidRootPart") :: BasePart?
	return character, humanoid, root
end

local function fallbackImpulse(impulse: Impulse)
	local _, humanoid, root = localCharacter()
	if not humanoid or not root then
		return
	end
	local target = impulse.velocity
	if impulse.mode == "Add" then
		target += root.AssemblyLinearVelocity
	end
	root.AssemblyLinearVelocity = target
	if target.Y > 0 then
		humanoid:ChangeState(Enum.HumanoidStateType.Freefall)
	end
	-- Hold the horizontal part for a few frames: the controller reads its own
	-- remembered speed on the first airborne frame, then trusts the real one.
	local horizontal = Vector3.new(target.X, 0, target.Z)
	local frames = 0
	local connection
	connection = RunService.PreSimulation:Connect(function()
		frames += 1
		-- Stop after a few frames, or once we're back on the ground (the first
		-- frame may still read as grounded while the launch takes off).
		local landed = frames > 2 and humanoid.FloorMaterial ~= Enum.Material.Air
		if frames > FALLBACK_HOLD_FRAMES or not root.Parent or landed then
			connection:Disconnect()
			return
		end
		local current = root.AssemblyLinearVelocity
		root.AssemblyLinearVelocity = Vector3.new(horizontal.X, current.Y, horizontal.Z)
	end)
end

function MovementLink.applyImpulse(impulse: Impulse)
	local current = consumer
	if current and current.applyImpulse then
		current.applyImpulse(impulse)
	else
		fallbackImpulse(impulse)
	end
end

-- A local, client-side speed change (for example a haste). Expires by itself.
function MovementLink.setSpeedModifier(source: string, multiplier: number, duration: number)
	speedModifiers[source] = { multiplier = multiplier, untilTime = os.clock() + duration }
end

function MovementLink.clearSpeedModifier(source: string)
	speedModifiers[source] = nil
end

function MovementLink.getSpeedMultiplier(): number
	local now = os.clock()
	local result = 1
	for source, modifier in speedModifiers do
		if now >= modifier.untilTime then
			speedModifiers[source] = nil
		else
			result *= modifier.multiplier
		end
	end
	-- Slows from enemy abilities are set by the server on the character.
	local character = localCharacter()
	if character then
		local untilTime = character:GetAttribute(SLOW_UNTIL_ATTR)
		local multiplier = character:GetAttribute(SLOW_MULTIPLIER_ATTR)
		if
			type(untilTime) == "number"
			and type(multiplier) == "number"
			and workspace:GetServerTimeNow() < untilTime
		then
			result *= multiplier
		end
	end
	return result
end

function MovementLink.getState(): string
	local current = consumer
	if current and current.getState then
		return current.getState()
	end
	local _, humanoid = localCharacter()
	if not humanoid then
		return "Unknown"
	end
	if humanoid.FloorMaterial == Enum.Material.Air then
		return "Air"
	end
	return "Ground"
end

return MovementLink
