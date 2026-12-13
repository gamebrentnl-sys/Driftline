--[[
	MainMenu

	The 2D layer over the hangar. Kept deliberately small: the HUD/UI thread
	owns the full character select, loadout and settings screens and drives
	Stage directly; this menu gives the frontend a working front door until
	then, and every button in it does something real:

	  PLAY      leave the menu and go to the lobby. The match loop starts the
	            next match on its own and pulls everyone in the lobby along.
	  LEGENDS   look at each legend on the platform (intro, pose, bio, kit) and
	            pick one (sent to the ability server, the same request the
	            debug legend menu uses).
	  ARSENAL   inspect each weapon on the plinth: turn, zoom, close-ups, and
	            the weapon's real numbers from GunplayConfig.

	Keyboard/mouse, gamepad (D-pad/stick to move, A to choose, B to go back)
	and touch all work. M reopens the menu from the lobby.
]]

local ContextActionService = game:GetService("ContextActionService")
local GuiService = game:GetService("GuiService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")

local Brand = require(ReplicatedStorage.Shared.Brand.Brand)
local AbilityRemotes = require(ReplicatedStorage.Shared.Abilities.AbilityRemotes)
local Classes = require(ReplicatedStorage.Shared.Abilities.Classes)
local Legends = require(ReplicatedStorage.Shared.Abilities.Legends)
local GunplayConfig = require(ReplicatedStorage.Shared.Gunplay.GunplayConfig)
local LegendPresentation = require(ReplicatedStorage.Shared.Frontend.LegendPresentation)
local MatchShared = require(ReplicatedStorage.Shared.Match.MatchShared)
local FrontendSettings = require(script.Parent.FrontendSettings)
local Stage = require(script.Parent.Stage)
local UiKit = require(script.Parent.UiKit)

local C = Brand.Colors
local player = Players.LocalPlayer
local BACK_ACTION = "DriftlineMenuBack"

local MainMenu = {}
MainMenu.__index = MainMenu

