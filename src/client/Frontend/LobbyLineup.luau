--[[
	LobbyLineup

	The squad lineup of the main lobby (spec 11, 6.4): you stand in the centre, your
	lobby squadmates left and right, each as a local copy of their real character in
	their legend's armour (HeroPreview does the dressing), with an idle layer, a
	ready gesture and a lock-in pose.

	Stage owns it: Stage.show("Lobby") creates one, Stage calls update() a few
	times a second and step() every frame, and destroy() on hide. Everything it
	builds is local to this client.

	Rules:
	  - A slot is rebuilt only when its member, legend or character changes
	    (signature check), never every frame.
	  - A squadmate whose character has not streamed in after
	    LobbyConfig.Lineup.MissingRigTimeout seconds is shown as a grey silhouette; the
	    real rig replaces it as soon as the character exists (retry every MissingRigRetry).
	  - At most three rigs.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local HangarLayout = require(ReplicatedStorage.Shared.Frontend.HangarLayout)
local LegendPresentation = require(ReplicatedStorage.Shared.Frontend.LegendPresentation)
local LineupMath = require(ReplicatedStorage.Shared.Lobby.LineupMath)
local LobbyConfig = require(ReplicatedStorage.Shared.Lobby.LobbyConfig)
local MatchShared = require(ReplicatedStorage.Shared.Match.MatchShared)
local CoastStage = require(script.Parent.CoastStage)
local HeroPreview = require(script.Parent.HeroPreview)

local player = Players.LocalPlayer
local A = MatchShared.PlayerAttributes

local SLOT_KEYS = { "Centre", "Left", "Right" }

type Slot = {
	key: string,
	userId: number?,
	who: Player?,
	signature: string,
	preview: any?,
	missingSince: number?,
	silhouettePending: boolean,
	lastRetry: number,
	ready: boolean,
}

local LobbyLineup = {}
LobbyLineup.__index = LobbyLineup

function LobbyLineup.new(parent: Instance)
	local self = setmetatable({}, LobbyLineup)
	self._parent = parent
	self._deck = CoastStage.new(parent)
	self._slots = {} :: { [string]: Slot }
	for _, key in SLOT_KEYS do
		self._slots[key] = {
			key = key,
			userId = nil,
			who = nil,
			signature = "",
			preview = nil,
			missingSince = nil,
			silhouettePending = false,
			lastRetry = 0,
			ready = false,
		}
	end
	self._clock = 0
	self._locked = false
	self._destroyed = false
	return self
end

-- The squad as the lineup shows it: user ids of every lobby squadmate in this server.
local function squadMembers(): ({ number }, number?)
	local mine = player:GetAttribute(A.LobbySquadId)
	local ids = { player.UserId }
	local leader: number? = if player:GetAttribute(A.LobbySquadLeader) == true then player.UserId else nil
	if type(mine) == "number" and mine > 0 then
		for _, other in Players:GetPlayers() do
			if other ~= player and other:GetAttribute(A.LobbySquadId) == mine then
				table.insert(ids, other.UserId)
				if other:GetAttribute(A.LobbySquadLeader) == true then
					leader = other.UserId
				end
			end
		end
	end
	return ids, leader
end

local function legendOf(who: Player): string
	local id = who:GetAttribute("Legend")
	return if type(id) == "string" then id else ""
end

function LobbyLineup:_feet(key: string): CFrame
	local position = HangarLayout.Points.LobbySlots[key]
	local yaw = HangarLayout.LobbyYaw[key]
	return HangarLayout.worldCFrame(CFrame.new(position) * CFrame.Angles(0, math.rad(yaw), 0))
		+ CoastStage.offset
end

function LobbyLineup:_clearSlot(slot: Slot)
	if slot.preview then
		slot.preview:destroy()
		slot.preview = nil
	end
	slot.userId = nil
	slot.who = nil
	slot.signature = ""
	slot.missingSince = nil
	slot.silhouettePending = false
	slot.ready = false
end

function LobbyLineup:_fillSlot(slot: Slot, who: Player, signature: string)
	self:_clearSlot(slot)
	slot.userId = who.UserId
	slot.who = who
	slot.signature = signature
	slot.ready = who:GetAttribute(A.LobbyReady) == true
	local preview = HeroPreview.new(self._parent, self:_feet(slot.key), legendOf(who), who)
	-- Everybody gets their own idle seed so the three never move in sync.
	preview:setLobbyIdle(who.UserId + #slot.key * 31)
	local look = LegendPresentation.get(legendOf(who))
	preview:setPose(look.pose)
	preview:setLock(self._locked)
	slot.preview = preview
	if not preview.rig then
		slot.missingSince = self._clock
	end
end

-- Silhouette stand-in for a mate whose character is not here yet.
function LobbyLineup:_spawnSilhouette(slot: Slot)
	if slot.silhouettePending or not slot.preview then
		return
	end
	slot.silhouettePending = true
	local userId = slot.userId
	task.spawn(function()
		local model = HeroPreview.makeSilhouette()
		slot.silhouettePending = false
		-- The slot may have changed while the rig was being made.
		if self._destroyed or not model or slot.userId ~= userId or not slot.preview then
			if model then
				model:Destroy()
			end
			return
		end
		if not slot.preview.rig then
			slot.preview:setSource(model)
		end
		model:Destroy()
	end)
end

-- Reads the squad and the attributes; call a few times a second.
function LobbyLineup:update()
	local ids, leader = squadMembers()
	local order = LineupMath.order(player.UserId, ids, leader)
	local wanted = { Centre = order.centre, Left = order.left, Right = order.right }
	local match = ReplicatedStorage:FindFirstChild(MatchShared.FOLDER_NAME)
	local starting = match ~= nil and match:GetAttribute(MatchShared.QueueAttributes.State) == "Starting"
	local lock = starting and player:GetAttribute(A.Queued) == true
	for _, key in SLOT_KEYS do
		local slot = self._slots[key]
		local userId = wanted[key]
		local who = if userId then Players:GetPlayerByUserId(userId) else nil
		if not who then
			if slot.userId then
				self:_clearSlot(slot)
			end
			continue
		end
		local hasCharacter = who.Character ~= nil and who.Character:FindFirstChildOfClass("Humanoid") ~= nil
		local signature =
			string.format("%d:%s:%s", who.UserId, legendOf(who), if hasCharacter then "c" else "n")
		if slot.signature ~= signature then
			-- Same person getting their character is a rebuild of the rig only (keeps the gestures).
			self:_fillSlot(slot, who, signature)
		end
		local preview = slot.preview
		if preview then
			if not preview.rig then
				local missing = slot.missingSince or self._clock
				slot.missingSince = missing
				if self._clock - missing >= LobbyConfig.Lineup.MissingRigTimeout then
					self:_spawnSilhouette(slot)
				end
				if hasCharacter and self._clock - slot.lastRetry >= LobbyConfig.Lineup.MissingRigRetry then
					slot.lastRetry = self._clock
					preview:rebuild()
				end
			end
			local ready = who:GetAttribute(A.LobbyReady) == true
			if ready ~= slot.ready then
				slot.ready = ready
				preview:playGesture(if ready then "ReadyOn" else "ReadyOff")
			end
			preview:setLock(lock and who:GetAttribute(A.Queued) == true)
		end
	end
	self._locked = lock
end

function LobbyLineup:step(dt: number)
	local camera = workspace.CurrentCamera
	if camera then
		CoastStage.fit(self._deck, camera)
	end
	self._clock += dt
	for _, key in SLOT_KEYS do
		local preview = self._slots[key].preview
		if preview then
			preview:step(dt)
		end
	end
end

-- The centre rig (you), or nil while it is not built.
function LobbyLineup:centre(): any
	return self._slots.Centre.preview
end

-- Feet-to-head height of your rig, for the framing.
function LobbyLineup:centreHeight(): number
	local preview = self._slots.Centre.preview
	return if preview then preview:height() else 5.5
end

-- The three slots in order Left, Centre, Right for the name plates:
-- { key, userId?, who?, preview?, ready }.
function LobbyLineup:slots(): { any }
	local list = {}
	for _, key in { "Left", "Centre", "Right" } do
		local slot = self._slots[key]
		table.insert(
			list,
			{ key = key, userId = slot.userId, who = slot.who, preview = slot.preview, ready = slot.ready }
		)
	end
	return list
end

-- Rigs by slot key, for name plates: { Centre = preview?, Left = ..., Right = ... }.
function LobbyLineup:previews(): { [string]: any }
	local list = {}
	for _, key in SLOT_KEYS do
		list[key] = self._slots[key].preview
	end
	return list
end

function LobbyLineup:destroy()
	self._deck:Destroy()
	self._destroyed = true
	for _, key in SLOT_KEYS do
		self:_clearSlot(self._slots[key])
	end
end

return LobbyLineup
