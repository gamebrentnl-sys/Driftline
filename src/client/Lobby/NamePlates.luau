--[[
	NamePlates

	The 3D-anchored plates over the lobby lineup (spec 11, 6.5): ready badge, name bar with
	leader mark and mic state, legend chip, and the small links under it. Empty slots show a
	"+ INVITE" plate. Positions follow each rig's head every frame, rounded to whole pixels.

	  local plates = NamePlates.new(parent, { onChangeLegend, onInvite, onKick })
	  plates:update(slots, scale)    -- slots from Stage.lobbySlots(), UIScale of the parent
	  plates:setVisible(on)
]]

local GuiService = game:GetService("GuiService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Brand = require(ReplicatedStorage.Shared.Brand.Brand)
local HangarLayout = require(ReplicatedStorage.Shared.Frontend.HangarLayout)
local Legends = require(ReplicatedStorage.Shared.Abilities.Legends)
local LobbyConfig = require(ReplicatedStorage.Shared.Lobby.LobbyConfig)
local MatchShared = require(ReplicatedStorage.Shared.Match.MatchShared)
local UiKit = require(script.Parent.Parent.Frontend.UiKit)
local LobbyStyle = require(script.Parent.LobbyStyle)

local Color = LobbyStyle.Color
local Type = LobbyStyle.Type
local A = MatchShared.PlayerAttributes

local NamePlates = {}
NamePlates.__index = NamePlates

local PLATE_HEIGHT = 112 -- the visible part of a plate; its frame is 120 high, anchored at the bottom
local CoastStage = require(script.Parent.Parent.Frontend.CoastStage)
local PLATE_WIDTH = 330
local NAME_MAX = 18

type Plate = {
	frame: Frame,
	badge: Frame,
	badgeFill: Frame,
	badgeTick: TextLabel,
	badgeRing: UIStroke,
	lead: Frame,
	name: TextLabel,
	underline: Frame,
	mic: Frame,
	micSlash: Frame,
	legend: TextLabel,
	link: TextButton,
	kick: TextButton,
	invite: TextButton,
	userId: number?,
}

local function truncate(text: string): string
	if #text > NAME_MAX then
		return string.sub(text, 1, NAME_MAX - 1) .. "…"
	end
	return text
end

-- Two stacked chevrons, the squad leader's mark.
local function leadMark(parent: Instance, color: Color3): Frame
	local holder = Brand.frame(parent, "Lead", {
		BackgroundTransparency = 1,
		AnchorPoint = Vector2.new(0, 0.5),
		Size = UDim2.fromOffset(18, 24),
	})
	for row = 0, 1 do
		for side = 0, 1 do
			Brand.frame(holder, "Bar", {
				BackgroundColor3 = color,
				AnchorPoint = Vector2.new(0.5, 0.5),
				Position = UDim2.new(0.5, if side == 0 then -4 else 4, 0, 7 + row * 8),
				Size = UDim2.fromOffset(9, 3),
				Rotation = if side == 0 then 35 else -35,
			})
		end
	end
	return holder
end

local function micIcon(parent: Instance): (Frame, Frame)
	local holder = Brand.frame(parent, "Mic", {
		BackgroundTransparency = 1,
		AnchorPoint = Vector2.new(1, 0.5),
		Position = UDim2.new(1, -10, 0.5, 0),
		Size = UDim2.fromOffset(18, 24),
		Visible = false,
	})
	local capsule = Brand.frame(holder, "Capsule", {
		BackgroundColor3 = Color.TextPrimary,
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.new(0.5, 0, 0, 2),
		Size = UDim2.fromOffset(8, 14),
	})
	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0.5, 0)
	corner.Parent = capsule
	Brand.frame(holder, "Stand", {
		BackgroundColor3 = Color.TextPrimary,
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.new(0.5, 0, 0, 18),
		Size = UDim2.fromOffset(12, 2),
	})
	local slash = Brand.frame(holder, "Slash", {
		BackgroundColor3 = Color.Danger,
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromOffset(3, 28),
		Rotation = 40,
		Visible = false,
	})
	return holder, slash
end

local function linkButton(parent: Instance, name: string, text: string): TextButton
	local button = Instance.new("TextButton")
	button.Name = name
	button.AutoButtonColor = false
	button.BackgroundTransparency = 1
	button.Text = text
	button.FontFace = LobbyStyle.Font.Body
	button.TextSize = Type.Caption
	button.TextColor3 = Color.Accent
	button.TextXAlignment = Enum.TextXAlignment.Left
	button.Parent = parent
	return button