local function clockText(seconds: number): string
	seconds = math.max(math.ceil(seconds), 0)
	return string.format("%d:%02d", seconds // 60, seconds % 60)
end

local function weaponClass(id: string, weapon): string
	local name = weapon.DisplayName or id
	if string.find(name, "SMG") then
		return "Submachine gun"
	elseif string.find(name, "SG") then
		return "Shotgun"
	elseif string.find(name, "AR") then
		return "Assault rifle"
	end
	return "Weapon"
end

function MainMenu.new(onPlay: () -> ())
	local self = setmetatable({}, MainMenu)
	self._onPlay = onPlay
	self._page = "Home"
	self._open = false
	self._legendButtons = {} :: { [string]: TextButton }
	self._weaponButtons = {} :: { [string]: TextButton }
	self:_build()
	return self
end

-- ─── Build ──────────────────────────────────────────────────────────────────

function MainMenu:_build()
	local gui = Instance.new("ScreenGui")
	gui.Name = "DriftlineMainMenu"
	gui.DisplayOrder = 5
	gui.IgnoreGuiInset = true
	gui.ResetOnSpawn = false
	gui.ScreenInsets = Enum.ScreenInsets.CoreUISafeInsets
	gui.Enabled = false
	self.gui = gui

	local root = Brand.frame(gui, "Root", { Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1 })
	FrontendSettings.bindScale(root)
	self._root = root

	-- Left edge vignette so text stays readable over the bright hangar.
	local shade = Brand.frame(root, "Shade", {
		Size = UDim2.new(0, 620, 1, 0),
		BackgroundColor3 = C.Ink,
		BackgroundTransparency = 0.35,
	})
	local fade = Instance.new("UIGradient")
	fade.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0),
		NumberSequenceKeypoint.new(0.6, 0.3),
		NumberSequenceKeypoint.new(1, 1),
	})
	fade.Parent = shade

	local logo = Brand.logo(root, 46, true)
	logo.Position = UDim2.fromOffset(56, 48)

	-- Home navigation.
	local nav = Brand.frame(root, "Nav", {
		BackgroundTransparency = 1,
		Size = UDim2.fromOffset(320, 300),
		Position = UDim2.new(0, 56, 0.5, -110),
	})
	Brand.list(nav, 10)
	self._nav = nav
	self._playButton = UiKit.navButton(nav, "Play", "Enter the lobby · next match starts automatically", 1)
	self._legendsButton = UiKit.navButton(nav, "Legends", "Meet the roster and choose your legend", 2)
	self._arsenalButton = UiKit.navButton(nav, "Arsenal", "Inspect every weapon in the game", 3)
	self._playButton.Activated:Connect(function()
		-- Temporary (LB-A) until the lobby tab bar lands: PLAY queues, pressing it again cancels.
		UiKit.sound("Confirm")
		local match = ReplicatedStorage:FindFirstChild(MatchShared.FOLDER_NAME)
		local remote = match and match:FindFirstChild(MatchShared.REMOTE_NAME)
		if remote and remote:IsA("RemoteEvent") then
			local queued = player:GetAttribute(MatchShared.PlayerAttributes.Queued) == true
			remote:FireServer(MatchShared.Requests.Queue, not queued)
		end
	end)
	self._legendsButton.Activated:Connect(function()
		UiKit.sound("Select")
		self:showPage("Legends")
	end)
	self._arsenalButton.Activated:Connect(function()
		UiKit.sound("Select")
		self:showPage("Arsenal")
	end)

	-- Status line at the bottom left: real match state.
	self._status = Brand.text(root, "Status", "", Brand.Fonts.Heading, 17, C.Text, {
		Position = UDim2.new(0, 56, 1, -78),
		Size = UDim2.fromOffset(560, 22),
	})
	self._hint = Brand.text(root, "Hint", "", Brand.Fonts.Body, 14, C.Muted, {
		Position = UDim2.new(0, 56, 1, -52),
		Size = UDim2.fromOffset(700, 18),
	})

	-- Hero nameplate (bottom right) on the home page.
	local plate = Brand.frame(root, "Nameplate", {
		BackgroundTransparency = 1,
		AnchorPoint = Vector2.new(1, 1),
		Position = UDim2.new(1, -64, 1, -64),
		Size = UDim2.fromOffset(420, 130),
	})
	self._plateMark =
		Brand.frame(plate, "MarkHolder", { BackgroundTransparency = 1, Size = UDim2.fromOffset(44, 44) })
	self._plateName = Brand.text(plate, "Name", "", Brand.Fonts.Display, 40, C.White, {
		Position = UDim2.fromOffset(56, -4),
		Size = UDim2.new(1, -56, 0, 50),
	})
	self._plateClass = Brand.text(plate, "Class", "", Brand.Fonts.Heading, 16, C.Amber, {
		Position = UDim2.fromOffset(58, 46),
		Size = UDim2.new(1, -58, 0, 20),
	})
	self._plateTag = Brand.text(plate, "Tagline", "", Brand.Fonts.Light, 16, C.Text, {
		Position = UDim2.fromOffset(58, 70),
		Size = UDim2.new(1, -58, 0, 20),
	})
	self._plateNote = Brand.text(plate, "Note", "", Brand.Fonts.Body, 13, C.Muted, {
		Position = UDim2.fromOffset(58, 96),
		Size = UDim2.new(1, -58, 0, 18),
	})
	self._plate = plate

	self:_buildLegendsPage(root)
	self:_buildArsenalPage(root)

	-- Back button (pages only).
	local back = UiKit.navButton(root, "Back", nil, 0, 160)
	back.Position = UDim2.new(0, 56, 1, -140)
	back.Visible = false
	back.Activated:Connect(function()
		self:back()
	end)
	self._back = back

	gui.Parent = player:WaitForChild("PlayerGui")
end

