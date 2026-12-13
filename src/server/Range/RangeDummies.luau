--[[
	RangeDummies

	Spawns and steps every training dummy of the range (docs/specs/firing-range.md
	7.1): lane dummies on their pads (and later towers and pit), strafing yard
	dummies, and the Coil Station dummies. They are server-simulated R15 rigs
	dressed as training frames (Shared/Characters/TrainingFrame), registered with
	gunplay (shield tier, hitboxes) and moved by the pure DummyBrain.

	Rules kept from the old range: eliminated dummies turn see-through and stand
	up after RespawnTime; shield and health refill RegenDelay seconds after the
	last hit. The server makes no BillboardGuis: bars appear on the shooter's
	screen only (Client/Range/DummyBars) and the time to kill goes to the shooter
	through RangeNet's RangeEvent.

	TTK: from the first hit on a fresh dummy to the knock, only when the same
	player landed both. Combat.Damaged and Combat.Died carry the attacker.
]]

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local AbilityConfig = require(ReplicatedStorage.Shared.Abilities.AbilityConfig)
local DummyBrain = require(ReplicatedStorage.Shared.Range.DummyBrain)
local RangeConfig = require(ReplicatedStorage.Shared.Range.RangeConfig)
local RangeNet = require(ReplicatedStorage.Shared.Range.RangeNet)
local TrainingFrame = require(ReplicatedStorage.Shared.Characters.TrainingFrame)
local Combat = require(script.Parent.Parent.Gunplay.Combat)

local TUNING = RangeConfig.Dummies

local RangeDummies = {}

export type Spec = {
	name: string,
	group: string, -- "Lane", "Yard" or "Coil"
	parent: Instance,
	position: Vector3,
	facing: Vector3,
	tier: number,
	meters: number?,
	-- Fixed strafe (Coil dummies): ignores the range settings.
	fixedStrafe: { axis: Vector3, width: number, speed: number }?,
	-- Strafe width for dummies that follow the range settings (Lane, Yard).
	width: number?,
}

type Entry = {
	model: Model,
	group: string,
	defaultTier: number,
	tier: number,
	downUntil: number, -- 0 = standing, math.huge = down until reset
	center: Vector3,
	axis: Vector3,
	brain: DummyBrain.State,
	fixedStrafe: { axis: Vector3, width: number, speed: number }?,
	firstHitAt: number?,
	firstHitBy: Player?,
	damageTotal: number,
	meters: number?,
}

local entries: { Entry } = {}
local byModel: { [Model]: Entry } = {}
local registerCharacter: ((Model, number) -> ())? = nil
local heartbeat: RBXScriptConnection? = nil
local rangeEvent: RemoteEvent? = nil
local settings = table.clone(RangeConfig.DummyDefaults)
local seedCounter = 0

local ORIGINAL_TRANSPARENCY = "RangeOrigTransparency"

-- ─── Down and up ────────────────────────────────────────────────────────────

local function forEachVisualPart(model: Model, callback: (BasePart) -> ())
	for _, child in model:GetChildren() do
		if child:IsA("BasePart") and child.Name ~= "HumanoidRootPart" then
			callback(child)
		elseif child:IsA("Model") or child:IsA("Folder") then
			-- Armor and training frame parts. The Hitboxes folder is skipped: it stays invisible.
			if child.Name == TrainingFrame.FolderName or child.Name == "DriftlineArmor" then
				for _, part in child:GetChildren() do
					if part:IsA("BasePart") then
						callback(part)
					end
				end
			end
		end
	end
end

local function setDowned(model: Model, downed: boolean)
	model:SetAttribute(RangeNet.Attributes.Down, downed)
	forEachVisualPart(model, function(part)
		if downed then
			if part:GetAttribute(ORIGINAL_TRANSPARENCY) == nil then
				part:SetAttribute(ORIGINAL_TRANSPARENCY, part.Transparency)
			end
			part.Transparency = math.max(part.Transparency, TUNING.DownedTransparency)
		else
			local original = part:GetAttribute(ORIGINAL_TRANSPARENCY)
			if original ~= nil then
				part.Transparency = original
				part:SetAttribute(ORIGINAL_TRANSPARENCY, nil)
			end
		end
	end)
end

