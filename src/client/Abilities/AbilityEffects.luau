--[[
	AbilityEffects (client)

	Everything visual on the client side of abilities:
	  - predicted "ghost" copies of deployables, removed when the real one
	    arrives from the server (or when the server says no)
	  - thrown-object flights along the shared Ballistics path
	  - reveal outlines that show through walls (from the server's Reveal event)
	  - one-shot effects the server broadcasts (sonar pings, Tideline wave,
	    dash streaks) so enemies get a tell
	  - Crosswind Gate pass-through detection for your own character (clients own
	    their physics, so the launch happens here, through MovementLink)

	All greybox: neon parts and tweens, to be replaced by real VFX and sounds.
]]

local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")

local Shared = ReplicatedStorage.Shared.Abilities
local AbilityConfig = require(Shared.AbilityConfig)
local AbilityRemotes = require(Shared.AbilityRemotes)
local Ballistics = require(Shared.Ballistics)
local MovementLink = require(ReplicatedStorage.Shared.MovementLink)
local AudioEvents = require(ReplicatedStorage.Shared.Audio.AudioEvents)

local Attr = AbilityConfig.Attr

local AbilityEffects = {}
AbilityEffects.__index = AbilityEffects

type Ghost = { kind: string, model: Instance, expires: number }

local function effectPart(size: Vector3, cframe: CFrame, color: Color3, shape: Enum.PartType?): Part
	local part = Instance.new("Part")
	part.Anchored = true
	part.CanCollide = false
	part.CanQuery = false
	part.CanTouch = false
	part.CastShadow = false
	part.Size = size
	part.CFrame = cframe
	part.Color = color
	part.Material = Enum.Material.Neon
	if shape then
		part.Shape = shape
	end
	return part
end

function AbilityEffects.new(player: Player)
	local self = setmetatable({}, AbilityEffects)
	self._player = player
	self._ghosts = {} :: { Ghost }
	self._reveals = {} :: { [Model]: { highlight: Highlight, expires: number } }
	self._gateCooldowns = {} :: { [Instance]: number }
	self._gateSides = {} :: { [Instance]: number }
	self._folder = Instance.new("Folder")
	self._folder.Name = "AbilityEffects"
	self._folder.Parent = workspace
	self._connections = {}
	return self
end

function AbilityEffects:start()
	local remotes = AbilityRemotes.get()
	table.insert(
		self._connections,
		remotes.Reveal.OnClientEvent:Connect(function(models, duration)
			if type(models) == "table" and type(duration) == "number" then
				for _, model in models do
					if typeof(model) == "Instance" and model:IsA("Model") then
						self:reveal(model, duration)
					end
				end
			end
		end)
	)
	table.insert(
		self._connections,
		remotes.Effect.OnClientEvent:Connect(function(kind, data)
			if type(kind) == "string" and type(data) == "table" then
				self:playEffect(kind, data)
			end
		end)
	)
	-- A real deployable of ours arrived: drop the oldest predicted ghost of that kind.
	table.insert(
		self._connections,
		CollectionService:GetInstanceAddedSignal(AbilityConfig.Tags.Deployable):Connect(function(model)
			if model:GetAttribute(Attr.OwnerUserId) == self._player.UserId then
				self:_resolveGhost(model:GetAttribute(Attr.DeployableKind))
			end
		end)
	)
	table.insert(
		self._connections,
		RunService.RenderStepped:Connect(function()
			self:_update()
		end)
	)
end

-- ── Ghosts (predicted deployables) ──────────────────────────────────────────

-- Shows `model` until the real deployable of `kind` arrives or `timeout` passes.
-- Returns a function that removes it (used for rollback).
function AbilityEffects:addGhost(kind: string, model: Instance, timeout: number): () -> ()
	model.Parent = self._folder
	local ghost: Ghost = { kind = kind, model = model, expires = os.clock() + timeout }
	table.insert(self._ghosts, ghost)
	return function()
		local index = table.find(self._ghosts, ghost)
		if index then
			table.remove(self._ghosts, index)
		end
		model:Destroy()
	end
end

function AbilityEffects:_resolveGhost(kind: any)
	for index, ghost in self._ghosts do
		if ghost.kind == kind then
			table.remove(self._ghosts, index)
			ghost.model:Destroy()
			return
		end
	end
end

-- Flies a small glowing object along a throw path, then leaves it as a ghost.
function AbilityEffects:throwGhost(kind: string, throw: Ballistics.ThrowResult, color: Color3): () -> ()
	local ball =
		effectPart(Vector3.new(0.8, 0.8, 0.8), CFrame.new(throw.points[1]), color, Enum.PartType.Ball)
	local remove = self:addGhost(kind, ball, throw.flightTime + 1.5)
	local started = os.clock()
	local connection
	connection = RunService.RenderStepped:Connect(function()
		if not ball.Parent then
			connection:Disconnect()
			return
		end
		local t = os.clock() - started
		ball.CFrame = CFrame.new(Ballistics.sample(throw, math.min(t, throw.flightTime)))
		if t >= throw.flightTime then
			connection:Disconnect()
			if not throw.instance then
				remove() -- missed: nothing will land
			end
		end
	end)
	return remove
end

-- A ring that follows the character during a wind-up. Returns a remover.
function AbilityEffects:windup(root: BasePart, color: Color3, duration: number): () -> ()
	local ring = effectPart(Vector3.new(0.3, 8, 8), root.CFrame, color, Enum.PartType.Cylinder)
	ring.Material = Enum.Material.ForceField
	ring.Parent = self._folder
	local started = os.clock()
	local connection
	connection = RunService.RenderStepped:Connect(function()
		local t = os.clock() - started
		if t > duration + 0.2 or not root.Parent or not ring.Parent then
			connection:Disconnect()
			ring:Destroy()
			return
		end
		local size = 8 + 6 * (t / math.max(duration, 0.01))
		ring.Size = Vector3.new(0.3, size, size)
		ring.CFrame = CFrame.new(root.Position - Vector3.new(0, 2.8, 0)) * CFrame.Angles(0, 0, math.rad(90))
	end)
	return function()
		connection:Disconnect()
		ring:Destroy()
	end
end

-- ── Reveals ─────────────────────────────────────────────────────────────────

function AbilityEffects:reveal(model: Model, duration: number)
	local entry = self._reveals[model]
	local expires = os.clock() + duration
	if entry then
		entry.expires = math.max(entry.expires, expires)
		return
	end
	local highlight = Instance.new("Highlight")
	highlight.Name = "DriftlineReveal"
	highlight.Adornee = model
	highlight.DepthMode = Enum.HighlightDepthMode.AlwaysOnTop
	highlight.FillColor = AbilityConfig.RevealColor
	highlight.FillTransparency = 0.65
	highlight.OutlineColor = AbilityConfig.RevealColor
	highlight.OutlineTransparency = 0
	highlight.Parent = self._folder
	self._reveals[model] = { highlight = highlight, expires = expires }
end

-- ── Broadcast effects (tells) ───────────────────────────────────────────────

local SPARK_TEXTURE = "rbxasset://textures/particles/sparkles_main.dds"

-- A short light pulse at a point (no shadows; it's a tell, not a lamp).
function AbilityEffects:_lightPulse(position: Vector3, color: Color3, range: number, duration: number)
	local anchor = effectPart(Vector3.one * 0.1, CFrame.new(position), color)
	anchor.Transparency = 1
	anchor.Parent = self._folder
	local light = Instance.new("PointLight")
	light.Color = color
	light.Range = range
	light.Brightness = 4
	light.Shadows = false
	light.Parent = anchor
	TweenService:Create(light, TweenInfo.new(duration, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
		Brightness = 0,
	}):Play()
	task.delay(duration, function()
		anchor:Destroy()
	end)
end

-- One burst of sparkles at a point, spreading in all directions.
function AbilityEffects:_sparkBurst(position: Vector3, color: Color3, amount: number, speed: number)
	local anchor = effectPart(Vector3.one * 0.1, CFrame.new(position), color)
	anchor.Transparency = 1
	anchor.Parent = self._folder
	local emitter = Instance.new("ParticleEmitter")
	emitter.Enabled = false
	emitter.Texture = SPARK_TEXTURE
	emitter.Color = ColorSequence.new(Color3.new(1, 1, 1), color)
	emitter.LightEmission = 1
	emitter.LightInfluence = 0
	emitter.Brightness = 5
	emitter.Size =
		NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.25), NumberSequenceKeypoint.new(1, 0) })
	emitter.Lifetime = NumberRange.new(0.3, 0.6)
	emitter.Speed = NumberRange.new(speed * 0.5, speed)
	emitter.SpreadAngle = Vector2.new(180, 180)
	emitter.Drag = 3
	emitter.Parent = anchor
	emitter:Emit(amount)
	task.delay(0.8, function()
		anchor:Destroy()
	end)
