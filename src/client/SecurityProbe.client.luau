--[[
	SecurityProbe (Studio only)

	A defensive test for our own server: when Workspace has the boolean
	attribute DriftlineSecurityTests = true and the game runs in Studio, this
	client sends malformed, impossible and too-fast requests to every
	client-to-server remote, then prints what came back. The server's Output
	shows a "[Security] refused ..." (or "[Gunplay] rejected ...") line for each
	kind it refused.

	It never runs in a live server (RunService:IsStudio() is false there) and
	only talks to Driftline's own remotes. Procedure and expected results:
	docs/NETWORK_SECURITY.md, "Studio test procedure".
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

if not RunService:IsStudio() or Workspace:GetAttribute("DriftlineSecurityTests") ~= true then
	return
end

local player = Players.LocalPlayer
local NAN = 0 / 0

local function log(text: string)
	print("[SecurityProbe] " .. text)
end

-- Wait for a character and the remotes.
local character = player.Character or player.CharacterAdded:Wait()
character:WaitForChild("HumanoidRootPart")
task.wait(5) -- let spawn grace and the legend setup finish

local abilityFolder = ReplicatedStorage:WaitForChild("AbilityRemotes", 10)
local gunplayFolder = ReplicatedStorage:WaitForChild("GunplayRemotes", 10)
local matchFolder = ReplicatedStorage:WaitForChild("DriftlineMatch", 10)

-- ─── Abilities ──────────────────────────────────────────────────────────────
if abilityFolder then
	local request = abilityFolder:WaitForChild("Request") :: RemoteEvent
	local result = abilityFolder:WaitForChild("Result") :: RemoteEvent
	local debugRemote = abilityFolder:WaitForChild("Debug") :: RemoteEvent

	local replies: { [number]: { ok: boolean, reason: string? } } = {}
	local connection = result.OnClientEvent:Connect(function(id, ok, reason)
		if type(id) == "number" and id >= 900000 then
			replies[id] = { ok = ok, reason = reason }
		end
	end)

	-- Malformed: expect no reply at all.
	request:FireServer("Tactical", NAN, {})
	request:FireServer("NotASlot", 900001, {})
	request:FireServer("Tactical", 900002, "not a table")
	-- Bad aim: expect a "Bad aim" reply.
	request:FireServer("Tactical", 900003, { origin = Vector3.new(NAN, 0, 0), direction = Vector3.zAxis })
	request:FireServer("Tactical", 900004, { origin = Vector3.new(1e5, 0, 0), direction = Vector3.zAxis })
	task.wait(1)
	-- Flood: 30 requests in one frame. The bucket holds 8, so expect about 22 "Too fast".
	for i = 1, 30 do
		request:FireServer("Ultimate", 900100 + i, {
			origin = Vector3.new(NAN, 0, 0), -- still "Bad aim" if it gets through, so nothing is cast
			direction = Vector3.zAxis,
		})
	end
	task.wait(1.5)

	log(
		string.format(
			"malformed requests answered: %d (expect 0)",
			(if replies[900001] then 1 else 0) + (if replies[900002] then 1 else 0)
		)
	)
	local bad3 = replies[900003]
	local bad4 = replies[900004]
	log(string.format("NaN aim -> %s (expect Bad aim)", if bad3 then tostring(bad3.reason) else "no reply"))
	log(string.format("far aim -> %s (expect Bad aim)", if bad4 then tostring(bad4.reason) else "no reply"))
	local tooFast, other = 0, 0
	for i = 1, 30 do
		local reply = replies[900100 + i]
		if reply and reply.reason == "Too fast" then
			tooFast += 1
		elseif reply then
			other += 1
		end
	end
	log(string.format("flood of 30: %d Too fast, %d handled (expect about 22 and 8)", tooFast, other))
	connection:Disconnect()

	-- Debug remote flood (rate limited to a burst of 4).
	local before = player:GetAttribute("Legend")
	for _ = 1, 20 do
		debugRemote:FireServer("SelectLegend", if before then before else "Kestrel")
	end
	debugRemote:FireServer("SelectLegend", string.rep("x", 5000))
	debugRemote:FireServer({ "not", "a", "string" })
	log("sent 22 bad legend-select requests (server Output: rate limit lines)")
end

-- ─── Match remote ───────────────────────────────────────────────────────────
if matchFolder then
	local remote = matchFolder:WaitForChild("MatchRemote") :: RemoteEvent
	remote:FireServer(12345)
	remote:FireServer({ "Jump" })
	remote:FireServer("TeleportMe")
	for _ = 1, 10 do
		remote:FireServer("BreakOff")
	end
	log("sent malformed and flooded match requests (server Output: unknown request / too fast)")

	-- Squad and legend select requests with forged arguments.
	task.wait(0.3)
	remote:FireServer("PickLegend", "Kestrel") -- out of legend select
	task.wait(0.3)
	remote:FireServer("PickLegend", string.rep("x", 500))
	task.wait(0.3)
	remote:FireServer("PickLegend", { "Kestrel" })
	task.wait(0.3)
	remote:FireServer("Invite", player.UserId) -- yourself
	task.wait(0.3)
	remote:FireServer("Invite", 0 / 0) -- NaN
	task.wait(0.3)
	remote:FireServer("Invite", -5)
	task.wait(0.3)
	remote:FireServer("AcceptInvite", 987654321) -- nobody
	task.wait(0.3)
	remote:FireServer("SetFill", "yes")
	task.wait(0.3)
	remote:FireServer("Jump", "extra argument")
	task.wait(0.3)
	remote:FireServer("SpectateNext", 5) -- not 1 / -1
	task.wait(0.3)
	remote:FireServer("SpectateNext", 1) -- while alive: ignored
	task.wait(0.3)
	remote:FireServer("LeaveMatch", { 1 })
	task.wait(0.3)
	remote:FireServer("LeaveMatch") -- while alive: ignored
	for i = 1, 100 do
		remote:FireServer("Invite", 1000 + i)
	end
	log(
		"sent forged squad / legend requests and 100 invites (server Output: refused ... bad legend id / invite flood)"
	)
end

-- ─── Gunplay (validated by the gunplay server; logs '[Gunplay] rejected') ───
if gunplayFolder then
	local fire = gunplayFolder:WaitForChild("Fire") :: RemoteEvent
	local hit = gunplayFolder:WaitForChild("Hit") :: RemoteEvent
	local equip = gunplayFolder:WaitForChild("Equip") :: RemoteEvent
	local reload = gunplayFolder:WaitForChild("Reload") :: RemoteEvent
	local head = character:FindFirstChild("Head") :: BasePart?
	local origin = if head then head.Position else Vector3.zero
	local now = Workspace:GetServerTimeNow()

	equip:FireServer({ "table" })
	equip:FireServer("NoSuchWeapon")
	reload:FireServer(NAN)
	-- Wrong pellet count, non-unit direction, far muzzle, future fire time.
	fire:FireServer("Kestrel", 1, now, origin, {})
	fire:FireServer("Kestrel", 2, now, origin, { Vector3.new(0, 0, -5) })
	fire:FireServer("Kestrel", 3, now, origin + Vector3.new(0, 500, 0), { Vector3.new(0, 0, -1) })
	fire:FireServer("Kestrel", 4, now + 10, origin, { Vector3.new(0, 0, -1) })
	-- Hits for shots that were never fired, and an oversized batch.
	local batch = {}
	for i = 1, 200 do
		batch[i] = { 999000 + i, 1, Workspace.Terrain, origin, 0.1 }
	end
	hit:FireServer(batch)
	hit:FireServer("not a table")
	log("sent bad gunplay requests (server Output: '[Gunplay] rejected ...')")
end

-- ─── Ping (validated by PingService; logs '[Security] refused PingRequest') ─
local pingFolder = ReplicatedStorage:FindFirstChild("DriftlinePing")
if pingFolder then
	local request = pingFolder:WaitForChild("PingRequest") :: RemoteEvent
	local events = pingFolder:WaitForChild("PingEvent") :: RemoteEvent
	local acks = 0
	local connection = events.OnClientEvent:Connect(function(payload)
		if type(payload) == "table" and payload.op == "Ack" and payload.id == nil then
			acks += 1
		end
	end)
	local here = character.HumanoidRootPart.Position
	request:FireServer("not a table")
	request:FireServer({ op = "Place", kind = "Going", pos = Vector3.new(NAN, 0, 0), clientId = 900001 })
	request:FireServer({
		op = "Place",
		kind = "Going",
		pos = here + Vector3.new(1e5, 0, 0),
		clientId = 900002,
	})
	request:FireServer({ op = "Place", kind = "NotAKind", pos = here, clientId = 900003 })
	request:FireServer({ op = "Place", kind = "Help", pos = here, clientId = 900004 }) -- not downed
	request:FireServer({
		op = "Place",
		kind = "Item",
		pos = here,
		clientId = 900005,
		target = Workspace.Terrain,
	})
	request:FireServer({ op = "Place", kind = string.rep("x", 5000), pos = here, clientId = 900006 })
	request:FireServer({ op = "Reply", id = 123456 }) -- someone else's / unknown ping
	request:FireServer({ op = "Cancel", id = 123456 })
	local big = { op = "Place" }
	for i = 1, 1000 do
		big["k" .. i] = i
	end
	request:FireServer(big)
	-- Flood: 100 valid pings in one frame; only about burst + rate may be placed.
	for i = 1, 100 do
		request:FireServer({
			op = "Place",
			kind = "Going",
			pos = here + Vector3.new(0, 0, -20),
			clientId = 901000 + i,
		})
	end
	task.wait(1.5)
	connection:Disconnect()
	log(string.format("ping: %d rejections acknowledged (expect 6 + about 90 from the flood)", acks))
end

log("done. Compare with docs/NETWORK_SECURITY.md, Studio test procedure.")