function MainMenu:_buildLegendsPage(root: Frame)
	local page = Brand.frame(
		root,
		"LegendsPage",
		{ BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1), Visible = false }
	)
	self._legendsPage = page
	Brand.text(page, "Title", "LEGENDS", Brand.Fonts.Display, 34, C.White, {
		Position = UDim2.fromOffset(56, 150),
		Size = UDim2.fromOffset(500, 44),
	})
	local list = Brand.frame(page, "List", {
		BackgroundTransparency = 1,
		Position = UDim2.fromOffset(56, 214),
		Size = UDim2.fromOffset(300, 400),
	})
	Brand.list(list, 8)
	for index, id in Legends.order do
		local legend = Legends.get(id)
		if legend then
			local button = UiKit.navButton(list, legend.displayName, string.upper(legend.class), index)
			local mark = Brand.roleMark(button, legend.class, 26, legend.color, button.ZIndex)
			mark.AnchorPoint = Vector2.new(1, 0.5)
			mark.Position = UDim2.new(1, -14, 0.5, 0)
			button.MouseEnter:Connect(function()
				self:_previewLegend(id)
			end)
			button.SelectionGained:Connect(function()
				self:_previewLegend(id)
			end)
			button.Activated:Connect(function()
				self:_chooseLegend(id)
			end)
			self._legendButtons[id] = button
		end
	end

	-- Detail panel on the right: bio and kit.
	local detail = UiKit.panel(page, "Detail", UDim2.fromOffset(440, 600), UDim2.new(1, -500, 0.5, -300))
	Brand.padding(detail, 22, 20)
	local content =
		Brand.frame(detail, "Content", { BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1) })
	Brand.list(content, 8)
	self._legendDetail = content

	-- Select button under the panel.
	local select = UiKit.navButton(page, "Select legend", nil, 0, 260)
	select.Position = UDim2.new(1, -500, 0.5, 316)
	select.Activated:Connect(function()
		if self._previewing then
			self:_chooseLegend(self._previewing)
		end
	end)
	self._selectButton = select
end

function MainMenu:_buildArsenalPage(root: Frame)
	local page = Brand.frame(
		root,
		"ArsenalPage",
		{ BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1), Visible = false }
	)
	self._arsenalPage = page
	Brand.text(page, "Title", "ARSENAL", Brand.Fonts.Display, 34, C.White, {
		Position = UDim2.fromOffset(56, 150),
		Size = UDim2.fromOffset(500, 44),
	})
	local list = Brand.frame(page, "List", {
		BackgroundTransparency = 1,
		Position = UDim2.fromOffset(56, 214),
		Size = UDim2.fromOffset(300, 400),
	})
	Brand.list(list, 8)
	local ids = table.clone(GunplayConfig.Loadout)
	for id in GunplayConfig.Weapons do
		if not table.find(ids, id) then
			table.insert(ids, id)
		end
	end
	for index, id in ids do
		local weapon = GunplayConfig.Weapons[id]
		if weapon then
			local button = UiKit.navButton(list, weapon.DisplayName or id, weaponClass(id, weapon), index)
			button.Activated:Connect(function()
				UiKit.sound("WeaponSelect")
				self:_inspectWeapon(id)
			end)
			button.SelectionGained:Connect(function()
				self:_inspectWeapon(id)
			end)
			self._weaponButtons[id] = button
		end
	end

	local detail = UiKit.panel(page, "Detail", UDim2.fromOffset(400, 520), UDim2.new(1, -460, 0, 150))
	Brand.padding(detail, 22, 20)
	local content =
		Brand.frame(detail, "Content", { BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1) })
	Brand.list(content, 6)
	self._weaponDetail = content

	-- Close-up buttons and view reset along the bottom.
	local bar = Brand.frame(page, "Focus", {
		BackgroundTransparency = 1,
		AnchorPoint = Vector2.new(0.5, 1),
		Position = UDim2.new(0.6, 0, 1, -40),
		Size = UDim2.fromOffset(640, 48),
	})
	Brand.list(bar, 8, true)
	for index, spec in
		{
			{ "Overview", "Overview" },
			{ "Muzzle", "Muzzle" },
			{ "Magazine", "Magazine" },
			{ "Sights", "Sights" },
		}
	do
		local button = UiKit.navButton(bar, spec[1], nil, index, 150)
		button.Activated:Connect(function()
			local preview = Stage.weaponPreview()
			if preview then
				UiKit.sound("Tab")
				preview:setFocus(spec[2])
			end
		end)
	end
	Brand.text(
		page,
		"Controls",
		"DRAG TO TURN  ·  WHEEL, PINCH OR TRIGGERS TO ZOOM  ·  RIGHT STICK TO TURN",
		Brand.Fonts.Heading,
		13,
		C.Muted,
		{
			AnchorPoint = Vector2.new(0.5, 1),
			Position = UDim2.new(0.6, 0, 1, -96),
			Size = UDim2.fromOffset(640, 18),
			TextXAlignment = Enum.TextXAlignment.Center,
		}
	)
end

-- ─── Pages ──────────────────────────────────────────────────────────────────

local function clear(frame: Instance)
	for _, child in frame:GetChildren() do
		if not child:IsA("UIListLayout") then
			child:Destroy()
		end
	end
end

