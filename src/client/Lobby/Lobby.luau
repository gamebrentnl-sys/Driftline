--[[
	Lobby

	The main lobby's interface shell (spec 11, LB-C): tab bar, play panel, mode select and name
	plates over the Lobby shot. MainMenu owns one and shows its LEGENDS and ARSENAL pages when
	the matching tab is chosen; PLAY is this shell's own page.

	Everything the big button shows comes from attributes the server writes (LobbyService) and
	goes through LobbyView.derive; the buttons only send the four requests of spec 6.7.

	  local lobby = Lobby.new(gui, { onTab = fn(name), onChangeLegend = fn() })
	  lobby:setOpen(true)       -- shows it, binds the keys, starts updating
	  lobby:setTab("PLAY")
	  lobby:back()              -- true if it handled Back (closed mode select, cancelled queue)
]]

local ContextActionService = game:GetService("ContextActionService")
local GuiService = game:GetService("GuiService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")

local Brand = require(ReplicatedStorage.Shared.Brand.Brand)
local LobbyConfig = require(ReplicatedStorage.Shared.Lobby.LobbyConfig)
local LobbyLayout = require(ReplicatedStorage.Shared.Lobby.LobbyLayout)
local LobbyView = require(ReplicatedStorage.Shared.Lobby.LobbyView)
local MatchShared = require(ReplicatedStorage.Shared.Match.MatchShared)
local DeployFade = require(script.Parent.Parent.Frontend.DeployFade)
local FrontendSettings = require(script.Parent.Parent.Frontend.FrontendSettings)
local Stage = require(script.Parent.Parent.Frontend.Stage)
local UiKit = require(script.Parent.Parent.Frontend.UiKit)
local ChatLine = require(script.Parent.ChatLine)
local Masthead = require(script.Parent.Masthead)
local ModeSelect = require(script.Parent.ModeSelect)
local NamePlates = require(script.Parent.NamePlates)
local PlayPanel = require(script.Parent.PlayPanel)
local SquadPanel = require(script.Parent.SquadPanel)
local TabBar = require(script.Parent.TabBar)

local A = MatchShared.PlayerAttributes
local Requests = MatchShared.Requests
local Q = MatchShared.QueueAttributes

local player = Players.LocalPlayer
local KEY_ACTION = "DriftlineLobbyKeys"
local KEYS = LobbyConfig.Keys

local Lobby = {}
Lobby.__index = Lobby