end

-- Thin glowing ground ring that grows from 0 to `radius` (the leading edge
-- of a wave or ping), fading as it goes.
function AbilityEffects:_edgeRing(position: Vector3, radius: number, duration: number, color: Color3)
	local ring = effectPart(
		Vector3.new(0.15, 1, 1),
		CFrame.new(position + Vector3.new(0, 0.15, 0)) * CFrame.Angles(0, 0, math.rad(90)),
		color,
		Enum.PartType.Cylinder
	)
	ring.Transparency = 0.15
	ring.Parent = self._folder
	TweenService:Create(ring, TweenInfo.new(duration, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
		Size = Vector3.new(0.15, radius * 2, radius * 2),
		Transparency = 0.85,
	}):Play()
	task.delay(duration, function()
		ring:Destroy()
	end)
end

function AbilityEffects:playEffect(kind: string, data: { [string]: any })
	if kind == "SonarPing" and typeof(data.position) == "Vector3" and type(data.radius) == "number" then
		local color = Color3.fromRGB(80, 170, 230)
		self:_expandingSphere(data.position, data.radius, 0.6, color)
		-- Visual polish (no gameplay change): bright core, light pulse, ground edge.
		self:_sparkBurst(data.position, color, 18, 14)
		self:_lightPulse(data.position, color, math.min(data.radius, 40), 0.6)
		self:_edgeRing(data.position - Vector3.new(0, 2.5, 0), data.radius, 0.6, color)
	elseif
		kind == "TidelineWave"
		and typeof(data.position) == "Vector3"
		and type(data.radius) == "number"
	then
		local color = Color3.fromRGB(80, 170, 230)
		local travel = data.travelTime or 2
		self:_expandingRing(data.position, data.radius, travel, color)
		-- Bright leading edge on the ground and a pulse where the wave starts.
		self:_edgeRing(
			data.position - Vector3.new(0, 2.5, 0),
			data.radius,
			travel,
			Color3.fromRGB(170, 225, 255)
		)
		self:_lightPulse(data.position, color, 24, 0.5)
		self:_sparkBurst(data.position, color, 14, 10)
	elseif kind == "TailwindStreak" and typeof(data.position) == "Vector3" then
		local color = Color3.fromRGB(240, 176, 60)
		self:streak(data.position, data.direction, color)
		self:_sparkBurst(data.position, color, 10, 8)
		self:_lightPulse(data.position, color, 12, 0.3)
	end