end

function NamePlates.new(
	parent: Instance,
	handlers: { onChangeLegend: () -> (), onInvite: () -> (), onKick: (number) -> () }
)
	local self = setmetatable({}, NamePlates)
	self._handlers = handlers
	self._plates = {} :: { [string]: Plate }
	self._voice = {} :: { [number]: boolean }
	self._voiceAsked = {} :: { [number]: boolean }
	self._holder = Brand.frame(parent, "NamePlates", {
		BackgroundTransparency = 1,
		Size = UDim2.fromScale(1, 1),
		ZIndex = 5,
	})
	for _, key in { "Left", "Centre", "Right" } do
		self._plates[key] = self:_build(key)
	end
	return self
end

function NamePlates:_build(key: string): Plate
	local frame = Brand.frame(self._holder, "Plate_" .. key, {
		BackgroundTransparency = 1,
		AnchorPoint = Vector2.new(0.5, 1),
		Size = UDim2.fromOffset(PLATE_WIDTH, 120),
		Visible = false,
	})
	local barHeight = if key == "Centre" then 48 else 44
	-- Ready badge: a rotated square.
	local badge = Brand.frame(frame, "Badge", {
		BackgroundTransparency = 1,
		AnchorPoint = Vector2.new(0, 0),
		Position = UDim2.fromOffset(0, 0),
		Size = UDim2.fromOffset(64, 64),
	})
	local badgeFill = Brand.frame(badge, "Fill", {
		BackgroundColor3 = Color.Plate,
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromOffset(40, 40),
		Rotation = 45,
	})
	local ring = Brand.stroke(badgeFill, Color.Stroke, 0, 3)
	local mark = Brand.mark(badge, 22, 2)
	mark.AnchorPoint = Vector2.new(0.5, 0.5)
	mark.Position = UDim2.fromScale(0.5, 0.5)
	mark.Name = "Emblem"
	local tick = Brand.text(badge, "Tick", "✓", Brand.Fonts.Title, 26, Color.Ink, {
		Size = UDim2.fromScale(1, 1),
		TextXAlignment = Enum.TextXAlignment.Center,
		Visible = false,
	})
	-- Name bar.
	Brand.frame(frame, "Details", {
		BackgroundColor3 = Color.Plate,
		BackgroundTransparency = 0.18,
		Position = UDim2.fromOffset(68, barHeight + 8),
		Size = UDim2.fromOffset(PLATE_WIDTH - 68, 51),
	})
	local bar = Brand.frame(frame, "Bar", {
		BackgroundColor3 = Color.Plate,
		BackgroundTransparency = 0.1,
		Position = UDim2.fromOffset(68, 8),
		Size = UDim2.fromOffset(PLATE_WIDTH - 68, barHeight),
	})
	Brand.stroke(bar, Color.Stroke, 0.3, 1)
	local underline = Brand.frame(bar, "Underline", {
		BackgroundColor3 = Color.Squad[1],
		AnchorPoint = Vector2.new(0, 1),
		Position = UDim2.fromScale(0, 1),
		Size = UDim2.new(1, 0, 0, 3),
	})
	local lead = leadMark(bar, Color.Warn)
	lead.Position = UDim2.new(0, 8, 0.5, 0)
	lead.Visible = false
	local name = Brand.text(bar, "Name", "", LobbyStyle.Font.Label, Type.Heading, Color.TextPrimary, {
		Position = UDim2.fromOffset(12, 0),
		Size = UDim2.new(1, -44, 1, 0),
	})
	local mic, slash = micIcon(bar)
	-- Legend chip and links under the bar.
	local legend = Brand.text(frame, "Legend", "", LobbyStyle.Font.Body, Type.Caption, Color.TextSecondary, {
		Position = UDim2.fromOffset(80, barHeight + 12),
		Size = UDim2.fromOffset(PLATE_WIDTH - 72, 20),
	})
	local link = linkButton(frame, "Link", if key == "Centre" then "Change legend" else "View profile")
	link.Position = UDim2.fromOffset(80, barHeight + 34)
	link.Size = UDim2.fromOffset(120, 20)
	local kick = linkButton(frame, "Kick", "Kick")
	kick.TextColor3 = Color.Danger
	kick.Position = UDim2.fromOffset(200, barHeight + 34)
	kick.Size = UDim2.fromOffset(60, 20)
	kick.Visible = false
	-- Empty slot: + INVITE.
	local invite = Instance.new("TextButton")
	invite.Name = "Invite"
	invite.AutoButtonColor = false
	invite.Text = "+"
	invite.FontFace = LobbyStyle.Font.Label
	invite.TextSize = 42
	invite.TextColor3 = Color.TextPrimary
	invite.BackgroundColor3 = Color.Plate
	invite.BackgroundTransparency = 0.2
	invite.BorderSizePixel = 0
	invite.AnchorPoint = Vector2.new(0.5, 0.5)
	invite.Position = UDim2.fromScale(0.5, 0.5)
	invite.Size = UDim2.fromOffset(62, 62)
	invite.Visible = false
	invite.Parent = frame
	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(1, 0)
	corner.Parent = invite
	local rim = Brand.stroke(invite, Color.TextPrimary, 0.22, 2)
	local tip = Brand.text(invite, "Action", "INVITE", LobbyStyle.Font.Label, 16, Color.TextPrimary, {
		Position = UDim2.new(0.5, -50, 1, 6),
		Size = UDim2.fromOffset(100, 24),
		TextXAlignment = Enum.TextXAlignment.Center,
		TextStrokeTransparency = 0.32,
	})
	tip.Visible = false
	invite.MouseEnter:Connect(function()
		invite.BackgroundTransparency = 0.05
		tip.Visible = true
		rim.Color = Color.Accent
		UiKit.sound("Hover")
	end)
	invite.MouseLeave:Connect(function()
		tip.Visible = false
		rim.Color = Color.TextPrimary
		invite.BackgroundTransparency = 0.2
	end)
	invite.Activated:Connect(function()
		UiKit.sound("Select")
		self._handlers.onInvite()
	end)

	local plate: Plate = {
		frame = frame,
		badge = badge,
		badgeFill = badgeFill,
		badgeTick = tick,
		badgeRing = ring,
		lead = lead,
		name = name,
		underline = underline,
		mic = mic,
		micSlash = slash,
		legend = legend,
		link = link,
		kick = kick,
		invite = invite,
		userId = nil,
	}
	link.Activated:Connect(function()
		if key == "Centre" then
			UiKit.sound("Select")
			self._handlers.onChangeLegend()
		elseif plate.userId then
			pcall(function()
				GuiService:InspectPlayerFromUserId(plate.userId :: number)
			end)
		end
	end)
	kick.Activated:Connect(function()
		if plate.userId then
			self._handlers.onKick(plate.userId)
		end
	end)
	return plate