function Lobby.new(
	gui: ScreenGui,
	handlers: { onTab: (string) -> (), onChangeLegend: () -> (), onEnterRange: () -> () }
)
	local self = setmetatable({}, Lobby)
	self._handlers = handlers
	self._gui = gui
	self._tab = "PLAY"
	self._open = false
	self._panelOpen = false
	self._last = nil :: SquadPanel.LastMatch?
	self._lastSize = Vector2.zero
	self._stateTimer = 0

	local root = Brand.frame(gui, "LobbyRoot", {
		BackgroundTransparency = 1,
		Visible = false,
	})
	self._root = root
	self._scale = FrontendSettings.bindScale(root)

	self._tabBar = TabBar.new(root, {
		onTab = function(name)
			UiKit.sound("Tab")
			self:_chooseTab(name)
		end,
		onSquad = function()
			UiKit.sound("Select")
			self:setPanelOpen(not self._panelOpen)
		end,
		onSettings = function()
			UiKit.sound("Select")
			local ok, menu = pcall(function()
				return require(script.Parent.Parent.Menu.Menu).get()
			end)
			if ok and menu then
				menu:open("Settings")
			end
		end,
	})
	self._masthead = Masthead.new(root)
	self._playPanel = PlayPanel.new(root, {
		onPress = function(kind)
			self:_press(kind)
		end,
		onMode = function()
			self:_openModes()
		end,
		onFill = function(on)
			self:_send(Requests.SetFill, on)
		end,
	})
	self._plates = NamePlates.new(root, {
		onChangeLegend = function()
			self:_chooseTab("LEGENDS")
		end,
		onInvite = function()
			-- The empty slot's "+ INVITE": show the squad panel with its invite list.
			self:setPanelOpen(true)
		end,
		onKick = function(userId)
			self:_send(Requests.Kick, userId)
		end,
	})
	self._squadPanel = SquadPanel.new(root, {
		onToggle = function()
			self:setPanelOpen(not self._panelOpen)
		end,
		onInvite = function(userId)
			self:_send(Requests.Invite, userId)
		end,
		onKick = function(userId)
			self:_send(Requests.Kick, userId)
		end,
		onLeave = function()
			self:_send(Requests.LeaveSquad, nil)
		end,
	})
	self._chat = ChatLine.new(root)
	self._modes = ModeSelect.new(root, {
		onPick = function(modeId)
			self:_send(Requests.SetMode, modeId)
		end,
	})
	-- Remember how the last match went (kept for the LAST MATCH card).
	local folder = ReplicatedStorage:WaitForChild(MatchShared.FOLDER_NAME)
	folder:GetAttributeChangedSignal("State"):Connect(function()
		if
			folder:GetAttribute("State") == MatchShared.States.Ending
			and (player:GetAttribute(A.SquadId) or 0) ~= 0
		then
			task.delay(1, function()
				local function stat(name: string): number
					local value = player:GetAttribute(name)
					return if type(value) == "number" then value else 0
				end
				local placement = stat(A.Placement)
				if placement > 0 then
					self._last = {
						placement = placement,
						squads = folder:GetAttribute("SquadsAtStart") or 0,
						kills = stat("StatKills"),
						damage = stat("StatDamage"),
						survived = stat("StatSurvived"),
					}
				end
			end)
		end
	end)
	return self
end

-- ─── Requests ───────────────────────────────────────────────────────────────

function Lobby:_send(request: string, arg: any)
	local folder = ReplicatedStorage:FindFirstChild(MatchShared.FOLDER_NAME)
	local remote = folder and folder:FindFirstChild(MatchShared.REMOTE_NAME)
	if remote and remote:IsA("RemoteEvent") then
		remote:FireServer(request, arg)
	end
end

function Lobby:_press(kind: string)
	if kind == "enter" then
		-- Proving Yard: the server moves the squad; fade, then the lobby closes behind it.
		UiKit.sound("MatchStart")
		self:_send(Requests.Queue, true)
		DeployFade.play("PROVING YARD", 0.8)
		task.delay(0.45, self._handlers.onEnterRange)
	elseif kind == "play" then
		UiKit.sound("Confirm")
		self:_send(Requests.Queue, true)
	elseif kind == "cancel" then
		UiKit.sound("Back")
		self:_send(Requests.Queue, false)
	elseif kind == "ready" then
		UiKit.sound("Confirm")
		self:_send(Requests.SetReady, true)
	elseif kind == "unready" then
		UiKit.sound("Back")
		self:_send(Requests.SetReady, false)
	end
end

-- Modes the mode select shows: enabled, and available right now.
function Lobby:_usableModes(): { any }
	local list = {}
	for _, mode in LobbyConfig.Modes do
		local needs = mode.requiresWorkspaceAttribute
		if mode.enabled and (not needs or Workspace:GetAttribute(needs) == true) then
			table.insert(list, mode)
		end
	end
	return list
end

function Lobby:_openModes()
	if self._tab ~= "PLAY" or player:GetAttribute(A.Queued) == true then
		return
	end
	local squadId = player:GetAttribute(A.LobbySquadId)
	if type(squadId) == "number" and squadId > 0 and player:GetAttribute(A.LobbySquadLeader) ~= true then
		return
	end
	local modes = self:_usableModes()
	if #modes < 2 then
		return -- one mode only: nothing to choose
	end
	UiKit.sound("Select")
	self._modes:open(modes, self:_modeId())
