--[[
	RangeConsole

	The range settings panel (docs/specs/firing-range.md 7.4). Opens with K
	(gamepad D-pad left) inside the Proving Yard or from the prompt on the range
	console in the armory shed. Rows are built from Shared/Range/RangeSettings:

	  DUMMIES  lane and yard movement, strafe speed, direction changes, lane and
	           yard shield, respawn, [reset dummies]
	  TARGETS  target speed, hit markers
	  YOU      infinite ammo, dynamic stats, [reset stats], debug overlay (only
	           where allowed)

	Shared rows belong to the range leader: everyone else sees them read-only
	with "Set by <name>". Personal rows (hit markers, dynamic stats, debug
	overlay) are attributes on the local player and always editable. Changes
	apply when the server echoes them back as attributes.

	While open the mouse is free (a modal button) and the gun does not fire.
]]

local Players = game:GetService("Players")
local ProximityPromptService = game:GetService("ProximityPromptService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")

local GunplayConfig = require(ReplicatedStorage.Shared.Gunplay.GunplayConfig)
local RangeConfig = require(ReplicatedStorage.Shared.Range.RangeConfig)
local RangeLayout = require(ReplicatedStorage.Shared.Range.RangeLayout)
local RangeNet = require(ReplicatedStorage.Shared.Range.RangeNet)
local RangeSettings = require(ReplicatedStorage.Shared.Range.RangeSettings)
local HudStyle = require(script.Parent.Parent.Hud.HudStyle)
local RangeDebug = require(script.Parent.RangeDebug)

local COLORS = HudStyle.Colors
local PANEL_WIDTH = 420
local ROW_HEIGHT = 30
local SECTION_HEIGHT = 26
local BUTTONS_WIDTH = 250
local TOAST_SECONDS = 3

local RangeConsole = {}
RangeConsole.__index = RangeConsole

local function button(parent: Instance, props: { [string]: any }): TextButton
	local b = Instance.new("TextButton")
	b.AutoButtonColor = true
	b.BorderSizePixel = 0
	b.BackgroundColor3 = COLORS.PanelLight
	b.TextColor3 = COLORS.Text
	b.FontFace = HudStyle.font(Enum.FontWeight.Bold)
	b.TextSize = 13
	b.Text = ""
	for key, value in props do
		(b :: any)[key] = value
	end
	b.Parent = parent
	return b
end