local function para(
	parent: Instance,
	text: string,
	order: number,
	color: Color3?,
	size: number?,
	font: Font?
): TextLabel
	return Brand.text(parent, "Para", text, font or Brand.Fonts.Body, size or 15, color or C.Text, {
		LayoutOrder = order,
		AutomaticSize = Enum.AutomaticSize.Y,
		Size = UDim2.fromScale(1, 0),
		TextWrapped = true,
		TextYAlignment = Enum.TextYAlignment.Top,
		RichText = true,
	})
end

function MainMenu:_previewLegend(id: string)
	if self._previewing == id then
		return
	end
	self._previewing = id
	Stage.show("Legend", { legendId = id })
	local legend = Legends.get(id)
	if not legend then
		return
	end
	local look = LegendPresentation.get(id)
	local class = Classes[legend.class]
	local content = self._legendDetail
	clear(content)
	Brand.text(
		content,
		"Name",
		string.upper(legend.displayName),
		Brand.Fonts.Display,
		30,
		C.White,
		{ LayoutOrder = 1, Size = UDim2.new(1, 0, 0, 38) }
	)
	Brand.text(
		content,
		"Class",
		string.upper(legend.class) .. (if class then "  ·  " .. string.upper(class.role) else ""),
		Brand.Fonts.Heading,
		15,
		legend.color,
		{ LayoutOrder = 2, Size = UDim2.new(1, 0, 0, 20) }
	)
	if look.origin ~= "" then
		para(content, look.origin, 3, C.Muted, 13, Brand.Fonts.Heading)
	end
	Brand.rule(content, legend.color, 4)
	para(content, look.bio, 5, C.Text, 15)
	Brand.rule(content, C.Cyan, 6)
	local function ability(order: number, slot: string, def: any, extra: string?)
		para(
			content,
			string.format(
				'<b>%s</b>  <font color="#8A97A8">%s%s</font>',
				string.upper(def.name),
				slot,
				extra or ""
			),
			order,
			C.White,
			15,
			Brand.Fonts.Title
		)
		para(content, def.description, order + 1, C.Text, 14)
	end
	ability(20, "PASSIVE", legend.passive)
	local tac = legend.tactical
	local tacExtra = if tac.cooldown
		then string.format(
			"  ·  %ds%s",
			tac.cooldown,
			if (tac.charges or 1) > 1 then string.format(" ×%d", tac.charges) else ""
		)
		else ""
	ability(22, "TACTICAL", tac, tacExtra)
	local ult = legend.ultimate
	ability(
		24,
		"ULTIMATE",
		ult,
		if ult.chargeTime then string.format("  ·  %ds charge", ult.chargeTime) else ""
	)
	if class and class.perks then
		Brand.rule(content, C.Amber, 30)
		local lines = {}
		for _, perk in class.perks do
			table.insert(
				lines,
				string.format(
					"<b>%s</b>%s",
					perk.name,
					if perk.implemented then "" else ' <font color="#8A97A8">(not in the game yet)</font>'
				)
			)
		end
		para(content, "CLASS PERKS:  " .. table.concat(lines, "   "), 31, C.Text, 13)
	end
	local preview = Stage.heroPreview()
	if preview and preview.standIn then
		para(content, "Shown on your avatar: the hero model is still in production.", 32, C.Muted, 12)
	end
	self:_refreshChosen()
end

function MainMenu:_chooseLegend(id: string)
	UiKit.sound("LegendSelect")
	local ok = pcall(function()
		AbilityRemotes.get().Debug:FireServer("SelectLegend", id)
	end)
	if not ok then
		UiKit.sound("Error")
	end
	self._previewing = nil
	self:_previewLegend(id)
end

function MainMenu:_refreshChosen()
	local current = player:GetAttribute("Legend")
	for id, button in self._legendButtons do
		UiKit.setChosen(button, id == current)
	end
	if self._selectButton then
		local label = self._selectButton:FindFirstChild("Label") :: TextLabel?
		if label then
			label.Text = if self._previewing == current then "SELECTED" else "SELECT LEGEND"
		end
	end
end