local function stand(entry: Entry)
	entry.downUntil = 0
	entry.firstHitAt = nil
	entry.firstHitBy = nil
	entry.damageTotal = 0
	setDowned(entry.model, false)
	Combat.setupCharacter(entry.model, entry.tier)
end

-- ─── Settings ───────────────────────────────────────────────────────────────

local function modeFor(entry: Entry): string
	if entry.fixedStrafe then
		return "Strafe"
	elseif entry.group == "Lane" then
		return settings.LaneMode
	elseif entry.group == "Yard" then
		return settings.YardMode
	end
	return "Still"
end

local function tierFor(entry: Entry): number
	local override = if entry.group == "Lane"
		then settings.LaneTier
		elseif entry.group == "Yard" then settings.YardTier
		else nil
	if type(override) == "number" then
		return override
	end
	return entry.defaultTier
end

local function retier(entry: Entry)
	local tier = tierFor(entry)
	if tier ~= entry.tier then
		entry.tier = tier
		TrainingFrame.setTier(entry.model, tier)
		if entry.downUntil == 0 then
			Combat.setupCharacter(entry.model, tier)
		end
	end
end

-- Merges new shared settings (FR-C passes validated values) and applies them.
function RangeDummies.applySettings(new: { [string]: any })
	for key, value in new do
		settings[key] = value
	end
	for _, entry in entries do
		retier(entry)
	end
end

function RangeDummies.getSettings(): { [string]: any }
	return settings
end

