--[[
	PingVoice

	Turns ping events into sound, a comms-feed line and (when a voice asset
	exists) a spoken line from the pinger's legend. Never overlaps: one voice
	line at a time per client; a newer enemy line replaces an older location
	line. Voice assets are optional: until Shared.Audio.AudioAssetIds knows a
	`VO_<Legend>_<Key>_<n>` key only the text shows (one Studio warning per key).

	  voice:onAdded(record, isLocalPrediction)
	  voice:onReplied(record, replyUserId, replyKind)
	  voice:onCancelled()
	  voice:onDenied()
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local PingConfig = require(ReplicatedStorage.Shared.Ping.PingConfig)
local PingKinds = require(ReplicatedStorage.Shared.Ping.PingKinds)
local PingLines = require(ReplicatedStorage.Shared.Ping.PingLines)
local AudioEvents = require(ReplicatedStorage.Shared.Audio.AudioEvents)
local UiSounds = require(ReplicatedStorage.Shared.Audio.UiSounds)

local player = Players.LocalPlayer

local PingVoice = {}
PingVoice.__index = PingVoice

local ENEMY_KINDS = { Enemy = true, Heard = true }

function PingVoice.new(feed: any, client: any)
	local self = setmetatable({}, PingVoice)
	self._feed = feed
	self._client = client
	self._random = Random.new()
	self._last = {} :: { [string]: number }
	self._warned = {} :: { [string]: boolean }
	self._playing = nil :: { sound: Sound?, enemy: boolean, untilTime: number }?
	return self
end

local function soundFor(record: any): string
	local kind = record.kind
	if ENEMY_KINDS[kind] then
		return "PingEnemy"
	elseif kind == "Item" or kind == "DeathBox" or kind == "Bin" or kind == "Banner" or kind == "Beacon" then
		return "PingItem"
	end
	return "PingLocation"
end

local function play(name: string)
	UiSounds.play(PingConfig.Sounds[name] or name)
end

local function legendOf(userId: number): string?
	local owner = Players:GetPlayerByUserId(userId)
	local legend = owner and owner:GetAttribute("Legend")
	return if type(legend) == "string" then legend else nil
end

local function nameOf(userId: number): string
	local owner = Players:GetPlayerByUserId(userId)
	return if owner then owner.DisplayName else "Squad"
end

-- Audio assets for voice lines, if the audio system has them.
function PingVoice:_audioId(key: string): string?
	local audio = ReplicatedStorage.Shared:FindFirstChild("Audio")
	local module = audio and audio:FindFirstChild("AudioAssetIds")
	if module and module:IsA("ModuleScript") then
		local ok, ids = pcall(require, module)
		if ok and type(ids) == "table" then
			local value = ids[key]
			if type(value) == "string" and value ~= "" then
				return value
			end
		end
	end
	if RunService:IsStudio() and not self._warned[key] then
		self._warned[key] = true
		-- Quiet by design: one line per key, Studio only.
		print(string.format("[Ping] no voice asset for %s (text line only)", key))
	end
	return nil
end

function PingVoice:_speak(legendId: string?, key: string, index: number, enemy: boolean)
	if self._client.setting(PingConfig.Settings.Voice, true) == false then
		return
	end
	local audioKey = PingLines.audioKey(legendId, key, index)
	local id = self:_audioId(audioKey)
	if not id then
		return
	end
	local current = self._playing
	if current and os.clock() < current.untilTime and not (enemy and not current.enemy) then
		return -- one voice at a time, queue length 1 (dropped)
	end
	if current and current.sound then
		current.sound:Stop()
	end
	local sound = Instance.new("Sound")
	sound.SoundId = id
	sound.Volume = 0.9
	sound.Parent = player:FindFirstChildOfClass("PlayerGui")
	sound:Play()
	self._playing = { sound = sound, enemy = enemy, untilTime = os.clock() + 3 }
	sound.Ended:Connect(function()
		sound:Destroy()
	end)
end

function PingVoice:_line(userId: number, key: string, item: string?, quiet: boolean?, enemy: boolean)
	local legend = legendOf(userId)
	local lastKey = tostring(userId) .. key
	local line, index = PingLines.pick(legend, key, self._random, self._last[lastKey])
	if not line or not index then
		return
	end
	self._last[lastKey] = index
	self._feed:add(userId, nameOf(userId), PingLines.format(line, item))
	if not quiet then
		self:_speak(legend, key, index, enemy)
	end
end

function PingVoice:onAdded(record: any, isLocalPrediction: boolean)
	if self._client.isMuted(record.ownerUserId) then
		return
	end
	if record.localOnly then
		return
	end
	play(if record.quiet then "PingReply" else soundFor(record))
	AudioEvents.emit("Ping", {
		kind = record.kind,
		ownerUserId = record.ownerUserId,
		isLocal = isLocalPrediction or record.ownerUserId == player.UserId,
	})
	if record.ownerUserId == 0 then
		return
	end
	local kind = PingKinds.List[record.kind]
	local key = PingLines.keyFor(record.kind, record.category)
	self:_line(record.ownerUserId, key, record.label, record.quiet, kind ~= nil and kind.slot == "Enemy")
end

function PingVoice:onReplied(_record: any, replyUserId: number, replyKind: string?)
	if self._client.isMuted(replyUserId) or not replyKind then
		return
	end
	play("PingReply")
	self:_line(replyUserId, replyKind, nil, false, false)
end

function PingVoice:onCancelled()
	play("PingCancel")
end

function PingVoice:onDenied()
	play("PingDenied")
end

function PingVoice:playWheel(name: string)
	play(name)
end

return PingVoice