function MainMenu:_inspectWeapon(id: string)
	local weapon = GunplayConfig.Weapons[id]
	if not weapon then
		return
	end
	Stage.show("Weapon", { weaponId = id })
	for weaponId, button in self._weaponButtons do
		UiKit.setChosen(button, weaponId == id, C.Cyan)
	end
	local content = self._weaponDetail
	clear(content)
	local makerId = Brand.WeaponMaker[id]
	local maker = makerId and Brand.Manufacturers[makerId]
	local header = Brand.frame(
		content,
		"Header",
		{ BackgroundTransparency = 1, Size = UDim2.new(1, 0, 0, 48), LayoutOrder = 1 }
	)
	if makerId then
		Brand.makerMark(header, makerId, 40)
	end
	Brand.text(header, "Name", weapon.DisplayName or id, Brand.Fonts.Display, 24, C.White, {
		Position = UDim2.fromOffset(52, 0),
		Size = UDim2.new(1, -52, 0, 28),
	})
	Brand.text(
		header,
		"Maker",
		string.upper((if maker then maker.name .. "  ·  " else "") .. weaponClass(id, weapon)),
		Brand.Fonts.Heading,
		13,
		C.Muted,
		{
			Position = UDim2.fromOffset(52, 28),
			Size = UDim2.new(1, -52, 0, 18),
		}
	)
	if maker then
		para(content, maker.blurb, 2, C.Text, 13)
	end
	Brand.rule(content, C.Cyan, 3)

	-- Real numbers from GunplayConfig. Bars compare against the arsenal's best.
	local pellets = weapon.Pellets or 1
	local dps = weapon.Damage * pellets * (weapon.RPM or 0) / 60
	local best = { damage = 1, rpm = 1, dps = 1, mag = 1 }
	for _, other in GunplayConfig.Weapons do
		local p = other.Pellets or 1
		best.damage = math.max(best.damage, other.Damage * p)
		best.rpm = math.max(best.rpm, other.RPM or 0)
		best.dps = math.max(best.dps, other.Damage * p * (other.RPM or 0) / 60)
		best.mag = math.max(best.mag, other.MagSize or 0)
	end
	local order = 10
	local function row(label: string, value: string, bar: number?)
		order += 1
		UiKit.statRow(content, label, value, order, bar)
	end
	local damageText = if pellets > 1
		then string.format("%d × %d", weapon.Damage, pellets)
		else tostring(weapon.Damage)
	row("Damage per shot", damageText, weapon.Damage * pellets / best.damage)
	row("Fire rate", string.format("%d rpm", weapon.RPM or 0), (weapon.RPM or 0) / best.rpm)
	row("Damage per second", string.format("%d", math.floor(dps + 0.5)), dps / best.dps)
	row("Magazine", tostring(weapon.MagSize or 0), (weapon.MagSize or 0) / best.mag)
	row("Headshot", string.format("×%.2g", weapon.HeadMultiplier or 1))
	row(
		"Reload (tactical / empty)",
		string.format("%.1fs / %.1fs", weapon.TacticalReload or 0, weapon.EmptyReload or 0)
	)
	row("Fire modes", table.concat(weapon.FireModes or {}, ", "))
	order += 1
	Brand.rule(content, C.Amber, order)
	local preview = Stage.weaponPreview()
	local modelNote = if preview and preview.imported
		then "Model: the same 3D model you hold in game."
		else "Model: the in-game prototype model (final art not imported yet)."
	para(content, modelNote, order + 1, C.Muted, 12)
	para(content, "Attachments and weapon skins are not in this build yet.", order + 2, C.Muted, 12)
end

function MainMenu:showPage(page: string)
	self._page = page
	self._nav.Visible = page == "Home"
	self._plate.Visible = page == "Home"
	self._legendsPage.Visible = page == "Legends"
	self._arsenalPage.Visible = page == "Arsenal"
	self._back.Visible = page ~= "Home"
	self._previewing = nil
	if page == "Home" then
		Stage.show("Hangar", { legendId = player:GetAttribute("Legend") })
		self:_updatePlate()
		self:_select(self._playButton)
	elseif page == "Legends" then
		local current = player:GetAttribute("Legend")
		local id = if type(current) == "string" then current else Legends.order[1]
		self:_previewLegend(id)
		self:_select(self._legendButtons[id])
	elseif page == "Arsenal" then
		local first = GunplayConfig.Loadout[1]
		self:_inspectWeapon(first)
		self:_select(self._weaponButtons[first])
	end
end

function MainMenu:back()
	if self._page ~= "Home" then
		UiKit.sound("Back")
		self:showPage("Home")
	end
end

function MainMenu:_select(button: GuiObject?)
	if button and UserInputService.GamepadEnabled then
		GuiService.SelectedObject = button
	end
end