end

-- Asks once whether a player has voice chat; the answer is cached.
function NamePlates:_voiceOn(userId: number): boolean
	if not LobbyConfig.Voice.ShowMic then
		return false
	end
	if not self._voiceAsked[userId] then
		self._voiceAsked[userId] = true
		task.spawn(function()
			local ok, enabled = pcall(function()
				return game:GetService("VoiceChatService"):IsVoiceEnabledForUserIdAsync(userId)
			end)
			self._voice[userId] = ok and enabled == true
		end)
	end
	return self._voice[userId] == true
end

function NamePlates:_setBadge(plate: Plate, state: string)
	-- state: "none" (hollow), "ready" (filled green + tick), "queued" (accent), "leader" (amber)
	local fill, ring = Color.Plate, Color.Stroke
	local tick = false
	if state == "ready" then
		fill, ring, tick = Color.Success, Color.Success, true
	elseif state == "queued" then
		fill, ring = Color.Accent, Color.Accent
	elseif state == "leader" then
		fill, ring = Color.Plate, Color.Warn
	end
	plate.badgeFill.BackgroundColor3 = fill
	plate.badgeRing.Color = ring
	plate.badgeTick.Visible = tick
	plate.badge.Emblem.Visible = state == "none" or state == "leader"
end

-- slots: Stage.lobbySlots(). scale: the UIScale on the parent. root: the GuiObject whose
-- AbsolutePosition is the origin of the plate coordinates. minY (design px): the plates never
-- reach higher than this, so they stay clear of the tab bar.
function NamePlates:update(slots: { any }, scale: number, root: GuiObject, minY: number?)
	local camera = Workspace.CurrentCamera
	if not camera then
		return
	end
	local origin = root.AbsolutePosition
	local me = Players.LocalPlayer
	local squadMembers = 0
	for _, slot in slots do
		if slot.who then
			squadMembers += 1
		end
	end
	for _, slot in slots do
		local plate = self._plates[slot.key]
		local who: Player? = slot.who
		local preview = slot.preview
		-- World point above the head (or above the empty pedestal).
		local worldPoint
		local crown
		if who and preview and preview.rig then
			local head = preview:head()
			worldPoint = (if head then head.Position else preview.rig:GetPivot().Position)
				+ Vector3.new(0, 1.9, 0)
			if head then
				local top =
					camera:WorldToViewportPoint(head.Position + Vector3.new(0, head.Size.Y * 0.5 + 0.13, 0))
				crown = (top.Y - origin.Y) / scale
				worldPoint = head.Position
			end
		elseif who then
			worldPoint = HangarLayout.world(HangarLayout.Points.LobbySlots[slot.key] + Vector3.new(0, 6.8, 0))
				+ CoastStage.offset
		else
			worldPoint = HangarLayout.world(HangarLayout.Points.LobbySlots[slot.key] + Vector3.new(0, 2.6, 0))
				+ CoastStage.offset
		end
		local screen, onScreen = camera:WorldToViewportPoint(worldPoint)
		if not onScreen or screen.Z <= 0 then
			plate.frame.Visible = false
			continue
		end
		plate.frame.Visible = true
		local x = math.round((screen.X - origin.X) / scale)
		local y = math.round((screen.Y - origin.Y) / scale)
		if crown then
			y = math.round(crown)
		end
		if minY then
			y = math.max(y, minY + PLATE_HEIGHT)
		end
		if who then
			if crown and y - 8 > crown then
				-- Dock beside the hair when the tabs leave too little headroom.
				local width = root.AbsoluteSize.X / scale
				local side = if slot.key == "Right" then -1 else 1
				local offset = PLATE_WIDTH / 2 + 86
				if x + side * offset > width - PLATE_WIDTH / 2 or x + side * offset < PLATE_WIDTH / 2 then
					side = -side
				end
				x = math.clamp(
					x + side * offset,
					PLATE_WIDTH / 2,
					math.max(PLATE_WIDTH / 2, width - PLATE_WIDTH / 2)
				)
			end
			plate.frame.Position = UDim2.fromOffset(x, y - 8)
		else
			plate.frame.Position = UDim2.fromOffset(x, y)
		end
		plate.userId = if who then who.UserId else nil
		local filled = who ~= nil
		plate.invite.Visible = not filled
		plate.frame.Details.Visible = filled
		for _, part in { plate.badge, plate.name.Parent, plate.legend, plate.link } do
			(part :: GuiObject).Visible = filled
		end
		if not filled then
			plate.kick.Visible = false
			continue
		end
		local player = who :: Player
		plate.name.Text = truncate(player.DisplayName)
		local legendId = player:GetAttribute("Legend")
		local legend = if type(legendId) == "string" then Legends.get(legendId) else nil
		plate.legend.Text = if legend
			then string.upper(legend.displayName) .. " · " .. string.upper(legend.class)
			else ""
		local isLeader = player:GetAttribute(A.LobbySquadLeader) == true
		plate.lead.Visible = isLeader
		plate.name.Position = UDim2.fromOffset(if isLeader then 34 else 12, 0)
		local queued = player:GetAttribute(A.Queued) == true
		local ready = player:GetAttribute(A.LobbyReady) == true
		self:_setBadge(
			plate,
			if ready
				then "ready"
				elseif queued then "queued"
				elseif isLeader and squadMembers > 1 then "leader"
				else "none"
		)
		local slotIndex = if slot.key == "Centre" then 1 elseif slot.key == "Left" then 2 else 3
		plate.underline.BackgroundColor3 = Color.Squad[slotIndex]
		-- Mic: only for players with voice; muted if their input is muted.
		local voice = self:_voiceOn(player.UserId)
		plate.mic.Visible = voice
		if voice then
			local input = player:FindFirstChildWhichIsA("AudioDeviceInput")
			plate.micSlash.Visible = input ~= nil and (input :: any).Muted == true
		end
		-- Leader sees Kick on the others.
		plate.kick.Visible = slot.key ~= "Centre" and me:GetAttribute(A.LobbySquadLeader) == true
	end
end

function NamePlates:setVisible(on: boolean)
	self._holder.Visible = on
end

return NamePlates
