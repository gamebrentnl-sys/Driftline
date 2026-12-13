--[[
	OrbitCamera

	A third-person camera that orbits a point with the mouse (or right stick).
	Used while riding the drop ship and while skydiving. Whoever needs it calls
	claim(); when the last user releases it, the normal first-person camera
	comes back.
]]

local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")

local OrbitCamera = {}

local MOUSE_SENSITIVITY = 0.0035 -- radians per pixel
local STICK_SPEED = 3 -- radians per second at full tilt
local MIN_PITCH = math.rad(-85)
local MAX_PITCH = math.rad(60)

OrbitCamera.yaw = 0
OrbitCamera.pitch = math.rad(-15)

local claims: { [string]: boolean } = {}
local stick = Vector2.zero
local savedCameraType: Enum.CameraType? = nil

UserInputService.InputChanged:Connect(function(input)
	if input.KeyCode == Enum.KeyCode.Thumbstick2 then
		local position = Vector2.new(input.Position.X, input.Position.Y)
		stick = if position.Magnitude > 0.15 then position else Vector2.zero
	end
end)

local function anyClaim(): boolean
	return next(claims) ~= nil
end

function OrbitCamera.isActive(): boolean
	return anyClaim()
end

function OrbitCamera.claim(owner: string)
	local camera = Workspace.CurrentCamera
	if not anyClaim() and camera then
		-- Never "restore" to Scriptable: if a menu stage had the camera, go back to Custom.
		savedCameraType = if camera.CameraType == Enum.CameraType.Scriptable
			then Enum.CameraType.Custom
			else camera.CameraType
		local _, yaw = camera.CFrame:ToOrientation()
		OrbitCamera.yaw = yaw
	end
	claims[owner] = true
	if camera then
		camera.CameraType = Enum.CameraType.Scriptable
	end
end

function OrbitCamera.release(owner: string)
	if not claims[owner] then
		return
	end
	claims[owner] = nil
	local camera = Workspace.CurrentCamera
	if not anyClaim() and camera then
		camera.CameraType = savedCameraType or Enum.CameraType.Custom
		savedCameraType = nil
	end
end

-- Reads look input. Call once per frame from the active owner.
function OrbitCamera.updateLook(dt: number)
	UserInputService.MouseBehavior = Enum.MouseBehavior.LockCenter
	local delta = UserInputService:GetMouseDelta()
	OrbitCamera.yaw -= delta.X * MOUSE_SENSITIVITY + stick.X * STICK_SPEED * dt
	OrbitCamera.pitch -= delta.Y * MOUSE_SENSITIVITY - stick.Y * STICK_SPEED * dt
	OrbitCamera.pitch = math.clamp(OrbitCamera.pitch, MIN_PITCH, MAX_PITCH)
end

-- The look rotation (no position).
function OrbitCamera.rotation(): CFrame
	return CFrame.fromOrientation(OrbitCamera.pitch, OrbitCamera.yaw, 0)
end

-- Places the camera `distance` studs behind `focus`, raised by `height`.
function OrbitCamera.place(focus: Vector3, distance: number, height: number)
	local camera = Workspace.CurrentCamera
	if not camera then
		return
	end
	local rotation = OrbitCamera.rotation()
	local position = focus + Vector3.new(0, height, 0) - rotation.LookVector * distance
	camera.CFrame = CFrame.lookAt(position, position + rotation.LookVector)
	camera.Focus = CFrame.new(focus)
end

return OrbitCamera
