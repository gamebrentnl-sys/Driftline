--[[
	TrainingPanel

	The training-range bench, opened with N (outside live matches only):
	  - attachments: pick per slot for the weapon in hand. The request goes to
	    the server, which checks it and answers; the panel shows what the
	    server applied.
	  - accuracy: shots (pellets), server-confirmed hits, accuracy, headshot
	    rate and damage since the last reset. Only confirmed hits count.
	  - debug (Studio only): weapon state, spread, spray index, ping and how
	    many shots or hits the server refused.

	While the panel is open the mouse is free (a modal button), so you can click.
	Listens to WeaponEvents; never changes weapon state itself.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")

local GunplayConfig = require(ReplicatedStorage.Shared.Gunplay.GunplayConfig)
local Attachments = require(ReplicatedStorage.Shared.Gunplay.Attachments)
local MatchShared = require(ReplicatedStorage.Shared.Match.MatchShared)
local HudStyle = require(script.Parent.Parent.Hud.HudStyle)
local UiTheme = require(game:GetService("ReplicatedStorage").Shared.Ui.UiTheme)
local WeaponEvents = require(script.Parent.WeaponEvents)

local COLORS = HudStyle.Colors
local TOGGLE_KEY = Enum.KeyCode.N
local ROW_HEIGHT = 26

local TrainingPanel = {}
TrainingPanel.__index = TrainingPanel

function TrainingPanel.new(gunplay)
	local self = setmetatable({}, TrainingPanel)
	self._gunplay = gunplay
	self._player = Players.LocalPlayer
	self._open = false
	self._connections = {}
	self._rows = {}
	self:resetStats()

	local gui = HudStyle.screenGui(self._player, "DriftlineTraining", UiTheme.Layer.Overlay, true)
	self._gui = gui
	local panel = HudStyle.panel(gui, {
		Name = "Bench",
		AnchorPoint = Vector2.new(0, 0.5),
		Position = UDim2.new(0, HudStyle.Margin, 0.5, 0),
		Size = UDim2.fromOffset(330, 420),
		Visible = false,
	})
	self._panel = panel
	-- Frees the mouse while the bench is open.
	local modal = Instance.new("TextButton")
	modal.Name = "Modal"
	modal.Modal = true
	modal.BackgroundTransparency = 1
	modal.Text = ""
	modal.Size = UDim2.fromOffset(0, 0)
	modal.Parent = panel

	HudStyle.text(panel, {
		Position = UDim2.fromOffset(14, 8),
		Size = UDim2.new(1, -28, 0, 22),
		TextSize = 18,
		TextXAlignment = Enum.TextXAlignment.Left,
		FontFace = HudStyle.font(Enum.FontWeight.Bold),
		Text = "TRAINING BENCH  ·  N to close",
	})
	self._weaponText = HudStyle.text(panel, {
		Position = UDim2.fromOffset(14, 32),
		Size = UDim2.new(1, -28, 0, 18),
		TextSize = 14,
		TextColor3 = COLORS.Accent,
		TextXAlignment = Enum.TextXAlignment.Left,
	})
	self._slotList = HudStyle.frame(panel, {
		Position = UDim2.fromOffset(14, 56),
		Size = UDim2.new(1, -28, 0, ROW_HEIGHT * #Attachments.Slots),
		BackgroundTransparency = 1,
	})
	self._statsText = HudStyle.text(panel, {
		Position = UDim2.fromOffset(14, 56 + ROW_HEIGHT * #Attachments.Slots + 12),
		Size = UDim2.new(1, -28, 0, 110),
		TextSize = 14,
		FontFace = HudStyle.MonoFont,
		TextXAlignment = Enum.TextXAlignment.Left,
		TextYAlignment = Enum.TextYAlignment.Top,
	})
	local reset = Instance.new("TextButton")
	reset.Name = "ResetStats"
	reset.Position = UDim2.new(1, -104, 0, 56 + ROW_HEIGHT * #Attachments.Slots + 12)
	reset.Size = UDim2.fromOffset(90, 22)
	reset.BackgroundColor3 = COLORS.PanelLight
	reset.BorderSizePixel = 0
	reset.TextColor3 = COLORS.Text
	reset.FontFace = HudStyle.font(Enum.FontWeight.Bold)
	reset.TextSize = 13
	reset.Text = "RESET"
	reset.Parent = panel
	reset.Activated:Connect(function()
		self:resetStats()
	end)
	self._debugText = HudStyle.text(panel, {
		AnchorPoint = Vector2.new(0, 1),
		Position = UDim2.new(0, 14, 1, -10),
		Size = UDim2.new(1, -28, 0, 70),
		TextSize = 12,
		FontFace = HudStyle.MonoFont,
		TextColor3 = COLORS.TextDim,
		TextXAlignment = Enum.TextXAlignment.Left,
		TextYAlignment = Enum.TextYAlignment.Bottom,
		Visible = RunService:IsStudio(),
	})

	for i, slot in Attachments.Slots do
		self._rows[slot] = self:_makeRow(slot, i)
	end
	return self
end

function TrainingPanel:_makeRow(slot: string, index: number)
	local row = HudStyle.frame(self._slotList, {
		Position = UDim2.fromOffset(0, (index - 1) * ROW_HEIGHT),
		Size = UDim2.new(1, 0, 0, ROW_HEIGHT - 4),
		BackgroundColor3 = COLORS.Empty,
		BackgroundTransparency = 0.4,
	})
	HudStyle.text(row, {
		Position = UDim2.fromOffset(8, 0),
		Size = UDim2.new(0, 70, 1, 0),
		TextSize = 13,
		TextColor3 = COLORS.TextDim,
		TextXAlignment = Enum.TextXAlignment.Left,
		Text = string.upper(slot),
	})
	local value = HudStyle.text(row, {
		Position = UDim2.fromOffset(80, 0),
		Size = UDim2.new(1, -140, 1, 0),
		TextSize = 14,
		TextXAlignment = Enum.TextXAlignment.Left,
	})
	local function button(text: string, x: number, step: number)
		local b = Instance.new("TextButton")
		b.AnchorPoint = Vector2.new(1, 0.5)
		b.Position = UDim2.new(1, x, 0.5, 0)
		b.Size = UDim2.fromOffset(24, ROW_HEIGHT - 8)
		b.BackgroundColor3 = COLORS.PanelLight
		b.BorderSizePixel = 0
		b.TextColor3 = COLORS.Text
		b.FontFace = HudStyle.font(Enum.FontWeight.Bold)
		b.TextSize = 14
		b.Text = text
		b.Parent = row
		b.Activated:Connect(function()
			self:_cycle(slot, step)
		end)
		return b
	end
	local prev = button("<", -32, -1)
	local nextButton = button(">", -4, 1)
	return { row = row, value = value, buttons = { prev, nextButton } }
end

-- Next/previous option for a slot (including "none") on the weapon in hand.
function TrainingPanel:_cycle(slot: string, step: number)
	local weaponId = self._gunplay:debugSnapshot().weaponId
	if not weaponId then
		return
	end
	local options = Attachments.optionsFor(weaponId, slot)
	if #options == 0 then
		return
	end
	local selection = self._gunplay:attachmentsOf(weaponId)
	local current = table.find(options, selection[slot]) or 0
	local index = (current + step) % (#options + 1) -- 0 = none
	selection[slot] = if index == 0 then nil else options[index]
	self._gunplay:requestAttachments(weaponId, selection)
end

function TrainingPanel:resetStats()
	self._stats = { pellets = 0, hits = 0, headshots = 0, damage = 0, kills = 0, rejected = 0 }
end

function TrainingPanel:_allowed(): boolean
	return self._player:GetAttribute(MatchShared.PlayerAttributes.MatchAlive) ~= true
end

function TrainingPanel:setOpen(open: boolean)
	self._open = open and self:_allowed()
	self._panel.Visible = self._open
	-- Clicking the bench must not fire the gun.
	self._gunplay:setInputBlocked("TrainingBench", self._open)
end

function TrainingPanel:_refresh()
	local snapshot = self._gunplay:debugSnapshot()
	local weaponId = snapshot.weaponId
	local weapon = weaponId and GunplayConfig.Weapons[weaponId]
	self._weaponText.Text = if weapon then string.upper(weapon.DisplayName) else "-"
	local selection = snapshot.attachments or {}
	for slot, entry in self._rows do
		local options = if weaponId then Attachments.optionsFor(weaponId, slot) else {}
		local fits = #options > 0
		local chosen = selection[slot]
		entry.value.Text = if not fits
			then "—"
			elseif chosen and Attachments.Catalogue[chosen] then Attachments.Catalogue[chosen].DisplayName
			else "none"
		entry.value.TextColor3 = if fits then COLORS.Text else COLORS.TextDim
		for _, b in entry.buttons do
			b.Visible = fits
		end
	end

	local s = self._stats
	local accuracy = if s.pellets > 0 then s.hits / s.pellets * 100 else 0
	local headRate = if s.hits > 0 then s.headshots / s.hits * 100 else 0
	self._statsText.Text = string.format(
		"shots    %d\nhits     %d\naccuracy %.1f %%\nheadshot %.1f %%\ndamage   %d\nknocks   %d",
		s.pellets,
		s.hits,
		accuracy,
		headRate,
		math.floor(s.damage + 0.5),
		s.kills
	)

	if self._debugText.Visible then
		local ok, ping = pcall(function()
			return self._player:GetNetworkPing()
		end)
		self._debugText.Text = string.format(
			"state %s  ammo %d/%d\nspread %.2f°  spray #%d  ads %.2f\nping %d ms  refused %d",
			snapshot.state,
			snapshot.ammo,
			snapshot.magSize,
			snapshot.spread,
			snapshot.sprayIndex,
			snapshot.ads,
			if ok and type(ping) == "number" then math.floor(ping * 1000) else -1,
			s.rejected
		)
	end
end

function TrainingPanel:start()
	table.insert(
		self._connections,
		WeaponEvents.connect("Fire", function(data)
			local weapon = GunplayConfig.Weapons[data.weaponId]
			self._stats.pellets += if weapon then weapon.Pellets else 1
		end)
	)
	table.insert(
		self._connections,
		WeaponEvents.connect("HitConfirmed", function(data)
			for _, confirm in data.confirms do
				if not confirm.deployable then
					self._stats.hits += 1
					self._stats.damage += confirm.damage
					self._stats.headshots += if confirm.headshot then 1 else 0
					self._stats.kills += if confirm.killed then 1 else 0
				end
			end
		end)
	)
	table.insert(
		self._connections,
		WeaponEvents.connect("Rejected", function(data)
			self._stats.rejected += data.count or 1
		end)
	)
	table.insert(
		self._connections,
		UserInputService.InputBegan:Connect(function(input, gameProcessed)
			if not gameProcessed and input.KeyCode == TOGGLE_KEY then
				self:setOpen(not self._open)
			end
		end)
	)
	table.insert(
		self._connections,
		self._player:GetAttributeChangedSignal(MatchShared.PlayerAttributes.MatchAlive):Connect(function()
			if not self:_allowed() then
				self:setOpen(false)
			end
		end)
	)
	table.insert(
		self._connections,
		RunService.Heartbeat:Connect(function()
			if self._open then
				self:_refresh()
			end
		end)
	)
end

function TrainingPanel:destroy()
	for _, connection in self._connections do
		if typeof(connection) == "RBXScriptConnection" then
			connection:Disconnect()
		elseif type(connection) == "function" then
			connection()
		end
	end
	self._gui:Destroy()
end

return TrainingPanel