end

function Lobby:_modeId(): string
	local id = player:GetAttribute(A.LobbyMode)
	return if type(id) == "string" then id else LobbyConfig.DefaultMode
end

-- ─── Tabs and keys ──────────────────────────────────────────────────────────

function Lobby:_chooseTab(name: string)
	self._modes:close()
	self:setTab(name)
	self._handlers.onTab(name)
end

function Lobby:setTab(name: string)
	self._tab = name
	self._tabBar:setActive(name)
	local onPlay = name == "PLAY"
	if not onPlay then
		self._panelOpen = false
	end
	self._playPanel.frame.Visible = onPlay
	self._masthead.frame.Visible = onPlay and self._masthead._fits == true
	self._plates:setVisible(onPlay)
	self._squadPanel.frame.Visible = onPlay
	self._chat:setVisible(onPlay)
	self._lastSize = Vector2.zero -- the tab bar width depends on the panel, which only shows on PLAY
end

-- Opens or collapses the squad side panel; the lineup slides over with it.
function Lobby:setPanelOpen(open: boolean)
	if open and self._tab ~= "PLAY" then
		self:_chooseTab("PLAY")
	end
	self._panelOpen = open
	self._stateTimer = 0
end

-- The panel only takes space on the PLAY tab.
function Lobby:_effectivePanelOpen(): boolean
	return self._panelOpen and self._tab == "PLAY"
end

function Lobby:tab(): string
	return self._tab
end