-- `actions` = { requestSet(key, value), requestAction(name), resetStats(), setInputBlocked(blocked), isActive() }
function RangeConsole.new(actions: any)
	local self = setmetatable({}, RangeConsole)
	self._player = Players.LocalPlayer
	self._actions = actions
	self._open = false
	self._rows = {} :: { [string]: any }

	local gui = HudStyle.screenGui(self._player, "DriftlineRangeConsole", 21, true)
	self._gui = gui

	local entries = {}
	for _, entry in RangeSettings.List do
		if not entry.developerOnly or RangeDebug.allowed(self._player) then
			table.insert(entries, entry)
		end
	end
	local sections = { "Dummies", "Targets", "You" }
	local height = 92 + #sections * SECTION_HEIGHT + #entries * ROW_HEIGHT + 4 * 36 + 20
	local panel = HudStyle.panel(gui, {
		Name = "Console",
		AnchorPoint = Vector2.new(0, 0.5),
		Position = UDim2.new(0, HudStyle.Margin, 0.5, 0),
		Size = UDim2.fromOffset(PANEL_WIDTH, height),
		Visible = false,
	})
	self._panel = panel
	local scale = Instance.new("UIScale")
	scale.Parent = panel
	local function fit()
		local size = gui.AbsoluteSize
		if size.Y > 0 then
			scale.Scale = math.min(1, (size.Y - 90) / height, (size.X - 36) / PANEL_WIDTH)
		end
	end
	gui:GetPropertyChangedSignal("AbsoluteSize"):Connect(fit)
	fit()
	local modal = Instance.new("TextButton")
	modal.Name = "Modal"
	modal.Modal = true
	modal.BackgroundTransparency = 1
	modal.Text = ""
	modal.Size = UDim2.fromOffset(0, 0)
	modal.Parent = panel

	HudStyle.text(panel, {
		Position = UDim2.fromOffset(14, 8),
		Size = UDim2.new(1, -28, 0, 24),
		TextSize = 19,
		TextXAlignment = Enum.TextXAlignment.Left,
		Text = "RANGE CONTROL  ·  K to close",
	})
	self._leaderText = HudStyle.text(panel, {
		Position = UDim2.fromOffset(14, 34),
		Size = UDim2.new(1, -150, 0, 20),
		TextSize = 14,
		TextColor3 = COLORS.Accent,
		TextXAlignment = Enum.TextXAlignment.Left,
	})
	self._takeLead = button(panel, {
		Name = "TakeLead",
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.new(1, -14, 0, 32),
		Size = UDim2.fromOffset(110, 22),
		Text = "TAKE LEAD",
		BackgroundColor3 = COLORS.Accent,
		TextColor3 = Color3.fromRGB(10, 16, 24),
		Visible = false,
	})
	self._takeLead.Activated:Connect(function()
		actions.requestAction("TakeLead")
	end)

	local y = 62
	for _, section in sections do
		HudStyle.text(panel, {
			Position = UDim2.fromOffset(14, y),
			Size = UDim2.new(1, -28, 0, SECTION_HEIGHT),
			TextSize = 13,
			TextColor3 = COLORS.TextDim,
			TextXAlignment = Enum.TextXAlignment.Left,
			Text = string.upper(section),
		})
		y += SECTION_HEIGHT
		for _, entry in entries do
			if entry.section == section then
				self._rows[entry.key] = self:_makeRow(panel, entry, y)
				y += ROW_HEIGHT
			end
		end
		-- Section buttons.
		if section == "Dummies" then
			local reset = button(panel, {
				Name = "ResetDummies",
				Position = UDim2.fromOffset(14, y + 2),
				Size = UDim2.new(1, -28, 0, 26),
				Text = "RESET DUMMIES",
			})
			reset.Activated:Connect(function()
				actions.requestAction("ResetDummies")
			end)
			self._resetDummies = reset
			y += 36
		elseif section == "You" then
			local reset = button(panel, {
				Name = "ResetStats",
				Position = UDim2.fromOffset(14, y + 2),
				Size = UDim2.new(1, -28, 0, 26),
				Text = "RESET STATS",
			})
			reset.Activated:Connect(function()
				actions.resetStats()
			end)
			y += 36
			for index, entry in
				{ { "RecoveryDrill", "HALF HP / EMPTY SHIELD" }, { "RestoreVitals", "RESTORE VITALS" } }
			do
				local control = button(panel, {
					Name = entry[1],
					Text = entry[2],
					Position = UDim2.fromOffset(14 + (index - 1) * 200, y + 2),
					Size = UDim2.fromOffset(192, 26),
					TextSize = 13,
				})
				control.Activated:Connect(function()
					actions.requestAction(entry[1])
				end)
			end
			y += 36
			local kit = button(panel, {
				Name = "ResetKit",
				Position = UDim2.fromOffset(14, y + 2),
				Size = UDim2.new(1, -28, 0, 26),
				Text = "RESET KIT",
			})
			kit.Activated:Connect(function()
				actions.requestAction("ResetKit")
			end)
			y += 36
		end
	end

	-- Toasts ("Dummies: Strafe") for everyone in the range.
	local toasts = HudStyle.frame(gui, {
		Name = "Toasts",
		BackgroundTransparency = 1,
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.new(0.5, 0, 0, 96),
		Size = UDim2.fromOffset(420, 120),
	})
	local layout = Instance.new("UIListLayout")
	layout.Padding = UDim.new(0, 4)
	layout.HorizontalAlignment = Enum.HorizontalAlignment.Center
	layout.Parent = toasts
	self._toasts = toasts
	return self
end

