--[[
	SquadPanel

	The lobby's right-hand side panel (spec 11, 6.5): status line, YOUR SQUAD rows with headshots,
	ready badges, leader mark, Kick / Leave, the INVITE section (Roblox friends prompt and the
	players in this server) and the LAST MATCH card. Collapses to a small arrow tab.

	  local panel = SquadPanel.new(parent, { onToggle, onInvite(userId), onKick(userId), onLeave, onFriends })
	  panel:layout(rect, open)
	  panel:refresh(status, lastMatch)   -- a few times a second; rebuilds only when the data changed
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local SocialService = game:GetService("SocialService")

local Brand = require(ReplicatedStorage.Shared.Brand.Brand)
local Legends = require(ReplicatedStorage.Shared.Abilities.Legends)
local MatchConfig = require(ReplicatedStorage.Shared.Match.MatchConfig)
local MatchShared = require(ReplicatedStorage.Shared.Match.MatchShared)
local UiKit = require(script.Parent.Parent.Frontend.UiKit)
local LobbyStyle = require(script.Parent.LobbyStyle)

local Color = LobbyStyle.Color
local Type = LobbyStyle.Type
local A = MatchShared.PlayerAttributes

local SquadPanel = {}
SquadPanel.__index = SquadPanel

local ROW = 64
local headshots: { [number]: string } = {}
local headshotAsked: { [number]: boolean } = {}

export type LastMatch = { placement: number, squads: number, kills: number, damage: number, survived: number }

local function clock(seconds: number): string
	seconds = math.max(math.floor(seconds), 0)
	return string.format("%d:%02d", seconds // 60, seconds % 60)
end

-- Roblox headshot, fetched once per user in the background.
local function headshot(userId: number, image: ImageLabel)
	if headshots[userId] then
		image.Image = headshots[userId]
	elseif not headshotAsked[userId] then
		headshotAsked[userId] = true
		task.spawn(function()
			local ok, content = pcall(function()
				return (
					Players:GetUserThumbnailAsync(
						userId,
						Enum.ThumbnailType.HeadShot,
						Enum.ThumbnailSize.Size100x100
					)
				)
			end)
			if ok and type(content) == "string" then
				headshots[userId] = content
				if image.Parent then
					image.Image = content
				end
			end
		end)
	end
end

local function textButton(parent: Instance, text: string, color: Color3): TextButton
	local button = Instance.new("TextButton")
	button.AutoButtonColor = false
	button.Text = text
	button.FontFace = LobbyStyle.Font.Label
	button.TextSize = Type.Label
	button.TextColor3 = color
	button.BackgroundColor3 = Color.PlateRaised
	button.BackgroundTransparency = 0.2
	button.BorderSizePixel = 0
	button.Parent = parent
	Brand.stroke(button, color, 0.6, 1)
	button.MouseEnter:Connect(function()
		button.BackgroundTransparency = 0.02
		UiKit.sound("Hover")
	end)
	button.MouseLeave:Connect(function()
		button.BackgroundTransparency = 0.2
	end)
	return button
end

local function header(parent: Instance, text: string, order: number): TextLabel
	return Brand.text(parent, "Header", text, LobbyStyle.Font.Label, Type.Label, Color.TextSecondary, {
		Size = UDim2.new(1, 0, 0, 26),
		LayoutOrder = order,
	})
end

function SquadPanel.new(
	parent: Instance,
	handlers: {
		onToggle: () -> (),
		onInvite: (number) -> (),
		onKick: (number) -> (),
		onLeave: () -> (),
	}
)
	local self = setmetatable({}, SquadPanel)
	self._handlers = handlers
	self._signature = ""
	self._open = false
	self._canInviteFriends = false

	local frame = LobbyStyle.plate(parent, "SquadPanel", 0.3)
	self.frame = frame
	-- Arrow tab (always visible; the only thing left when collapsed).
	local tab = Instance.new("TextButton")
	tab.Name = "Arrow"
	tab.AutoButtonColor = false
	tab.Text = ""
	tab.BorderSizePixel = 0
	tab.BackgroundColor3 = Color.PlateRaised
	tab.BackgroundTransparency = 0.1
	tab.Size = UDim2.fromOffset(48, 120)
	tab.Parent = frame
	self._arrowBars = {}
	for side = 0, 1 do
		local bar = Brand.frame(tab, "Bar", {
			BackgroundColor3 = Color.TextPrimary,
			AnchorPoint = Vector2.new(0.5, 0.5),
			Size = UDim2.fromOffset(18, 4),
		})
		self._arrowBars[side + 1] = bar
	end
	tab.Activated:Connect(function()
		UiKit.sound("Select")
		handlers.onToggle()
	end)
	self._tab = tab

	local content = Brand.frame(frame, "Content", { BackgroundTransparency = 1, ClipsDescendants = true })
	self._content = content
	Brand.padding(content, 16, 14)
	self._status =
		Brand.text(content, "Status", "", LobbyStyle.Font.Heading, Type.Heading, Color.TextPrimary, {
			Size = UDim2.new(1, 0, 0, 30),
			TextTruncate = Enum.TextTruncate.AtEnd,
		})
	local scroll = Instance.new("ScrollingFrame")
	scroll.Name = "Scroll"
	scroll.BackgroundTransparency = 1
	scroll.BorderSizePixel = 0
	scroll.ScrollBarThickness = 4
	scroll.CanvasSize = UDim2.new()
	scroll.AutomaticCanvasSize = Enum.AutomaticSize.Y
	scroll.Position = UDim2.fromOffset(0, 38)
	scroll.Size = UDim2.new(1, 0, 1, -38)
	scroll.Parent = content
	local list = Brand.list(scroll, 8)
	list.Padding = UDim.new(0, 8)
	self._scroll = scroll

	-- Roblox friends invite: only when the platform allows it.
	task.spawn(function()
		local ok, can = pcall(function()
			return SocialService:CanSendGameInviteAsync(Players.LocalPlayer)
		end)
		self._canInviteFriends = ok and can == true
		self._signature = ""
	end)
	return self
end

-- rect from LobbyLayout.sidePanel; open = expanded.
function SquadPanel:layout(rect: any, open: boolean)
	self._open = open
	LobbyStyle.place(self.frame, rect)
	self.frame.BackgroundTransparency = if open then 0.3 else 1
	local stroke = self.frame:FindFirstChildOfClass("UIStroke")
	if stroke then
		stroke.Enabled = open
	end
	self._tab.Visible = open
	self._content.Visible = open
	if open then
		self._tab.Position = UDim2.fromOffset(-48, 72)
		self._tab.Size = UDim2.fromOffset(48, 54)
		self._content.Position = UDim2.fromOffset(0, 0)
		self._content.Size = UDim2.fromScale(1, 1)
	else
		self._tab.Position = UDim2.fromOffset(0, 0)
		self._tab.Size = UDim2.fromOffset(rect.w, rect.h)
	end
	-- Arrow pointing left (open the panel) or right (collapse it).
	for index, bar in self._arrowBars do
		local up = index == 1
		bar.Position = UDim2.new(0.5, 0, 0.5, if up then -6 else 6)
		local pointLeft = not open
		bar.Rotation = if up == pointLeft then -30 else 30
	end
	self._signature = ""
end

local function relevantPlayers(): ({ Player }, { Player })
	local me = Players.LocalPlayer
	local mine = me:GetAttribute(A.LobbySquadId)
	local squad, others = { me }, {}
	for _, other in Players:GetPlayers() do
		if other ~= me then
			if type(mine) == "number" and mine > 0 and other:GetAttribute(A.LobbySquadId) == mine then
				table.insert(squad, other)
			elseif (other:GetAttribute(A.SquadId) or 0) == 0 then
				table.insert(others, other)
			end
		end
	end
	table.sort(others, function(a, b)
		return a.DisplayName < b.DisplayName
	end)
	return squad, others
end

local function row(parent: Instance, order: number): Frame
	return Brand.frame(parent, "Row", {
		BackgroundColor3 = Color.PlateRaised,
		BackgroundTransparency = 0.35,
		Size = UDim2.new(1, 0, 0, ROW),
		LayoutOrder = order,
	})
end

function SquadPanel:_member(parent: Instance, who: Player, order: number, iAmLeader: boolean)
	local r = row(parent, order)
	local image = Instance.new("ImageLabel")
	image.BackgroundColor3 = Color.Plate
	image.BorderSizePixel = 0
	image.Position = UDim2.fromOffset(6, 6)
	image.Size = UDim2.fromOffset(52, 52)
	image.Parent = r
	headshot(who.UserId, image)
	local isLeader = who:GetAttribute(A.LobbySquadLeader) == true
	local nameLeft = 68
	Brand.text(
		r,
		"Name",
		who.DisplayName .. (if isLeader then "  ★" else ""),
		LobbyStyle.Font.Label,
		Type.Label,
		Color.TextPrimary,
		{
			Position = UDim2.fromOffset(nameLeft, 8),
			Size = UDim2.new(1, -nameLeft - 90, 0, 24),
			TextTruncate = Enum.TextTruncate.AtEnd,
		}
	)
	local legendId = who:GetAttribute("Legend")
	local legend = if type(legendId) == "string" then Legends.get(legendId) else nil
	Brand.text(
		r,
		"Legend",
		if legend then string.upper(legend.displayName) else "",
		LobbyStyle.Font.Body,
		Type.Caption,
		Color.TextSecondary,
		{ Position = UDim2.fromOffset(nameLeft, 34), Size = UDim2.new(1, -nameLeft - 90, 0, 20) }
	)
	-- Small ready badge.
	local ready = who:GetAttribute(A.LobbyReady) == true
	local queued = who:GetAttribute(A.Queued) == true
	local badge = Brand.frame(r, "Badge", {
		BackgroundColor3 = if ready then Color.Success elseif queued then Color.Accent else Color.Plate,
		AnchorPoint = Vector2.new(1, 0.5),
		Position = UDim2.new(1, -14, 0.5, 0),
		Size = UDim2.fromOffset(18, 18),
		Rotation = 45,
	})
	Brand.stroke(badge, if ready then Color.Success elseif queued then Color.Accent else Color.Stroke, 0, 2)
	if iAmLeader and who ~= Players.LocalPlayer then
		local kick = textButton(r, "KICK", Color.Danger)
		kick.AnchorPoint = Vector2.new(1, 0.5)
		kick.Position = UDim2.new(1, -44, 0.5, 0)
		kick.Size = UDim2.fromOffset(52, 30)
		kick.TextSize = Type.Caption
		kick.Activated:Connect(function()
			self._handlers.onKick(who.UserId)
		end)
	end
end

function SquadPanel:_lastMatch(parent: Instance, last: LastMatch, order: number)
	local card = Brand.frame(parent, "LastMatch", {
		BackgroundColor3 = Color.PlateRaised,
		BackgroundTransparency = 0.25,
		Size = UDim2.new(1, 0, 0, 120),
		LayoutOrder = order,
	})
	Brand.stroke(card, Color.Stroke, 0.5, 1)
	local champion = last.placement == 1
	Brand.text(
		card,
		"Place",
		if champion
			then "CHAMPIONS"
			else string.format("#%d of %d", last.placement, math.max(last.squads, last.placement)),
		LobbyStyle.Font.Numeral,
		Type.Title,
		if champion then Color.Warn else Color.TextPrimary,
		{ Position = UDim2.fromOffset(14, 8), Size = UDim2.new(1, -28, 0, 36) }
	)
	local stats = string.format(
		"%d kills  ·  %d damage  ·  survived %s",
		last.kills,
		last.damage,
		clock(last.survived)
	)
	Brand.text(card, "Stats", stats, LobbyStyle.Font.Body, Type.BodySmall, Color.TextSecondary, {
		Position = UDim2.fromOffset(14, 52),
		Size = UDim2.new(1, -28, 0, 22),
		TextTruncate = Enum.TextTruncate.AtEnd,
	})
	Brand.text(card, "Caption", "LAST MATCH", LobbyStyle.Font.Label, Type.Caption, Color.TextDisabled, {
		Position = UDim2.fromOffset(14, 88),
		Size = UDim2.new(1, -28, 0, 22),
	})
end

-- status: the status line text; last: the previous match result or nil.
function SquadPanel:refresh(status: string, last: LastMatch?)
	if not self._open then
		return
	end
	local squad, others = relevantPlayers()
	local me = Players.LocalPlayer
	local iAmLeader = #squad == 1 or me:GetAttribute(A.LobbySquadLeader) == true
	local parts = { status, tostring(self._canInviteFriends), tostring(iAmLeader) }
	for _, who in squad do
		table.insert(
			parts,
			string.format(
				"%d:%s:%s:%s:%s",
				who.UserId,
				tostring(who:GetAttribute("Legend")),
				tostring(who:GetAttribute(A.LobbyReady)),
				tostring(who:GetAttribute(A.Queued)),
				tostring(who:GetAttribute(A.LobbySquadLeader))
			)
		)
	end
	for _, who in others do
		table.insert(parts, tostring(who.UserId))
	end
	if last then
		table.insert(
			parts,
			string.format("L%d/%d/%d/%d", last.placement, last.kills, last.damage, last.survived)
		)
	end
	local signature = table.concat(parts, "|")
	if signature == self._signature then
		return
	end
	self._signature = signature
	self._status.Text = status
	for _, child in self._scroll:GetChildren() do
		if not child:IsA("UIListLayout") then
			child:Destroy()
		end
	end
	local order = 0
	local function slot(): number
		order += 1
		return order
	end

	header(self._scroll, "YOUR SQUAD", slot())
	for _, who in squad do
		self:_member(self._scroll, who, slot(), iAmLeader)
	end
	for _ = #squad + 1, MatchConfig.SquadSize do
		local empty = row(self._scroll, slot())
		Brand.text(empty, "Empty", "+ Invite", LobbyStyle.Font.Label, Type.Label, Color.Accent, {
			Position = UDim2.fromOffset(18, 0),
			Size = UDim2.new(1, -36, 1, 0),
		})
	end
	if #squad > 1 then
		local leave = textButton(self._scroll, "LEAVE SQUAD", Color.Danger)
		leave.Size = UDim2.new(1, 0, 0, 36)
		leave.LayoutOrder = slot()
		leave.Activated:Connect(function()
			self._handlers.onLeave()
		end)
	end

	header(self._scroll, "INVITE", slot())
	if self._canInviteFriends then
		local friends = textButton(self._scroll, "INVITE FRIENDS", Color.Accent)
		friends.Size = UDim2.new(1, 0, 0, 40)
		friends.LayoutOrder = slot()
		friends.Activated:Connect(function()
			pcall(function()
				SocialService:PromptGameInvite(me)
			end)
		end)
	end
	header(self._scroll, "PLAYERS HERE", slot())
	if #others == 0 then
		Brand.text(
			self._scroll,
			"None",
			"Nobody else is here yet.",
			LobbyStyle.Font.Body,
			Type.BodySmall,
			Color.TextDisabled,
			{
				Size = UDim2.new(1, 0, 0, 24),
				LayoutOrder = slot(),
			}
		)
	end
	for _, who in others do
		local r = row(self._scroll, slot())
		r.Size = UDim2.new(1, 0, 0, 48)
		Brand.text(r, "Name", who.DisplayName, LobbyStyle.Font.Label, Type.Label, Color.TextPrimary, {
			Position = UDim2.fromOffset(14, 0),
			Size = UDim2.new(1, -110, 1, 0),
			TextTruncate = Enum.TextTruncate.AtEnd,
		})
		if #squad < MatchConfig.SquadSize then
			local invite = textButton(r, "INVITE", Color.Accent)
			invite.AnchorPoint = Vector2.new(1, 0.5)
			invite.Position = UDim2.new(1, -8, 0.5, 0)
			invite.Size = UDim2.fromOffset(86, 32)
			invite.TextSize = Type.Caption
			invite.Activated:Connect(function()
				self._handlers.onInvite(who.UserId)
			end)
		end
	end
	if last then
		header(self._scroll, "LAST MATCH", slot())
		self:_lastMatch(self._scroll, last, slot())
	end
end

return SquadPanel
