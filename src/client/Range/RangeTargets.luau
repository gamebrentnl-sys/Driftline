--[[
	RangeTargets

	Client side of the range's steel (docs/specs/firing-range.md 7.7). Plates,
	silhouettes and carriage boards are real, anchored parts tagged
	DriftlineRangeTarget, so your bullets stop on them like on a wall. Nothing
	about them is on the server: this module only
	  - slides the carriages along their rails, deterministically from
	    Workspace:GetServerTimeNow() (TargetMath), only while you are close;
	  - flashes a part you hit (gold head, red body), plays a steel ping and
	    shows a floating damage number in the HUD's style.

	Plate shots count as shots in the stats strip, never as hits: only
	server-confirmed dummy hits are hits. The "Hit markers" range setting
	(personal) turns the flash, number and ping off.
]]

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local RangeConfig = require(ReplicatedStorage.Shared.Range.RangeConfig)
local RangeSettings = require(ReplicatedStorage.Shared.Range.RangeSettings)
local TargetMath = require(ReplicatedStorage.Shared.Range.TargetMath)
local AudioEngine = require(script.Parent.Parent.Audio.AudioEngine)
local WeaponEvents = require(script.Parent.Parent.Gunplay.WeaponEvents)

local CARRIAGE_TAG = "DriftlineRangeCarriage"
local TARGET_TAG = "DriftlineRangeTarget"
local TUNING = RangeConfig.Targets

local RangeTargets = {}

type Carriage = { model: Model, origin: CFrame, seed: number }

local carriages: { [Model]: Carriage } = {}
local flashTokens: { [BasePart]: number } = {}
local gunplayRef: any = nil
local started = false

local function sharedMode(): string
	local folder = ReplicatedStorage:FindFirstChild("DriftlineRange")
	local value = folder and folder:GetAttribute(RangeSettings.sharedAttribute("TargetSpeed"))
	if type(value) == "string" then
		return value
	end
	return "Slow"
end

local function markersOn(): boolean
	local value = Players.LocalPlayer:GetAttribute(RangeSettings.personalAttribute("HitMarkers"))
	return value ~= "Off"
end

local function addCarriage(model: Instance)
	if not model:IsA("Model") or carriages[model] then
		return
	end
	carriages[model] = {
		model = model,
		origin = model:GetPivot(),
		seed = (model:GetAttribute("CarriageSeed") :: number?) or 1,
	}
end

local function step()
	local character = Players.LocalPlayer.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	if not root or not root:IsA("BasePart") then
		return
	end
	local mode = sharedMode()
	local t = Workspace:GetServerTimeNow()
	local limit = TUNING.ActiveDistance
	for model, carriage in carriages do
		if not model.Parent then
			carriages[model] = nil
		elseif (carriage.origin.Position - root.Position).Magnitude <= limit then
			local x = TargetMath.carriageX(carriage.seed, t, mode, TUNING)
			model:PivotTo(CFrame.new(x, 0, 0) * carriage.origin)
		end
	end
end

-- Floating number: the HUD's own function when it is reachable, else the same look.
local function showNumber(part: BasePart, position: Vector3, amount: number, head: boolean)
	local color = if head then TUNING.HeadColor else Color3.fromRGB(240, 240, 240)
	local hud = gunplayRef and gunplayRef._hud
	if hud and hud._damageNumber then
		hud:_damageNumber(part, position, amount, color, head)
		return
	end
	local anchor = Instance.new("Part")
	anchor.Name = "RangeDamageNumber"
	anchor.Anchored = true
	anchor.CanCollide = false
	anchor.CanQuery = false
	anchor.CanTouch = false
	anchor.Transparency = 1
	anchor.Size = Vector3.one * 0.1
	anchor.CFrame = CFrame.new(position + Vector3.new(0, 1.2, 0))
	anchor.Parent = Workspace
	local gui = Instance.new("BillboardGui")
	gui.Size = if head then UDim2.fromOffset(110, 40) else UDim2.fromOffset(90, 34)
	gui.AlwaysOnTop = true
	gui.LightInfluence = 0
	gui.Adornee = anchor
	gui.Parent = anchor
	local label = Instance.new("TextLabel")
	label.BackgroundTransparency = 1
	label.Size = UDim2.fromScale(1, 1)
	label.Font = Enum.Font.GothamBold
	label.TextScaled = true
	label.TextColor3 = color
	label.TextStrokeTransparency = 0.2
	label.Text = tostring(math.floor(amount + 0.5))
	label.Parent = gui
	task.delay(0.7, function()
		anchor:Destroy()
	end)
end

local function flash(part: BasePart, head: boolean)
	local base = part:GetAttribute("BaseColor")
	local original: Color3 = if typeof(base) == "Color3" then base else part.Color
	local token = (flashTokens[part] or 0) + 1
	flashTokens[part] = token
	part.Color = if head then TUNING.HeadColor else TUNING.BodyColor
	task.delay(TUNING.FlashSeconds, function()
		if flashTokens[part] == token and part.Parent then
			part.Color = original
		end
	end)
end

local function onHit(data: any)
	if type(data) ~= "table" or not markersOn() then
		return
	end
	local part = data.part
	if typeof(part) ~= "Instance" or not part:IsA("BasePart") then
		return
	end
	local head = data.zone == "Head"
	flash(part, head)
	if data.weapon then
		local damage, headshot = TargetMath.damage(data.weapon, data.zone, data.distance)
		showNumber(part, data.position, damage, headshot)
	end
	-- No dedicated steel-impact cue exists yet; the shield ping is the closest bright "tink".
	AudioEngine.play("Hit.Shield")
end

function RangeTargets.start(gunplay: any)
	if started then
		return
	end
	started = true
	gunplayRef = gunplay
	for _, instance in CollectionService:GetTagged(CARRIAGE_TAG) do
		addCarriage(instance)
	end
	CollectionService:GetInstanceAddedSignal(CARRIAGE_TAG):Connect(addCarriage)
	RunService.RenderStepped:Connect(step)
	WeaponEvents.connect("RangeTargetHit", onHit)
end

RangeTargets.TargetTag = TARGET_TAG

return RangeTargets
