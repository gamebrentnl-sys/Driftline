--[[
	Stage

	The presentation director: owns the camera and the 3D scene while a menu
	screen is up, and gives both back cleanly when gameplay needs them.

	Public API (also used by the HUD/UI thread's character select and loadout):
	  Stage.show("Hangar")                      main menu shot, hero on the platform
	  Stage.show("Legend", { legendId = id })   legend select framing + intro
	  Stage.show("Weapon", { weaponId = id })   weapon inspect on the plinth
	  Stage.show("Lineup", { players = {...}, pose = "Victory" | "Defeat" })
	  Stage.show("Lobby", { panelOpen = false })  main lobby: you centre, lobby squadmates left/right
	  Stage.hide()                              everything back to gameplay
	  Stage.isActive(), Stage.current, Stage.Changed (fires the new name or nil)
	  Stage.weaponPreview()                     the WeaponPreview (rotate/zoom/focus)
	  Stage.heroPreview()                       the HeroPreview on the platform

	Camera safety:
	  - On the first show it saves CameraType, CameraSubject, FieldOfView and the
	    mouse icon state, and restores them on hide. If another system (the drop
	    ship's orbit camera) has claimed the camera meanwhile, it leaves the
	    camera alone and only cleans up its own things.
	  - It writes the camera at the very end of each frame (RenderPriority.Last
	    + 50) so movement camera effects and recoil can't leak into menu shots.
	  - While active, PresentationGate.active is true (gunplay hides its
	    viewmodel and ignores the trigger), the local character is anchored in
	    place so menu keys don't walk it around, and gameplay keys are sunk.
	  - Every model, light change, effect, connection and render binding it makes
	    is removed in hide().

	Framing is computed from the screen's aspect ratio every frame, so the hero
	sits in the same place on 16:9, 21:9, 4:3 and phone screens (on portrait
	or narrow screens it moves to the centre and the camera backs off to fit).
]]

local ContextActionService = game:GetService("ContextActionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")

local GraphicsQuality = require(ReplicatedStorage.Shared.Graphics.GraphicsQuality)
local HangarLayout = require(ReplicatedStorage.Shared.Frontend.HangarLayout)
local LegendPresentation = require(ReplicatedStorage.Shared.Frontend.LegendPresentation)
local PresentationGate = require(ReplicatedStorage.Shared.Frontend.PresentationGate)
local MatchShared = require(ReplicatedStorage.Shared.Match.MatchShared)
local FrontendSettings = require(script.Parent.FrontendSettings)
local HeroPreview = require(script.Parent.HeroPreview)
local LineupMath = require(ReplicatedStorage.Shared.Lobby.LineupMath)
local LobbyConfig = require(ReplicatedStorage.Shared.Lobby.LobbyConfig)
local CoastStage = require(script.Parent.CoastStage)
local LobbyLineup = require(script.Parent.LobbyLineup)
local MenuScene = require(script.Parent.MenuScene)
local WeaponPreview = require(script.Parent.WeaponPreview)
local OrbitCamera = require(script.Parent.Parent.Match.OrbitCamera)

local player = Players.LocalPlayer

local RENDER_NAME = "DriftlinePresentationCamera"
local SINK_ACTION = "DriftlinePresentationSink"
local SMOOTH_RATE = 3.2 -- per second; how quickly the camera settles on a new shot
local FLYTHROUGH_TIME = 2.6

local SUNK_KEYS = {
	Enum.KeyCode.Q,
	Enum.KeyCode.Z,
	Enum.KeyCode.E,
	Enum.KeyCode.R,
	Enum.KeyCode.B,
	Enum.KeyCode.G,
	Enum.KeyCode.H,
	Enum.KeyCode.X,
	Enum.KeyCode.C,
	Enum.KeyCode.LeftControl,
	Enum.KeyCode.LeftShift,
	Enum.KeyCode.Space,
	Enum.KeyCode.One,
	Enum.KeyCode.Two,
	Enum.KeyCode.Three,
	Enum.KeyCode.ButtonL1,
	Enum.KeyCode.ButtonR1,
	Enum.KeyCode.ButtonL3,
	Enum.KeyCode.ButtonR3,
}

type Shot = {
	focus: Vector3, -- world point the shot is about
	height: number, -- studs that should fill the frame vertically
	width: number, -- studs that must fit horizontally
	screenX: number, -- where the focus sits horizontally (0..1)
	yaw: number, -- degrees around the focus (0 = straight from the camera side)
	pitch: number, -- degrees above the focus
	fov: number,
	drift: number, -- 0..1 amount of slow idle camera motion
	dof: number?, -- in-focus radius (studs), nil = no depth of field
}

local Stage = {}
local changed = Instance.new("BindableEvent")
Stage.Changed = changed.Event
Stage.current = nil :: string?

local active = false
local saved: { [string]: any }? = nil
local scene: Folder? = nil
local hero: any = nil
local weapon: any = nil
local lineup: { any } = {}
local lobby: any = nil -- LobbyLineup while the "Lobby" shot is up
local lobbyPanelOpen = false
local lobbyTimer = 0
local shot: Shot? = nil
local camPos: Vector3? = nil
local camLook: Vector3? = nil
local camFov = 40
local clock = 0
local flyUntil = 0
local dof: DepthOfFieldEffect? = nil
local inputGui: ScreenGui? = nil
local connections: { RBXScriptConnection } = {}
local anchoredRoot: BasePart? = nil
local dragging = false
local stick = Vector2.zero
local triggers = { L = 0, R = 0 }
local selectedLegend: string? = nil
local base: string? = nil -- the shot hide() returns to while the main menu is open

-- ─── Helpers ────────────────────────────────────────────────────────────────

local function hangarReady(): boolean
	return Workspace:FindFirstChild(HangarLayout.FolderName) ~= nil
end

local function legendOf(who: Player): string?
	local id = who:GetAttribute("Legend")
	return if type(id) == "string" then id else nil
end

local function lowTier(): boolean
	return player:GetAttribute(GraphicsQuality.Attribute) == "Low"
end

local function anchorCharacter(on: boolean)
	if on then
		local character = player.Character
		local root = character and character:FindFirstChild("HumanoidRootPart")
		if root and root:IsA("BasePart") and not root.Anchored then
			root.AssemblyLinearVelocity = Vector3.zero
			root.Anchored = true
			anchoredRoot = root
		end
	elseif anchoredRoot then
		if anchoredRoot.Parent then
			anchoredRoot.Anchored = false
		end
		anchoredRoot = nil
	end
end

local function sink()
	return Enum.ContextActionResult.Sink
end

-- ─── Shots ──────────────────────────────────────────────────────────────────

local function heroShot(legendId: string?, close: boolean): Shot
	local look = LegendPresentation.get(legendId)
	local cam = look.camera
	local focus = HangarLayout.world(HangarLayout.Points.Hero + Vector3.new(0, cam.height / 2 - 0.2, 0))
	if close then
		return {
			focus = focus,
			height = cam.height,
			width = 4,
			screenX = cam.screenX,
			yaw = cam.yaw,
			pitch = cam.pitch,
			fov = 34,
			drift = 0.6,
			dof = 5,
		}
	end
	return {
		focus = focus + Vector3.new(0, 0.6, 0),
		height = cam.height * 1.7,
		width = 7,
		screenX = 0.66,
		yaw = 18,
		pitch = 7,
		fov = 42,
		drift = 1,
		dof = 7,
	}
end

local function weaponShot(): Shot
	local preview = weapon
	local focus = if preview then preview:focusPoint() else HangarLayout.world(HangarLayout.Points.Weapon)
	local length = if preview then preview.length else 3
	local zoom = if preview then preview.zoom else 1
	return {
		focus = focus,
		height = length * 0.95 * zoom,
		width = length * 1.9 * zoom,
		screenX = 0.41, -- between the weapon list and the detail panel
		yaw = 0,
		pitch = 10,
		fov = 30,
		drift = 0.3,
		dof = math.max(length * zoom, 1.5),
	}
end

-- The main lobby: your rig fills 72-76 % of the screen height, the sides sit a little behind.
local function lobbyShot(): Shot
	local cfg = LobbyConfig.Lineup
	local share = (cfg.CentreHeightShare[1] + cfg.CentreHeightShare[2]) / 2
	local rigHeight = if lobby then lobby:centreHeight() else 5.5
	local fit = LineupMath.fit(rigHeight, share, 0.88)
	local centre = HangarLayout.Points.LobbySlots.Centre
	return {
		focus = HangarLayout.world(Vector3.new(0, fit.focusY, centre.Z)),
		height = fit.height,
		width = (cfg.SideOut + 1.8) * 2,
		screenX = if lobbyPanelOpen then cfg.ScreenXPanelOpen else 0.5,
		yaw = 0,
		pitch = cfg.Pitch,
		fov = cfg.Fov,
		drift = 0.17,
		dof = 6,
	}
end

local function lineupShot(count: number): Shot
	return {
		focus = HangarLayout.world(Vector3.new(0, 3.3, 0.4)),
		height = 8.5,
		width = if count > 1 then 13 else 6,
		screenX = 0.5,
		yaw = 0,
		pitch = 6,
		fov = 40,
		drift = 0.5,
		dof = 9,
	}
end

-- Where the camera should be for a shot on the current screen.
local function solve(s: Shot, t: number): (Vector3, Vector3)
	local camera = Workspace.CurrentCamera
	local viewport = if camera then camera.ViewportSize else Vector2.new(1920, 1080)
	local aspect = math.max(viewport.X, 1) / math.max(viewport.Y, 1)
	local tanV = math.tan(math.rad(s.fov) / 2)
	local tanH = tanV * aspect
	-- Narrow screens: centre the subject; wide screens: keep the composition.
	local wide = math.clamp((aspect - 1.0) / 0.6, 0, 1)
	local screenX = 0.5 + (s.screenX - 0.5) * wide
	-- Distance that fits the height, and the width with room for the offset.
	local usableH = tanH * (1 - math.abs(screenX - 0.5) * 2) + 0.0001
	local distance = math.max(s.height / 2 / tanV, s.width / 2 / usableH) * 1.08

	local drift = s.drift
	if FrontendSettings.reducedMotion() then
		drift = 0
	end
	local yaw = math.rad(s.yaw + math.sin(t * 0.11) * 3 * drift)
	local pitch = math.rad(s.pitch + math.sin(t * 0.07) * 1.2 * drift)
	local hangar = HangarLayout.Origin
	local back = hangar:VectorToWorldSpace(
		(CFrame.Angles(0, yaw, 0) * CFrame.Angles(-pitch, 0, 0)).LookVector * -distance
	)
	local position = s.focus + back
	-- Slide sideways so the focus lands at screenX.
	local frame = CFrame.lookAt(position, s.focus)
	local shift = frame.RightVector * (-(screenX - 0.5) * 2 * distance * tanH)
	return position + shift, s.focus + shift
end

-- ─── Lifecycle ──────────────────────────────────────────────────────────────

local function ensureScene()
	if scene and scene.Parent then
		return
	end
	local folder = Instance.new("Folder")
	folder.Name = "DriftlinePresentation"
	folder.Parent = Workspace
	scene = folder
end

local function ensureHero()
	ensureScene()
	if hero then
		return
	end
	local feet = HangarLayout.worldCFrame(CFrame.new(HangarLayout.Points.Hero))
	hero = HeroPreview.new(scene :: Folder, feet, selectedLegend, player)
end

local function clearLineup()
	for _, preview in lineup do
		preview:destroy()
	end
	lineup = {}
end

local function clearLobby()
	if lobby then
		lobby:destroy()
		lobby = nil
		MenuScene.setLobbyLook(false)
	end
end

local function clearWeapon()
	if weapon then
		weapon:destroy()
		weapon = nil
	end
end

local function updateDof(s: Shot?)
	local wants = s ~= nil and s.dof ~= nil and not FrontendSettings.reducedCinematics() and not lowTier()
	if not wants then
		if dof then
			dof:Destroy()
			dof = nil
		end
		return
	end
	local camera = Workspace.CurrentCamera
	if not dof and camera then
		local effect = Instance.new("DepthOfFieldEffect")
		effect.Name = "DriftlinePresentationDOF"
		effect.FarIntensity = 0.32
		effect.NearIntensity = 0.15
		effect.Parent = camera
		dof = effect
	end
	if dof then
		-- The lobby softens the window wall less than the single-hero shots do.
		dof.FarIntensity = if Stage.current == "Lobby" then 0.15 else 0.32
	end
end

local function onRender(dt: number)
	local camera = Workspace.CurrentCamera
	if not camera or not shot then
		return
	end
	clock += dt
	if Stage.current == "Weapon" then
		shot = weaponShot()
	elseif Stage.current == "Lobby" and lobby then
		lobbyTimer -= dt
		if lobbyTimer <= 0 then
			lobbyTimer = 0.25
			lobby:update()
		end
		shot = lobbyShot()
	end
	local s = shot :: Shot
	local wantPos, wantLook = solve(s, clock)
	if not camPos or not camLook then
		camPos, camLook = wantPos, wantLook
	end
	local rate = if FrontendSettings.reducedMotion() then 30 else SMOOTH_RATE
	if clock < flyUntil then
		rate = 1.6 -- the opening flythrough eases in slowly
	end
	local alpha = 1 - math.exp(-rate * dt)
	camPos = (camPos :: Vector3):Lerp(wantPos, alpha)
	camLook = (camLook :: Vector3):Lerp(wantLook, alpha)
	camFov += (s.fov - camFov) * alpha
	camera.CameraType = Enum.CameraType.Scriptable
	camera.FieldOfView = camFov
	local offset = if Stage.current == "Lobby" then CoastStage.offset else Vector3.zero
	camera.CFrame = CFrame.lookAt(camPos :: Vector3, camLook :: Vector3) + offset
	camera.Focus = CFrame.new(s.focus) + offset
	if dof then
		dof.FocusDistance = ((camPos :: Vector3) - s.focus).Magnitude
		dof.InFocusRadius = s.dof or 6
	end

	-- Gamepad: right stick turns the weapon, triggers zoom.
	if Stage.current == "Weapon" and weapon then
		if stick.Magnitude > 0 then
			weapon:rotate(stick.X * 2.4 * dt, -stick.Y * 1.2 * dt)
		end
		local zoom = triggers.L - triggers.R
		if math.abs(zoom) > 0.1 then
			weapon:addZoom(-zoom * 0.8 * dt)
		end
	end

	if hero then
		hero:step(dt)
	end
	for _, preview in lineup do
		preview:step(dt)
	end
	if lobby then
		lobby:step(dt)
	end
	if weapon then
		weapon:step(dt)
	end
	MenuScene.step(dt)
end

local function makeInputLayer()
	local gui = Instance.new("ScreenGui")
	gui.Name = "DriftlineStageInput"
	gui.DisplayOrder = -10 -- under every menu
	gui.IgnoreGuiInset = true
	gui.ResetOnSpawn = false
	local catcher = Instance.new("TextButton")
	catcher.Name = "Catcher"
	catcher.Text = ""
	catcher.AutoButtonColor = false
	catcher.BackgroundTransparency = 1
	catcher.Size = UDim2.fromScale(1, 1)
	catcher.Modal = true -- frees the mouse in first person while the menu is up
	catcher.Selectable = false
	catcher.Parent = gui

	-- Drag to turn the weapon (mouse or touch), wheel to zoom.
	catcher.InputBegan:Connect(function(input)
		local kind = input.UserInputType
		if kind == Enum.UserInputType.MouseButton1 or kind == Enum.UserInputType.Touch then
			dragging = true
		end
	end)
	catcher.InputEnded:Connect(function(input)
		local kind = input.UserInputType
		if kind == Enum.UserInputType.MouseButton1 or kind == Enum.UserInputType.Touch then
			dragging = false
		end
	end)
	catcher.InputChanged:Connect(function(input)
		if Stage.current ~= "Weapon" or not weapon then
			return
		end
		if input.UserInputType == Enum.UserInputType.MouseWheel then
			weapon:addZoom(-input.Position.Z * 0.08)
		elseif
			dragging
			and (
				input.UserInputType == Enum.UserInputType.MouseMovement
				or input.UserInputType == Enum.UserInputType.Touch
			)
		then
			weapon:rotate(input.Delta.X * 0.012, -input.Delta.Y * 0.006)
		end
	end)
	gui.Parent = player:WaitForChild("PlayerGui")
	inputGui = gui

	table.insert(
		connections,
		UserInputService.InputChanged:Connect(function(input)
			if input.KeyCode == Enum.KeyCode.Thumbstick2 then
				local p = Vector2.new(input.Position.X, input.Position.Y)
				stick = if p.Magnitude > 0.15 then p else Vector2.zero
			elseif input.KeyCode == Enum.KeyCode.ButtonL2 then
				triggers.L = input.Position.Z
			elseif input.KeyCode == Enum.KeyCode.ButtonR2 then
				triggers.R = input.Position.Z
			end
		end)
	)
	-- Pinch to zoom on touch screens.
	table.insert(
		connections,
		UserInputService.TouchPinch:Connect(function(_, scale, _, state)
			if Stage.current == "Weapon" and weapon and state == Enum.UserInputState.Change then
				weapon:addZoom((1 - scale) * 0.05)
			end
		end)
	)
end

local function activate()
	if active then
		return
	end
	active = true
	local camera = Workspace.CurrentCamera
	saved = {
		cameraType = camera.CameraType,
		subject = camera.CameraSubject,
		fov = camera.FieldOfView,
		mouseIcon = UserInputService.MouseIconEnabled,
	}
	camPos, camLook = nil, nil
	camFov = camera.FieldOfView
	clock = 0
	PresentationGate.set(true)
	anchorCharacter(true)
	ContextActionService:BindActionAtPriority(SINK_ACTION, sink, false, 3000, table.unpack(SUNK_KEYS))
	UserInputService.MouseIconEnabled = true
	pcall(function()
		player:RequestStreamAroundAsync(HangarLayout.Origin.Position)
	end)
	makeInputLayer()
	MenuScene.setActive(true)
	RunService:BindToRenderStep(RENDER_NAME, Enum.RenderPriority.Last.Value + 50, onRender)
	table.insert(
		connections,
		player.CharacterAdded:Connect(function()
			-- A respawn while the menu is up: keep the new character parked too.
			task.defer(function()
				if active then
					anchorCharacter(false)
					anchorCharacter(true)
				end
			end)
		end)
	)
end

local function deactivate()
	if not active then
		return
	end
	active = false
	RunService:UnbindFromRenderStep(RENDER_NAME)
	ContextActionService:UnbindAction(SINK_ACTION)
	for _, connection in connections do
		connection:Disconnect()
	end
	connections = {}
	if inputGui then
		inputGui:Destroy()
		inputGui = nil
	end
	dragging = false
	stick = Vector2.zero
	triggers.L, triggers.R = 0, 0
	MenuScene.setActive(false)
	updateDof(nil)
	if hero then
		hero:destroy()
		hero = nil
	end
	clearWeapon()
	clearLineup()
	clearLobby()
	if scene then
		scene:Destroy()
		scene = nil
	end
	anchorCharacter(false)

	local camera = Workspace.CurrentCamera
	local s = saved or {}
	saved = nil
	UserInputService.MouseIconEnabled = if s.mouseIcon ~= nil then s.mouseIcon else true
	if camera and not OrbitCamera.isActive() then
		-- Back to the gameplay camera, following the current character.
		local restoreType = s.cameraType
		if restoreType == nil or restoreType == Enum.CameraType.Scriptable then
			restoreType = Enum.CameraType.Custom
		end
		camera.CameraType = restoreType
		local character = player.Character
		local humanoid = character and character:FindFirstChildOfClass("Humanoid")
		camera.CameraSubject = humanoid or s.subject
		camera.FieldOfView = s.fov or 70
	end
	PresentationGate.set(false)
end

-- ─── Public ─────────────────────────────────────────────────────────────────

function Stage.isActive(): boolean
	return active
end

function Stage.isReady(): boolean
	return hangarReady()
end

function Stage.heroPreview()
	return hero or (if lobby then lobby:centre() else nil)
end

-- The lobby lineup's slots for the name plates (empty list when the Lobby shot is not up).
function Stage.lobbySlots(): { any }
	return if lobby then lobby:slots() else {}
end

-- The lobby side panel opens or closes: the lineup slides over (spec 11, 6.4).
function Stage.setLobbyPanelOpen(open: boolean)
	lobbyPanelOpen = open
end

function Stage.weaponPreview()
	return weapon
end

function Stage.selectedLegend(): string?
	return selectedLegend or legendOf(player)
end

-- Plays the opening move into the hangar (skipped with reduced cinematics).
function Stage.flythrough()
	if not active or FrontendSettings.reducedCinematics() or FrontendSettings.reducedMotion() then
		return
	end
	if Stage.current == "Lobby" then
		camPos = HangarLayout.world(Vector3.new(1.6, 4.7, 18))
		camLook = HangarLayout.world(Vector3.new(0, 3, 1))
		camFov = 37
		flyUntil = clock + FLYTHROUGH_TIME
		return
	end
	camPos = HangarLayout.world(Vector3.new(26, 24, HangarLayout.Back + 10))
	camLook = HangarLayout.world(Vector3.new(0, 2, 0))
	camFov = 55
	flyUntil = clock + FLYTHROUGH_TIME
end

-- True while the local player is alive in a running match: the stage must
-- never take the camera away from someone who is playing.
local function inLiveMatch(): boolean
	if OrbitCamera.isActive() then
		return true
	end
	local match = ReplicatedStorage:FindFirstChild(MatchShared.FOLDER_NAME)
	local state = match and match:GetAttribute("State")
	local live = state == MatchShared.States.Dropping or state == MatchShared.States.Playing
	return live and player:GetAttribute(MatchShared.PlayerAttributes.MatchAlive) == true
end
Stage.inLiveMatch = inLiveMatch

-- While a base shot is set (the main menu is open), hide() goes back to it
-- instead of returning the camera to gameplay. The main menu sets and clears it.
function Stage.setBase(name: string?)
	base = name
end

function Stage.show(name: string, args: { [string]: any }?)
	if not hangarReady() then
		warn("[Driftline] Stage.show called before the hangar exists")
		return
	end
	if name ~= "Lineup" and inLiveMatch() then
		return
	end
	args = args or {}
	activate()
	local previous = Stage.current
	if (previous == "Lobby") ~= (name == "Lobby") then
		camPos, camLook = nil, nil
		flyUntil = 0
	end
	Stage.current = name

	if name ~= "Weapon" then
		clearWeapon()
	end
	if name ~= "Lineup" then
		clearLineup()
	end
	if name ~= "Lobby" then
		clearLobby()
	end

	if name == "Hangar" or name == "Legend" then
		local legendId = (args :: any).legendId or selectedLegend or legendOf(player)
		local changedLegend = legendId ~= selectedLegend or not hero
		selectedLegend = legendId
		ensureHero()
		if changedLegend or (name == "Legend" and previous ~= "Legend") then
			hero:setLegend(legendId, name == "Legend")
		end
		MenuScene.setLegendLook(legendId)
		shot = heroShot(legendId, name == "Legend")
	elseif name == "Lobby" then
		ensureScene()
		if hero then
			hero:destroy()
			hero = nil
		end
		lobbyPanelOpen = (args :: any).panelOpen == true
		if not lobby then
			MenuScene.setLobbyLook(true)
			lobby = LobbyLineup.new(scene :: Folder)
			lobbyTimer = 0
		end
		lobby:update()
		MenuScene.setLegendLook(selectedLegend or legendOf(player))
		shot = lobbyShot()
	elseif name == "Weapon" then
		ensureScene()
		local weaponId = (args :: any).weaponId
		if not weapon then
			weapon = WeaponPreview.new(
				scene :: Folder,
				HangarLayout.worldCFrame(CFrame.new(HangarLayout.Points.Weapon))
			)
		end
		if weaponId and weaponId ~= weapon.weaponId then
			weapon:setWeapon(weaponId)
			weapon:resetView()
		end
		shot = weaponShot()
	elseif name == "Lineup" then
		ensureScene()
		if hero then
			hero:destroy()
			hero = nil
		end
		clearLineup()
		local players = (args :: any).players or { player }
		local pose = (args :: any).pose or "Victory"
		local slots = HangarLayout.Points.Lineup
		local order = if #players == 1 then { 2 } elseif #players == 2 then { 1, 3 } else { 2, 1, 3 }
		for i, who in players do
			local slot = slots[order[i] or i]
			if slot then
				local feet =
					HangarLayout.worldCFrame(CFrame.new(slot) * CFrame.Angles(0, math.rad(-slot.X * 3), 0))
				local preview = HeroPreview.new(scene :: Folder, feet, legendOf(who), who)
				preview:setPose(if i == 1 then pose else (if pose == "Victory" then "Braced" else pose))
				table.insert(lineup, preview)
			end
		end
		MenuScene.setLegendLook(legendOf(players[1] or player))
		shot = lineupShot(#players)
	else
		shot = heroShot(selectedLegend, false)
	end
	updateDof(shot)
	changed:Fire(name)
end

function Stage.hide()
	if not active then
		return
	end
	if base then
		Stage.show(base)
		return
	end
	Stage.current = nil
	shot = nil
	deactivate()
	changed:Fire(nil)
end

-- Leaves every shot and gives the camera back, even with a base set (used
-- when gameplay needs the camera: a match starting, the menu closing).
function Stage.release()
	base = nil
	Stage.hide()
end

-- Settings can change while a shot is up.
FrontendSettings.Changed:Connect(function()
	if active then
		updateDof(shot)
	end
end)

return Stage
