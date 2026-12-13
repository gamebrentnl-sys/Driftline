--[[
	WeaponAudio (client)

	Local weapon sounds (first person) and other players' gunfire (3D).

	Local: listens to the gunplay WeaponEvents bus when it exists
	(src/client/Gunplay/WeaponEvents.luau) and, as a fallback, to
	Shared.Audio.AudioEvents. Reload sounds follow gunplay's ReloadMarker
	events (MagOut / MagIn / Charge), so they stay in sync with the animation;
	without markers the SoundLibrary timeline is used.

	Local shot = close layer (flat, right in your ears) + a tail chosen by
	indoor/outdoor (restarted per shot, so a burst ends with one tail) +
	a short duck of ambience and music.

	Remote shots come from the ShotFired remote (listen only):
	  near:  <Weapon>.Fire at the muzzle, 3D, occluded through walls
	  far:   <Weapon>.Far (dark crack with terrain echoes) beyond Distant.Start
	  both blend in the overlap zone; per-shooter rate limit so a 1000 RPM SMG
	  at range doesn't fill the voice pool.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local AudioConfig = require(ReplicatedStorage.Shared.Audio.AudioConfig)
local AudioEvents = require(ReplicatedStorage.Shared.Audio.AudioEvents)
local SoundLibrary = require(ReplicatedStorage.Shared.Audio.SoundLibrary)
local GunplayNet = require(ReplicatedStorage.Shared.Gunplay.GunplayNet)
local AudioEngine = require(script.Parent.AudioEngine)

local WeaponAudio = {}

local reloadTimeline: { thread }? = nil
local reloadHasMarkers = false
local lastRemoteShot: { [Player]: number } = {}

local function cancelTimeline()
	if reloadTimeline then
		for _, thread in reloadTimeline do
			pcall(task.cancel, thread)
		end
		reloadTimeline = nil
	end
end

local function cueExists(name: string): boolean
	return SoundLibrary.get(name) ~= nil
end

-- ─── local weapon ───────────────────────────────────────────────────────────

local function onFire(data)
	local weaponId = data.weaponId
	if not weaponId or not cueExists(weaponId .. ".FireLocal") then
		return
	end
	AudioEngine.play(weaponId .. ".FireLocal")
	local indoor = AudioEngine.indoorAmount() > 0.5
	AudioEngine.play(if indoor then "Weapon.TailIndoor" else "Weapon.TailOutdoor")
	AudioEngine.duck(AudioConfig.Ducking.OnLocalFire)
	local spec = SoundLibrary.Weapons[weaponId]
	if spec and spec.pumpAfterShot and not data.lastRound then
		task.delay(spec.pumpAfterShot, function()
			AudioEngine.play(weaponId .. ".Pump", { volume = 0.9 })
		end)
	end
end

local function onReloadStart(data)
	cancelTimeline()
	local weaponId = data.weaponId
	local spec = weaponId and SoundLibrary.Weapons[weaponId]
	if not spec then
		return
	end
	if reloadHasMarkers then
		-- Gunplay sends MagOut/MagIn/Charge itself. The shotgun's shell
		-- inserts have no markers, so they still come from the timeline.
		if weaponId ~= "Breaker" then
			return
		end
	end
	local duration = data.duration or 2
	reloadTimeline = {}
	for _, stepInfo in spec.reload do
		if stepInfo.emptyOnly and not data.empty then
			continue
		end
		if reloadHasMarkers and not string.find(stepInfo.cue, "ShellInsert") then
			continue
		end
		table.insert(
			reloadTimeline :: { thread },
			task.delay(stepInfo.at * duration, function()
				AudioEngine.play(stepInfo.cue)
			end)
		)
	end
end

local function onReloadMarker(data)
	local weaponId = data.weaponId
	local marker = data.marker
	if not weaponId or type(marker) ~= "string" or marker == "Done" then
		return
	end
	if weaponId == "Breaker" then
		-- Shotgun: MagIn = last shell (timeline plays them), Charge = pump.
		if marker == "Charge" then
			AudioEngine.play("Breaker.Pump")
		end
		return
	end
	local cue = weaponId .. "." .. marker
	if cueExists(cue) then
		AudioEngine.play(cue)
	end
end

-- Viewmodel clip events (Shared.Gunplay.Clips). MagRelease, MagSeat, ChargePull, EquipReady and
-- InspectTurn are already covered by gunplay's reload markers and the Equip/InspectStart events,
-- so only the extra beats play here, quieter than the main ones.
local CLIP_CUES = {
	MagSlap = { part = "MagIn", volume = 0.35 },
	ChargeRelease = { part = "Charge", volume = 0.5 },
	InspectMagTap = { part = "MagOut", volume = 0.3 },
	InspectFlip = { cue = "Weapon.Equip3D", volume = 0.6 },
}

local function onClipEvent(data)
	local entry = type(data) == "table" and CLIP_CUES[data.name]
	if not entry then
		return
	end
	local cue = entry.cue
	if not cue and type(data.weaponId) == "string" then
		cue = data.weaponId .. "." .. entry.part
	end
	if cue and cueExists(cue) then
		AudioEngine.play(cue, { volume = entry.volume })
	end
end

local function onEquip()
	cancelTimeline()
	AudioEngine.play("Weapon.Equip")
end

local function bindLocal()
	AudioEvents.on("WeaponClipEvent", onClipEvent)
	local gunplayFolder = script.Parent.Parent:FindFirstChild("Gunplay")
	local weaponEventsModule = gunplayFolder and gunplayFolder:FindFirstChild("WeaponEvents")
	if weaponEventsModule and weaponEventsModule:IsA("ModuleScript") then
		local ok, WeaponEvents = pcall(require, weaponEventsModule)
		if ok and type(WeaponEvents) == "table" and WeaponEvents.connect then
			reloadHasMarkers = true
			WeaponEvents.connect("Fire", onFire)
			WeaponEvents.connect("ReloadStart", onReloadStart)
			WeaponEvents.connect("ReloadMarker", onReloadMarker)
			WeaponEvents.connect("ReloadInterrupted", cancelTimeline)
			WeaponEvents.connect("Equip", onEquip)
			WeaponEvents.connect("Empty", function()
				AudioEngine.play("Weapon.DryFire")
			end)
			WeaponEvents.connect("FireModeChanged", function()
				AudioEngine.play("Weapon.FireMode")
			end)
			WeaponEvents.connect("InspectStart", function()
				AudioEngine.play("Weapon.Inspect")
			end)
			return
		end
	end
	-- Fallback: gunplay without WeaponEvents emits through AudioEvents.
	AudioEvents.on("WeaponFire", onFire)
	AudioEvents.on("WeaponReload", onReloadStart)
	AudioEvents.on("WeaponReloadCancel", cancelTimeline)
	AudioEvents.on("WeaponEquip", onEquip)
	AudioEvents.on("WeaponDryFire", function()
		AudioEngine.play("Weapon.DryFire")
	end)
	AudioEvents.on("WeaponFireMode", function()
		AudioEngine.play("Weapon.FireMode")
	end)
end

-- ─── remote gunfire ─────────────────────────────────────────────────────────

local function onRemoteShot(shooter: Player, weaponId: any, origin: any)
	if shooter == Players.LocalPlayer or type(weaponId) ~= "string" or typeof(origin) ~= "Vector3" then
		return
	end
	if not cueExists(weaponId .. ".Fire") then
		return
	end
	local now = os.clock()
	if now - (lastRemoteShot[shooter] or 0) < AudioConfig.Weapons.RemoteMinInterval then
		return
	end
	lastRemoteShot[shooter] = now

	local distance = (origin - AudioEngine.listenerPosition()).Magnitude
	local ignore = shooter.Character
	if distance < AudioConfig.Distant.SkipCloseBeyond then
		AudioEngine.play(weaponId .. ".Fire", {
			position = origin,
			ignore = ignore,
			volume = AudioConfig.Weapons.RemoteVolume,
			source = shooter,
		})
	end
	if distance > AudioConfig.Distant.Start then
		-- Sound travels ~343 m/s; at 0.33 m/stud a 600-stud shot lands ~0.6 s later.
		local delay = math.min(distance * 0.33 / 343, 1.5)
		task.delay(delay, function()
			AudioEngine.play(weaponId .. ".Far", { position = origin, ignore = ignore, source = shooter })
		end)
	end
end

function WeaponAudio.start()
	bindLocal()
	task.spawn(function()
		local ok, remotes = pcall(GunplayNet.get)
		if ok and remotes and remotes.ShotFired then
			remotes.ShotFired.OnClientEvent:Connect(onRemoteShot)
		else
			warn("[Audio] gunplay remotes not found; remote gunfire is silent")
		end
	end)
	Players.PlayerRemoving:Connect(function(player)
		lastRemoteShot[player] = nil
	end)
end

return WeaponAudio