-- Everyone stands up with a fresh shield and health (the console's "Reset dummies").
function RangeDummies.resetAll()
	for _, entry in entries do
		stand(entry)
	end
end

-- ─── Spawning ───────────────────────────────────────────────────────────────

local function makeModel(spec: Spec): Model
	local description = Instance.new("HumanoidDescription")
	local dummy = Players:CreateHumanoidModelFromDescription(description, Enum.HumanoidRigType.R15)
	dummy.Name = spec.name
	dummy:SetAttribute("DriftlineDummy", true)
	dummy:SetAttribute(RangeNet.Attributes.Group, spec.group)
	if spec.meters then
		dummy:SetAttribute(RangeNet.Attributes.Distance, spec.meters)
	end
	dummy.ModelStreamingMode = Enum.ModelStreamingMode.Atomic

	local humanoid = dummy:FindFirstChildOfClass("Humanoid") :: Humanoid
	humanoid.DisplayDistanceType = Enum.HumanoidDisplayDistanceType.None
	humanoid.HealthDisplayType = Enum.HumanoidHealthDisplayType.AlwaysOff
	humanoid.BreakJointsOnDeath = false
	humanoid:SetStateEnabled(Enum.HumanoidStateType.Dead, false)
	humanoid:SetStateEnabled(Enum.HumanoidStateType.FallingDown, false)
	humanoid:SetStateEnabled(Enum.HumanoidStateType.Ragdoll, false)

	local root = dummy:FindFirstChild("HumanoidRootPart") :: BasePart
	local height = humanoid.HipHeight + root.Size.Y / 2
	local at = spec.position + Vector3.new(0, height, 0)
	dummy:PivotTo(CFrame.lookAt(at, at + spec.facing))
	return dummy
end

function RangeDummies.spawn(spec: Spec): Model
	assert(registerCharacter, "RangeDummies.init must run before spawn")
	local dummy = makeModel(spec)
	TrainingFrame.dress(dummy, spec.tier)
	dummy.Parent = spec.parent
	local root = dummy:FindFirstChild("HumanoidRootPart") :: BasePart
	root:SetNetworkOwner(nil)
	registerCharacter(dummy, spec.tier)
	CollectionService:AddTag(dummy, RangeNet.Tags.Dummy)
	CollectionService:AddTag(dummy, AbilityConfig.Tags.Target)

	seedCounter += 1
	local width = if spec.fixedStrafe then spec.fixedStrafe.width else (spec.width or TUNING.LaneStrafeWidth)
	local entry: Entry = {
		model = dummy,
		group = spec.group,
		defaultTier = spec.tier,
		tier = spec.tier,
		downUntil = 0,
		center = spec.position,
		axis = if spec.fixedStrafe then spec.fixedStrafe.axis.Unit else Vector3.xAxis,
		brain = DummyBrain.new(seedCounter, width),
		fixedStrafe = spec.fixedStrafe,
		firstHitAt = nil,
		firstHitBy = nil,
		damageTotal = 0,
		meters = spec.meters,
	}
	table.insert(entries, entry)
	byModel[dummy] = entry
	retier(entry)
	return dummy
end

-- ─── Stepping ───────────────────────────────────────────────────────────────

local function step(entry: Entry, t: number)
	local model = entry.model
	local humanoid = model:FindFirstChildOfClass("Humanoid")
	if not humanoid or not model.Parent then
		return
	end
	local lastDamaged = model:GetAttribute("LastDamaged") or 0

	if entry.downUntil > 0 then
		humanoid:Move(Vector3.zero, false)
		if settings.Respawn ~= "Off" and entry.downUntil ~= math.huge and t >= entry.downUntil then
			stand(entry)
		elseif settings.Respawn ~= "Off" and entry.downUntil == math.huge then
			-- Respawn was switched back on: stand up after the usual delay.
			entry.downUntil = t + TUNING.RespawnTime
		end
		return
	end

	if humanoid.Health <= 0 then
		entry.downUntil = if settings.Respawn == "Off" then math.huge else t + TUNING.RespawnTime
		setDowned(model, true)
		return
	end

	local shield, maxShield = Combat.getShield(model)
	if t - lastDamaged > TUNING.RegenDelay then
		entry.firstHitAt = nil
		entry.firstHitBy = nil
		entry.damageTotal = 0
		if shield < maxShield or humanoid.Health < humanoid.MaxHealth then
			Combat.setupCharacter(model, entry.tier)
		end
	end

	local root = model:FindFirstChild("HumanoidRootPart") :: BasePart?
	if not root then
		return
	end
	local fixed = entry.fixedStrafe
	local mode = modeFor(entry)
	local brainSettings = if fixed
		then { mode = "Strafe", speed = "Run", intervals = "Random" }
		else { mode = mode, speed = settings.StrafeSpeed, intervals = settings.Intervals }
	local offset = (root.Position - entry.center):Dot(entry.axis)
	local dir, speed = DummyBrain.step(entry.brain, brainSettings, offset, t, TUNING)
	if fixed then
		speed = fixed.speed
	end
	humanoid.WalkSpeed = speed
	humanoid:Move(entry.axis * dir, false)
end

local function connectCombat()
	Combat.Damaged:Connect(function(victim: Model, attacker: Player?, damage: number)
		local entry = byModel[victim]
		if not entry then
			return
		end
		if not entry.firstHitAt then
			entry.firstHitAt = Workspace:GetServerTimeNow()
			entry.firstHitBy = attacker
			entry.damageTotal = 0
		end
		entry.damageTotal += damage
	end)
	Combat.Died:Connect(function(victim: Model, killer: Player?)
		local entry = byModel[victim]
		if not entry or not rangeEvent then
			return
		end
		local firstHitAt, firstHitBy = entry.firstHitAt, entry.firstHitBy
		if killer and firstHitAt and firstHitBy == killer and killer.Parent then
			rangeEvent:FireClient(killer, {
				kind = "Knock",
				ttk = math.max(0, Workspace:GetServerTimeNow() - firstHitAt),
				tier = entry.tier,
				distance = entry.meters or victim:GetAttribute(RangeNet.Attributes.Distance),
				damage = entry.damageTotal,
			})
		end
	end)
end

function RangeDummies.init(register: (Model, number) -> ())
	registerCharacter = register
	if not rangeEvent then
		rangeEvent = RangeNet.ensureRemotes().RangeEvent
		connectCombat()
	end
end

function RangeDummies.start()
	if heartbeat then
		return
	end
	heartbeat = RunService.Heartbeat:Connect(function()
		local t = Workspace:GetServerTimeNow()
		for _, entry in entries do
			step(entry, t)
		end
	end)
end

-- Forgets dummies whose models are gone (a rebuild destroys the old folder).
function RangeDummies.prune()
	for i = #entries, 1, -1 do
		local entry = entries[i]
		if not entry.model.Parent then
			byModel[entry.model] = nil
			table.remove(entries, i)
		end
	end
end

return RangeDummies