end

function AbilityEffects:_expandingSphere(position: Vector3, radius: number, duration: number, color: Color3)
	local sphere = effectPart(Vector3.one, CFrame.new(position), color, Enum.PartType.Ball)
	sphere.Material = Enum.Material.ForceField
	sphere.Parent = self._folder
	local info = TweenInfo.new(duration, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
	TweenService:Create(sphere, info, { Size = Vector3.one * radius * 2, Transparency = 0.6 }):Play()
	task.delay(duration + 0.1, function()
		sphere:Destroy()
	end)
end

function AbilityEffects:_expandingRing(position: Vector3, radius: number, duration: number, color: Color3)
	local ring = effectPart(
		Vector3.new(6, 1, 1),
		CFrame.new(position) * CFrame.Angles(0, 0, math.rad(90)),
		color,
		Enum.PartType.Cylinder
	)
	ring.Material = Enum.Material.ForceField
	ring.Parent = self._folder
	local info = TweenInfo.new(duration, Enum.EasingStyle.Linear)
	TweenService:Create(ring, info, { Size = Vector3.new(6, radius * 2, radius * 2) }):Play()
	task.delay(duration, function()
		local fade = TweenService:Create(ring, TweenInfo.new(0.4), { Transparency = 1 })
		fade:Play()
		fade.Completed:Wait()
		ring:Destroy()
	end)
end

function AbilityEffects:streak(position: Vector3, direction: any, color: Color3)
	local dir = if typeof(direction) == "Vector3" and direction.Magnitude > 0.1 then direction.Unit else nil
	for i = 0, 3 do
		local offset = if dir then -dir * i * 2.5 else Vector3.zero
		local bit = effectPart(Vector3.new(0.3, 0.3, 3), CFrame.new(position + offset), color)
		if dir then
			bit.CFrame = CFrame.lookAt(position + offset, position + offset + dir)
		end
		bit.Transparency = 0.2 + i * 0.15
		bit.Parent = self._folder
		TweenService:Create(bit, TweenInfo.new(0.35), { Transparency = 1, Size = Vector3.new(0.05, 0.05, 4) })
			:Play()
		task.delay(0.4, function()
			bit:Destroy()
		end)
	end
end

-- ── Per-frame work ──────────────────────────────────────────────────────────

function AbilityEffects:_update()
	local clock = os.clock()
	for index = #self._ghosts, 1, -1 do
		local ghost = self._ghosts[index]
		if clock >= ghost.expires then
			table.remove(self._ghosts, index)
			ghost.model:Destroy()
		end
	end
	for model, entry in self._reveals do
		if clock >= entry.expires or not model.Parent then
			entry.highlight:Destroy()
			self._reveals[model] = nil
		end
	end
	self:_checkGates()
end

-- Crosswind Gate: launch our own character when it passes through a gate field.
function AbilityEffects:_checkGates()
	local character = self._player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
	if not root then
		return
	end
	local clock = os.clock()
	for _, model in CollectionService:GetTagged(AbilityConfig.Tags.Deployable) do
		if model:GetAttribute(Attr.DeployableKind) ~= "CrosswindGate" then
			continue
		end
		local field = model:FindFirstChild("Field") :: BasePart?
		if not field then
			continue
		end
		local localPos = field.CFrame:PointToObjectSpace(root.Position)
		local half = field.Size / 2
		local inside = math.abs(localPos.X) <= half.X and math.abs(localPos.Y) <= half.Y + 1
		local side = if localPos.Z >= 0 then 1 else -1
		local previousSide = self._gateSides[field]
		self._gateSides[field] = side
		local crossed = previousSide ~= nil and previousSide ~= side
		if inside and crossed and clock >= (self._gateCooldowns[field] or 0) then
			self._gateCooldowns[field] = clock + (field:GetAttribute("ReuseDelay") or 0.8)
			-- Fling along the gate in the direction you crossed it.
			local direction = field.CFrame.LookVector * -side
			direction = Vector3.new(direction.X, 0, direction.Z).Unit
			local velocity = root.AssemblyLinearVelocity
			local along = Vector3.new(velocity.X, 0, velocity.Z):Dot(direction)
			local boost = field:GetAttribute("BoostSpeed") or 50
			local lift = field:GetAttribute("BoostLift") or 14
			local newVelocity = direction * math.max(boost, along)
				+ Vector3.new(0, math.max(velocity.Y, lift), 0)
			MovementLink.applyImpulse({ velocity = newVelocity, mode = "Set", source = "CrosswindGate" })
			AudioEvents.emit("GatePass", { position = field.Position })
			self:streak(root.Position, direction, Color3.fromRGB(240, 176, 60))
		end
	end
	-- Forget gates that are gone.
	for field in self._gateSides do
		if not field.Parent then
			self._gateSides[field] = nil
			self._gateCooldowns[field] = nil
		end
	end
end

function AbilityEffects:destroy()
	for _, connection in self._connections do
		connection:Disconnect()
	end
	self._folder:Destroy()
end

return AbilityEffects
