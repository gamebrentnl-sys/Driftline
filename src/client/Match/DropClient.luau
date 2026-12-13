--[[
	DropClient

	The drop ship as you see it: builds a local ship model and flies it along the
	path the server published (so it moves smoothly), orbits the camera around it
	while you are aboard, and sends your launch requests.

	Controls while aboard:
	  Space / gamepad A   launch (the jumpmaster takes linked squadmates along;
	                      anyone else jumps alone and stops following)
	  H / gamepad Y       jumpmaster: hand the role to a squadmate
]]

local ContextActionService = game:GetService("ContextActionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local MatchShared = require(ReplicatedStorage.Shared.Match.MatchShared)
local OrbitCamera = require(script.Parent.OrbitCamera)

local CharacterAttributes = MatchShared.CharacterAttributes
local Requests = MatchShared.Requests

local RENDER_STEP_NAME = "DriftlineDropShip"
local CAMERA_DISTANCE = 140
local CAMERA_HEIGHT = 25
local ACTION_JUMP = "DriftlineShipJump"
local ACTION_HANDOFF = "DriftlineShipHandOff"
local ACTION_UNLINK = "DriftlineShipUnlink"

local DropClient = {}
DropClient.__index = DropClient

-- An original blocky cargo lifter: long hull, stub wings, four lift pods.
local function buildShipModel(): Model
	local model = Instance.new("Model")
	model.Name = "DriftlineShipView"
	local hullColor = Color3.fromRGB(58, 64, 76)
	local trimColor = Color3.fromRGB(255, 140, 60)

	local function part(name: string, size: Vector3, offset: CFrame, color: Color3, material: Enum.Material?)
		local p = Instance.new("Part")
		p.Name = name
		p.Size = size
		p.CFrame = offset
		p.Color = color
		p.Material = material or Enum.Material.Metal
		p.Anchored = true
		p.CanCollide = false
		p.CanQuery = false
		p.CanTouch = false
		p.Parent = model
		return p
	end

	local hull = part("Hull", Vector3.new(30, 18, 90), CFrame.new(), hullColor)
	part("Nose", Vector3.new(24, 12, 16), CFrame.new(0, 2, -50), hullColor)
	part("Tail", Vector3.new(4, 20, 18), CFrame.new(0, 16, 40), hullColor)
	part("Wings", Vector3.new(110, 3, 22), CFrame.new(0, 4, 0), hullColor)
	part("Stripe", Vector3.new(30.4, 2, 70), CFrame.new(0, -2, 0), trimColor, Enum.Material.Neon)
	for _, x in { -48, 48 } do
		for _, z in { -8, 8 } do
			part("LiftPod", Vector3.new(10, 8, 10), CFrame.new(x, 8, z), Color3.fromRGB(40, 44, 52))
			part("LiftGlow", Vector3.new(8, 1, 8), CFrame.new(x, 3.5, z), trimColor, Enum.Material.Neon)
		end
	end
	model.PrimaryPart = hull
	return model
end

function DropClient.new(folder: Folder, remote: RemoteEvent)
	local self = setmetatable({}, DropClient)
	self._folder = folder
	self._remote = remote
	self._player = Players.LocalPlayer
	self._ship = nil :: Model?
	self._aboard = false
	return self
end

function DropClient:shipCFrame(now: number): CFrame?
	local folder = self._folder
	local start = folder:GetAttribute("ShipStart")
	local finish = folder:GetAttribute("ShipEnd")
	local launch = folder:GetAttribute("ShipLaunchTime")
	local duration = folder:GetAttribute("ShipDuration")
	if typeof(start) ~= "Vector3" or typeof(finish) ~= "Vector3" or not launch or not duration then
		return nil
	end
	local alpha = math.clamp((now - launch) / duration, 0, 1)
	local position = start:Lerp(finish, alpha)
	return CFrame.lookAt(position, position + (finish - start))
end

function DropClient:isAboard(): boolean
	return self._aboard
end

function DropClient:start()
	RunService:BindToRenderStep(RENDER_STEP_NAME, Enum.RenderPriority.Camera.Value + 10, function(dt)
		self:_step(dt)
	end)
end

function DropClient:_bindActions()
	ContextActionService:BindActionAtPriority(ACTION_JUMP, function(_, state)
		if state == Enum.UserInputState.Begin then
			self._remote:FireServer(Requests.Jump)
		end
		return Enum.ContextActionResult.Sink
	end, false, 3000, Enum.KeyCode.Space, Enum.KeyCode.ButtonA)
	ContextActionService:BindActionAtPriority(ACTION_HANDOFF, function(_, state)
		if state == Enum.UserInputState.Begin then
			self._remote:FireServer(Requests.HandOff)
		end
		return Enum.ContextActionResult.Sink
	end, false, 3000, Enum.KeyCode.H, Enum.KeyCode.ButtonY)
	-- Stay aboard when the jumpmaster jumps: break formation now.
	ContextActionService:BindActionAtPriority(ACTION_UNLINK, function(_, state)
		if state == Enum.UserInputState.Begin then
			self._remote:FireServer(Requests.BreakOff)
		end
		return Enum.ContextActionResult.Sink
	end, false, 3000, Enum.KeyCode.X, Enum.KeyCode.ButtonX)
end

function DropClient:_unbindActions()
	ContextActionService:UnbindAction(ACTION_UNLINK)
	ContextActionService:UnbindAction(ACTION_JUMP)
	ContextActionService:UnbindAction(ACTION_HANDOFF)
end

function DropClient:_step(dt: number)
	local now = Workspace:GetServerTimeNow()
	local active = self._folder:GetAttribute("ShipActive") == true

	-- Ship model
	local ship = self._ship
	if active and not ship then
		ship = buildShipModel()
		ship.Parent = Workspace
		self._ship = ship
	elseif not active and ship then
		ship:Destroy()
		ship = nil
		self._ship = nil
	end
	local shipCFrame = if active then self:shipCFrame(now) else nil
	if ship and shipCFrame then
		ship:PivotTo(shipCFrame)
	end

	-- Am I aboard?
	local character = self._player.Character
	local aboard = active and character ~= nil and character:GetAttribute(CharacterAttributes.InShip) == true
	if aboard ~= self._aboard then
		self._aboard = aboard
		if aboard then
			OrbitCamera.claim("Ship")
			self:_bindActions()
		else
			OrbitCamera.release("Ship")
			self:_unbindActions()
		end
	end

	if aboard and shipCFrame then
		OrbitCamera.updateLook(dt)
		OrbitCamera.place(shipCFrame.Position, CAMERA_DISTANCE, CAMERA_HEIGHT)
	end
end

return DropClient