function Lobby:_cycleTab(step: number)
	local order = TabBar.Tabs
	local index = table.find(order, self._tab) or 1
	self:_chooseTab(order[(index - 1 + step) % #order + 1])
end

function Lobby:_onKey(_, state: Enum.UserInputState, input: InputObject): Enum.ContextActionResult
	if state ~= Enum.UserInputState.Begin then
		return Enum.ContextActionResult.Pass
	end
	if UserInputService:GetFocusedTextBox() then
		return Enum.ContextActionResult.Pass
	end
	local key = input.KeyCode
	local pad = KEYS.Gamepad
	if self._modes:isOpen() then
		if key == KEYS.Mode or key == pad.Mode then
			self._modes:close()
		elseif key == pad.Play then
			return Enum.ContextActionResult.Pass
		end
		return Enum.ContextActionResult.Sink
	end
	if key == KEYS.TabPrev or key == pad.TabPrev then
		self:_cycleTab(-1)
	elseif key == KEYS.TabNext or key == pad.TabNext then
		self:_cycleTab(1)
	elseif key == Enum.KeyCode.One then
		self:_chooseTab("PLAY")
	elseif key == Enum.KeyCode.Two then
		self:_chooseTab("LEGENDS")
	elseif key == Enum.KeyCode.Three then
		self:_chooseTab("ARSENAL")
	elseif self._tab == "PLAY" then
		if table.find(KEYS.Chat, key) then
			self._chat:focus()
		elseif key == KEYS.Panel or key == pad.Panel then
			self:setPanelOpen(not self._panelOpen)
		elseif key == KEYS.Mode or key == pad.Mode then
			self:_openModes()
		elseif key == pad.Play or table.find(KEYS.Play, key) then
			if key == pad.Play and GuiService.SelectedObject then
				return Enum.ContextActionResult.Pass
			end
			if self._lastKind == "disabled" then
				return Enum.ContextActionResult.Sink
			end
			self._playPanel:flash()
			self:_press(self._lastKind or "play")
		else
			return Enum.ContextActionResult.Pass
		end
	else
		return Enum.ContextActionResult.Pass
	end
	return Enum.ContextActionResult.Sink
end

-- Back (Backspace / B): closes the mode select, else cancels a queue. True when handled.
function Lobby:back(): boolean
	if self._modes:isOpen() then
		self._modes:close()
		return true
	end
	if self:_effectivePanelOpen() then
		self:setPanelOpen(false)
		return true
	end
	if self._tab == "PLAY" and player:GetAttribute(A.Queued) == true then
		self:_press("cancel")
		return true
	end
	return false
end

-- ─── State ──────────────────────────────────────────────────────────────────

function Lobby:_view(): (any, boolean)
	local folder = ReplicatedStorage:FindFirstChild(MatchShared.FOLDER_NAME)
	local function number(name: string): number
		local value = folder and folder:GetAttribute(name)
		return if type(value) == "number" then value else 0
	end
	local mode = LobbyConfig.mode(self:_modeId()) or LobbyConfig.mode(LobbyConfig.DefaultMode)
	local squadId = player:GetAttribute(A.LobbySquadId)
	local inSquad = type(squadId) == "number" and squadId > 0
	local squadSize, squadReady = 1, 0
	if inSquad then
		squadSize = 0
		for _, other in Players:GetPlayers() do
			if other:GetAttribute(A.LobbySquadId) == squadId then
				squadSize += 1
				if other:GetAttribute(A.LobbyReady) == true then
					squadReady += 1
				end
			end
		end
	end
	local state = folder and folder:GetAttribute(Q.State)
	local fill = player:GetAttribute(A.FillSquad) ~= false
	local view = LobbyView.derive({
		queueState = if type(state) == "string" then state else "Idle",
		queued = player:GetAttribute(A.Queued) == true,
		ready = player:GetAttribute(A.LobbyReady) == true,
		isLeader = not inSquad or player:GetAttribute(A.LobbySquadLeader) == true,
		squadSize = squadSize,
		squadReady = squadReady,
		modeTitle = mode.title,
		modeSub = mode.sub,
		modeKind = mode.kind,
		queueCount = number(Q.Count),
		queueNeeded = number(Q.Needed),
		squadsLeft = number("SquadsLeft"),
		since = if type(player:GetAttribute(A.QueueSince)) == "number"
			then player:GetAttribute(A.QueueSince)
			else 0,
		startsAt = number(Q.StartsAt),
		lockAt = number(Q.LockAt),
		now = Workspace:GetServerTimeNow(),
		fill = fill,
	})
	if inSquad then
		self._tabBar:setSquadCount(squadSize, 3)
	else
		self._tabBar:setSquadCount(1, 3)
	end
	return view, fill
end

-- Cues: match start when the countdown begins, a tick for each of the last five seconds.
function Lobby:_sounds(view: any)
	local folder = ReplicatedStorage:FindFirstChild(MatchShared.FOLDER_NAME)
	local state = folder and folder:GetAttribute(Q.State)
	local starting = player:GetAttribute(A.Queued) == true and state == "Starting"
	if starting then
		if not self._wasStarting then
			UiKit.sound("MatchStart")
		end
		local startsAt = folder and folder:GetAttribute(Q.StartsAt) or 0
		local left = math.ceil(startsAt - Workspace:GetServerTimeNow())
		if left >= 1 and left <= 5 and left ~= self._lastTick then
			self._lastTick = left
			UiKit.sound("Countdown")
		end
	else
		self._lastTick = nil
	end
	self._wasStarting = starting
	local members = player:GetAttribute(A.LobbySquadId)
	if members ~= self._lastSquadId then
		if self._lastSquadId ~= nil then
			UiKit.sound("Notify")
		end
		self._lastSquadId = members
	end
	self._lastKind = view.buttonKind
end

function Lobby:_layout()
	local size = self._gui.AbsoluteSize
	local scale = self._scale.Scale
	local width, height = math.floor(size.X / scale), math.floor(size.Y / scale)
	local key = Vector2.new(width, height)
	local panelOpen = self:_effectivePanelOpen()
	if key == self._lastSize and self._laidOutPanel == panelOpen then
		return
	end
	self._lastSize = key
	self._laidOutPanel = panelOpen
	self._root.Size = UDim2.fromOffset(width, height)
	self._root.Position = UDim2.fromOffset(0, 0)
	-- The ScreenGui already starts below Roblox's top bar (CoreUISafeInsets); if it does not,
	-- keep clear of it anyway.
	local topbar = GuiService.TopbarInset
	local rootTop = self._gui.AbsolutePosition.Y
	local inset = if self._gui.ScreenInsets == Enum.ScreenInsets.CoreUISafeInsets
		then 0
		else math.max(topbar.Max.Y - rootTop, 0) / scale
	self._layout_ =
		LobbyLayout.solve(width, height, { top = 0, left = 0, right = 0, bottom = 0 }, inset, panelOpen)
	self._tabBar:layout(self._layout_)
	self._masthead:layout(self._layout_)
	self._masthead._fits = self._masthead.frame.Visible
	self._masthead.frame.Visible = self._tab == "PLAY" and self._masthead._fits
	self._playPanel:layout(self._layout_)
	self._squadPanel:layout(self._layout_.sidePanel, panelOpen)
	self._chat:layout(self._layout_.chat)
	self._modes:layout(width, height)
	Stage.setLobbyPanelOpen(panelOpen)
end

function Lobby:_step(dt: number)
	if not self._open then
		return
	end
	self:_layout()
	self._stateTimer -= dt
	if self._stateTimer <= 0 then
		self._stateTimer = 0.1
		local view, fill = self:_view()
		self._lastKind = view.buttonKind
		local canPick = not view.modeLocked and not view.spinner and #self:_usableModes() > 1
		if not canPick then
			self._modes:close()
		end
		self._playPanel:set(view, fill, canPick, self:_modeId())
		self:_sounds(view)
		if self._tab == "PLAY" then
			self._squadPanel:refresh(view.cardSub, self._last)
		end
	end
	self._playPanel:step(dt)
	if self._tab == "PLAY" then
		local bar = self._layout_ and self._layout_.tabBar
		local minY = if bar then bar.y + bar.h + 8 else nil
		self._plates:update(Stage.lobbySlots(), self._scale.Scale, self._root, minY)
	end
end

function Lobby:setOpen(on: boolean)
	if on == self._open then
		return
	end
	self._open = on
	self._root.Visible = on
	self._chat:setOpen(on)
	if on then
		self._lastSize = Vector2.zero
		self._stateTimer = 0
		ContextActionService:BindActionAtPriority(
			KEY_ACTION,
			function(name, state, input)
				return self:_onKey(name, state, input)
			end,
			false,
			3200,
			KEYS.TabPrev,
			KEYS.TabNext,
			KEYS.Mode,
			KEYS.Play[1],
			KEYS.Panel,
			KEYS.Chat[1],
			KEYS.Gamepad.Panel,
			Enum.KeyCode.One,
			Enum.KeyCode.Two,
			Enum.KeyCode.Three,
			KEYS.Gamepad.TabPrev,
			KEYS.Gamepad.TabNext,
			KEYS.Gamepad.Mode,
			KEYS.Gamepad.Play
		)
		self._connection = RunService.RenderStepped:Connect(function(dt)
			self:_step(dt)
		end)
		-- "/" is taken by Roblox's own chat before ContextActionService sees it: listen directly.
		self._slashConnection = UserInputService.InputBegan:Connect(function(input)
			if
				input.KeyCode == Enum.KeyCode.Slash
				and self._tab == "PLAY"
				and not self._modes:isOpen()
				and not UserInputService:GetFocusedTextBox()
			then
				self._chat:focus()
			end
		end)
	else
		if self._slashConnection then
			self._slashConnection:Disconnect()
			self._slashConnection = nil
		end
		ContextActionService:UnbindAction(KEY_ACTION)
		if self._connection then
			self._connection:Disconnect()
			self._connection = nil
		end
		self._modes:close()
	end
end

return Lobby