function RangeConsole:_makeRow(parent: Instance, entry: RangeSettings.Entry, y: number)
	local row = HudStyle.frame(parent, {
		Position = UDim2.fromOffset(14, y),
		Size = UDim2.new(1, -28, 0, ROW_HEIGHT - 4),
		BackgroundColor3 = COLORS.Empty,
		BackgroundTransparency = 0.4,
	})
	local label = HudStyle.text(row, {
		Position = UDim2.fromOffset(8, 0),
		Size = UDim2.new(1, -BUTTONS_WIDTH - 12, 1, 0),
		TextSize = 14,
		TextXAlignment = Enum.TextXAlignment.Left,
		Text = entry.label,
	})
	local holder = HudStyle.frame(row, {
		AnchorPoint = Vector2.new(1, 0.5),
		Position = UDim2.new(1, -3, 0.5, 0),
		Size = UDim2.fromOffset(BUTTONS_WIDTH, ROW_HEIGHT - 8),
		BackgroundTransparency = 1,
	})
	local layout = Instance.new("UIListLayout")
	layout.FillDirection = Enum.FillDirection.Horizontal
	layout.Padding = UDim.new(0, 3)
	layout.Parent = holder
	local count = #entry.values
	local width = (BUTTONS_WIDTH - (count - 1) * 3) / count
	local buttons: { [string]: TextButton } = {}
	for i, value in entry.values do
		local isTier = (entry.key == "LaneTier" or entry.key == "YardTier") and value ~= "Preset"
		local b = button(holder, {
			Name = value,
			LayoutOrder = i,
			Size = UDim2.fromOffset(width, ROW_HEIGHT - 8),
			Text = if isTier then "" else string.upper(value),
			TextSize = if count >= 5 then 11 else 13,
		})
		if isTier then
			local tier = GunplayConfig.ShieldTiers[tonumber(value) :: number]
			b.BackgroundColor3 = tier.Color
		end
		local stroke = Instance.new("UIStroke")
		stroke.Color = COLORS.Line
		stroke.Thickness = 2
		stroke.Enabled = false
		stroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
		stroke.Parent = b
		b.Activated:Connect(function()
			self:_choose(entry, value)
		end)
		buttons[value] = b
	end
	return { entry = entry, label = label, buttons = buttons }
end

function RangeConsole:_choose(entry: RangeSettings.Entry, value: string)
	if entry.shared then
		if self:isLeader() then
			self._actions.requestSet(entry.key, value)
		end
	else
		self._player:SetAttribute(RangeSettings.personalAttribute(entry.key), value)
		-- The server owns the ammo ledger: tell it straight from the click.
		if entry.key == "InfiniteAmmo" then
			self._actions.requestAction(if value == "Off" then "InfiniteOff" else "InfiniteOn")
		end
	end
end

local function sharedFolder(): Instance?
	return ReplicatedStorage:FindFirstChild(RangeNet.FolderName)
end

function RangeConsole:leaderId(): number
	local folder = sharedFolder()
	local id = folder and folder:GetAttribute(RangeSettings.LeaderAttribute)
	return if type(id) == "number" then id else 0
end

function RangeConsole:isLeader(): boolean
	return self:leaderId() == self._player.UserId
end

-- True when the leader is known to have left the range (their character is streamed in and outside it).
function RangeConsole:_leaderAway(): boolean
	local id = self:leaderId()
	if id == 0 then
		return true
	end
	local leader = Players:GetPlayerByUserId(id)
	if not leader then
		return true
	end
	local root = leader.Character and leader.Character:FindFirstChild("HumanoidRootPart")
	if root and root:IsA("BasePart") then
		return not RangeLayout.inBounds(root.Position.X, root.Position.Z)
	end
	return false
end

local function settingValue(key: string, player: Player): string
	local entry = RangeSettings.byKey[key]
	local stored
	if entry.shared then
		local folder = sharedFolder()
		stored = folder and folder:GetAttribute(RangeSettings.sharedAttribute(key))
	else
		stored = player:GetAttribute(RangeSettings.personalAttribute(key))
	end
	if type(stored) == "string" and RangeSettings.isValid(key, stored) then
		return stored
	end
	return entry.default
end