function MainMenu:_updatePlate()
	local id = player:GetAttribute("Legend")
	local legend = Legends.get(id)
	for _, child in self._plateMark:GetChildren() do
		child:Destroy()
	end
	if not legend then
		self._plateName.Text = ""
		self._plateClass.Text = ""
		self._plateTag.Text = ""
		self._plateNote.Text = ""
		return
	end
	Brand.roleMark(self._plateMark, legend.class, 44, legend.color)
	self._plateName.Text = string.upper(legend.displayName)
	self._plateClass.Text = string.upper(legend.class)
	self._plateClass.TextColor3 = legend.color
	self._plateTag.Text = legend.tagline
	local preview = Stage.heroPreview()
	self._plateNote.Text = if preview and preview.standIn
		then "Shown on your avatar: hero model in production"
		else ""
end

-- Real match status for the status line.
function MainMenu:_updateStatus()
	local match = ReplicatedStorage:FindFirstChild(MatchShared.FOLDER_NAME)
	local state = match and match:GetAttribute("State")
	local now = Workspace:GetServerTimeNow()
	local text, hint = "", ""
	local queued = player:GetAttribute(MatchShared.PlayerAttributes.Queued) == true
	local since = player:GetAttribute(MatchShared.PlayerAttributes.QueueSince) or 0
	local queueState = match and match:GetAttribute(MatchShared.QueueAttributes.State)
	local count = match and match:GetAttribute(MatchShared.QueueAttributes.Count) or 0
	local needed = match and match:GetAttribute(MatchShared.QueueAttributes.Needed) or 1
	if state == MatchShared.States.Waiting then
		local endsAt = match:GetAttribute("StateEndsAt") or 0
		if endsAt > 0 then
			text = "MATCH STARTING " .. clockText(endsAt - now)
			hint = if queued then "Press PLAY again to cancel." else "Press PLAY to join this match."
		elseif queued or queueState == "Searching" then
			text = if queued
				then "MATCHMAKING  " .. clockText(now - since)
				else string.format("%d IN QUEUE  ·  NEED %d", count, needed)
			hint = string.format("%d in queue · need %d. Press PLAY again to cancel.", count, needed)
		else
			text = "PRESS PLAY TO QUEUE"
			hint = "Only players who press PLAY join the match. Practise in the lobby meanwhile (M)."
		end
	elseif state == MatchShared.States.Dropping or state == MatchShared.States.Playing then
		text = if queued then "QUEUED FOR NEXT MATCH" else "MATCH IN PROGRESS"
		hint = if queued then "Press PLAY again to cancel." else "Press PLAY to queue for the next match."
	elseif state == MatchShared.States.Ending then
		text = "MATCH ENDING"
	end
	self._status.Text = text
	self._hint.Text = hint
end

-- ─── Open / close ───────────────────────────────────────────────────────────

function MainMenu:isOpen(): boolean
	return self._open
end

function MainMenu:open(withFlythrough: boolean?)
	if self._open then
		return
	end
	self._open = true
	self.gui.Enabled = true
	Stage.setBase("Hangar")
	self:showPage("Home")
	if withFlythrough then
		Stage.flythrough()
	end
	UiKit.music("MainMenu")
	ContextActionService:BindActionAtPriority(BACK_ACTION, function(_, inputState)
		if inputState == Enum.UserInputState.Begin then
			self:back()
		end
		return Enum.ContextActionResult.Sink
	end, false, 3100, Enum.KeyCode.ButtonB, Enum.KeyCode.Backspace)
	self._legendConn = player:GetAttributeChangedSignal("Legend"):Connect(function()
		self:_refreshChosen()
		if self._page == "Home" then
			Stage.show("Hangar", { legendId = player:GetAttribute("Legend") })
			self:_updatePlate()
		end
	end)
	self._statusThread = task.spawn(function()
		while self._open do
			self:_updateStatus()
			task.wait(0.25)
		end
	end)
end

function MainMenu:close()
	if not self._open then
		return
	end
	self._open = false
	self.gui.Enabled = false
	Stage.release()
	ContextActionService:UnbindAction(BACK_ACTION)
	if self._legendConn then
		self._legendConn:Disconnect()
		self._legendConn = nil
	end
	if GuiService.SelectedObject and GuiService.SelectedObject:IsDescendantOf(self.gui) then
		GuiService.SelectedObject = nil
	end
	self._previewing = nil
end

return MainMenu
