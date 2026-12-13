--[[
	RingClient

	Draws the ring from the server's phase attributes, every frame, on this client:
	  - the wall: a tall glowing cylinder made of thin panels (a single part can't be
	    wider than 2048 studs, and the first ring is wider than that)
	  - the next ring: a low white band on the ground while it is being previewed
	  - a tint on the screen while you stand outside the ring

	Also answers "where is the ring now" for the HUD and minimap.
]]

local Lighting = game:GetService("Lighting")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local RingMath = require(ReplicatedStorage.Shared.Match.RingMath)

local SEGMENTS = 96
local WALL_HEIGHT = 3000
local WALL_THICKNESS = 2
local MARKER_HEIGHT = 30
local WALL_COLOR = Color3.fromRGB(150, 70, 255)
local MARKER_COLOR = Color3.fromRGB(255, 255, 255)
local OUTSIDE_TINT = Color3.fromRGB(205, 170, 255)

local RingClient = {}
RingClient.__index = RingClient

local function makePanel(parent: Instance, color: Color3, transparency: number): Part
	local part = Instance.new("Part")
	part.Anchored = true
	part.CanCollide = false
	part.CanQuery = false
	part.CanTouch = false
	part.CastShadow = false
	part.Material = Enum.Material.ForceField
	part.Color = color
	part.Transparency = transparency
	part.Size = Vector3.new(1, 1, 1)
	part.Parent = parent
	return part
end

function RingClient.new(folder: Folder)
	local self = setmetatable({}, RingClient)
	self._folder = folder
	self._model = Instance.new("Folder")
	self._model.Name = "DriftlineRingView"
	self._wall = {} :: { Part }
	self._marker = {} :: { Part }
	for _ = 1, SEGMENTS do
		table.insert(self._wall, makePanel(self._model, WALL_COLOR, 0.15))
		local marker = makePanel(self._model, MARKER_COLOR, 0.35)
		marker.Material = Enum.Material.Neon
		table.insert(self._marker, marker)
	end

	local tint = Instance.new("ColorCorrectionEffect")
	tint.Name = "DriftlineRingTint"
	tint.Enabled = false
	tint.TintColor = OUTSIDE_TINT
	tint.Saturation = -0.3
	tint.Parent = Lighting
	self._tint = tint

	self.current = nil :: RingMath.Circle?
	self.next = nil :: RingMath.Circle?
	self.outside = false
	return self
end

function RingClient:start()
	RunService.RenderStepped:Connect(function()
		self:_step()
	end)
end

-- Reads the phase attributes and works out the current and next circle.
function RingClient:_read(now: number): (RingMath.Circle?, RingMath.Circle?)
	local folder = self._folder
	if folder:GetAttribute("RingActive") ~= true then
		return nil, nil
	end
	local phase = folder:GetAttribute("RingPhase")
	local from: RingMath.Circle = {
		center = Vector2.new(folder:GetAttribute("RingFromX") or 0, folder:GetAttribute("RingFromZ") or 0),
		radius = folder:GetAttribute("RingFromRadius") or 0,
	}
	local to: RingMath.Circle = {
		center = Vector2.new(folder:GetAttribute("RingToX") or 0, folder:GetAttribute("RingToZ") or 0),
		radius = folder:GetAttribute("RingToRadius") or 0,
	}
	if phase == "Closing" then
		local start = folder:GetAttribute("RingPhaseStart") or now
		local finish = folder:GetAttribute("RingPhaseEnd") or now
		local alpha = if finish > start then (now - start) / (finish - start) else 1
		return RingMath.lerpCircle(from, to, alpha), to
	elseif phase == "Preview" then
		return from, to
	end
	return from, nil
end

local function layoutCircle(panels: { Part }, circle: RingMath.Circle?, baseY: number, height: number)
	local parts, cframes = {}, {}
	if not circle or circle.radius < 0.5 then
		for _, panel in panels do
			panel.Transparency = 1
		end
		return
	end
	local count = #panels
	local width = 2 * math.pi * circle.radius / count * 1.02
	for index, panel in panels do
		local angle = (index - 0.5) / count * math.pi * 2
		local offset = Vector3.new(math.cos(angle), 0, math.sin(angle)) * circle.radius
		local position = Vector3.new(circle.center.X, baseY + height / 2, circle.center.Y) + offset
		local outward = Vector3.new(math.cos(angle), 0, math.sin(angle))
		panel.Size = Vector3.new(width, height, WALL_THICKNESS)
		table.insert(parts, panel)
		table.insert(cframes, CFrame.lookAt(position, position + outward))
	end
	Workspace:BulkMoveTo(parts, cframes, Enum.BulkMoveMode.FireCFrameChanged)
end

function RingClient:_step()
	local now = Workspace:GetServerTimeNow()
	local current, nextCircle = self:_read(now)
	self.current = current
	self.next = nextCircle

	if not current then
		self._model.Parent = nil
		self._tint.Enabled = false
		self.outside = false
		return
	end
	self._model.Parent = Workspace

	local mapCenter = self._folder:GetAttribute("MapCenter")
	local baseY = if typeof(mapCenter) == "Vector3" then mapCenter.Y else 0

	local changed = self._lastRadius ~= current.radius or self._lastCenter ~= current.center
	if changed then
		self._lastRadius = current.radius
		self._lastCenter = current.center
		for _, panel in self._wall do
			panel.Transparency = 0.15
		end
		layoutCircle(self._wall, current, baseY - 200, WALL_HEIGHT)
	end

	local nextChanged = self._lastNext ~= (nextCircle and nextCircle.radius)
	if nextChanged then
		self._lastNext = nextCircle and nextCircle.radius
		for _, panel in self._marker do
			panel.Transparency = 0.35
		end
		layoutCircle(self._marker, nextCircle, baseY, MARKER_HEIGHT)
	end

	local character = Players.LocalPlayer.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	local outside = false
	if root and root:IsA("BasePart") then
		outside = RingMath.isOutside(RingMath.flat(root.Position), current)
	end
	self.outside = outside
	self._tint.Enabled = outside
end

return RingClient