function RangeConsole:refresh()
	local leaderId = self:leaderId()
	local isLeader = leaderId == self._player.UserId
	if leaderId == 0 then
		self._leaderText.Text = "No range leader"
	elseif isLeader then
		self._leaderText.Text = "You are the range leader"
	else
		local leader = Players:GetPlayerByUserId(leaderId)
		self._leaderText.Text = "Set by " .. (if leader then leader.DisplayName else "another player")
	end
	self._takeLead.Visible = not isLeader and self:_leaderAway()
	if self._resetDummies then
		self._resetDummies.Active = isLeader
		self._resetDummies.AutoButtonColor = isLeader
		self._resetDummies.TextTransparency = if isLeader then 0 else 0.55
	end
	for key, row in self._rows do
		local entry = row.entry
		local current = settingValue(key, self._player)
		local editable = not entry.shared or isLeader
		local label = entry.label
		if (key == "LaneTier" or key == "YardTier") and current ~= "Preset" then
			local tier = GunplayConfig.ShieldTiers[tonumber(current) :: number]
			label = string.format("%s · %s %d", entry.label, tier.Name, tier.Capacity)
		end
		row.label.Text = label
		row.label.TextColor3 = if editable then COLORS.Text else COLORS.TextDim
		for name, b in row.buttons do
			local selected = name == current
			local isTier = (key == "LaneTier" or key == "YardTier") and name ~= "Preset"
			local stroke = b:FindFirstChildOfClass("UIStroke")
			if stroke then
				stroke.Enabled = selected and isTier
			end
			if not isTier then
				b.BackgroundColor3 = if selected then COLORS.Accent else COLORS.PanelLight
				b.TextColor3 = if selected then Color3.fromRGB(10, 16, 24) else COLORS.Text
			end
			b.Active = editable
			b.AutoButtonColor = editable
			b.BackgroundTransparency = if editable then 0 else 0.5
		end
	end
end

function RangeConsole:toast(text: string)
	local line = HudStyle.panel(self._toasts, {
		Size = UDim2.fromOffset(300, 26),
	})
	HudStyle.text(line, { Size = UDim2.fromScale(1, 1), TextSize = 15, Text = text })
	task.delay(TOAST_SECONDS, function()
		line:Destroy()
	end)
end

function RangeConsole:setOpen(open: boolean)
	local allowed = open and self._actions.isActive()
	self._open = allowed
	self._panel.Visible = allowed
	self._actions.setInputBlocked(allowed)
	-- The Modal button is not always enough in first person: hold the mouse free every
	-- frame, after the camera script, while the console is open.
	if allowed then
		RunService:BindToRenderStep("DriftlineRangeConsoleMouse", Enum.RenderPriority.Last.Value, function()
			UserInputService.MouseBehavior = Enum.MouseBehavior.Default
			UserInputService.MouseIconEnabled = true
		end)
		self:refresh()
	else
		pcall(RunService.UnbindFromRenderStep, RunService, "DriftlineRangeConsoleMouse")
	end
end

function RangeConsole:isOpen(): boolean
	return self._open
end

function RangeConsole:start()
	local function toggle()
		self:setOpen(not self._open)
	end
	UserInputService.InputBegan:Connect(function(input, gameProcessed)
		if self._open and input.KeyCode == Enum.KeyCode.ButtonB then
			self:setOpen(false)
		elseif
			not gameProcessed
			and (input.KeyCode == RangeConfig.Keys.Console or input.KeyCode == RangeConfig.Keys.ConsolePad)
		then
			toggle()
		end
	end)
	ProximityPromptService.PromptTriggered:Connect(function(prompt, player)
		if player == self._player and prompt.Name == RangeNet.ConsolePromptName then
			self:setOpen(true)
		end
	end)
	-- Close when you leave the range or a match starts.
	self._player:GetAttributeChangedSignal("MatchAlive"):Connect(function()
		if self._open and not self._actions.isActive() then
			self:setOpen(false)
		end
	end)
	local function watch(folder: Instance)
		folder.AttributeChanged:Connect(function()
			if self._open then
				self:refresh()
			end
		end)
	end
	local existing = sharedFolder()
	if existing then
		watch(existing)
	else
		task.spawn(function()
			local folder = RangeNet.waitForFolder(60)
			if folder then
				watch(folder)
			end
		end)
	end
	self._player.AttributeChanged:Connect(function()
		if self._open then
			self:refresh()
		end
	end)
	-- The leader's position (for "Take lead") changes without any attribute: refresh slowly.
	task.spawn(function()
		while true do
			task.wait(1)
			if self._open then
				if not self._actions.isActive() then
					self:setOpen(false)
				else
					self:refresh()
				end
			end
		end
	end)
end

return RangeConsole
