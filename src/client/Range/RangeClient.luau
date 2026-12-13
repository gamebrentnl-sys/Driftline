--[[
	RangeClient

	Client entry for the Proving Yard (docs/specs/firing-range.md). Started from
	Main.client with the gunplay controller (the console and its prompt need to
	pause weapon input while the mouse is free).

	  DummyBars        bars for 4 s after you hit a dummy
	  RangeConsole     settings panel (K / console prompt) and toasts
	  RangeStatsStrip  dynamic stats
	  RangeDebug       the old labels, opt-in
]]

local Players = game:GetService("Players")
local ProximityPromptService = game:GetService("ProximityPromptService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local MatchShared = require(ReplicatedStorage.Shared.Match.MatchShared)
local RangeLayout = require(ReplicatedStorage.Shared.Range.RangeLayout)
local RangeNet = require(ReplicatedStorage.Shared.Range.RangeNet)
local RangeSettings = require(ReplicatedStorage.Shared.Range.RangeSettings)
local DummyBars = require(script.Parent.DummyBars)
local Menu = require(script.Parent.Parent.Menu.Menu)
local RangeTargets = require(script.Parent.RangeTargets)
local RangeConsole = require(script.Parent.RangeConsole)
local RangeDebug = require(script.Parent.RangeDebug)
local RangeStatsStrip = require(script.Parent.RangeStatsStrip)

local RangeClient = {}

local started = false

-- In the range bounds and not in a running match.
local function isActive(): boolean
	local player = Players.LocalPlayer
	if player:GetAttribute(MatchShared.PlayerAttributes.MatchAlive) == true then
		return false
	end
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	if not root or not root:IsA("BasePart") then
		return false
	end
	local position = root.Position
	return RangeLayout.inBounds(position.X, position.Z) and position.Y > -20
end
RangeClient.isActive = isActive

function RangeClient.start(gunplay: any, bench: any?)
	if started then
		return
	end
	started = true
	local player = Players.LocalPlayer

	-- Personal settings start at their defaults.
	for key, default in RangeSettings.personalDefaults() do
		local attribute = RangeSettings.personalAttribute(key)
		if player:GetAttribute(attribute) == nil then
			player:SetAttribute(attribute, default)
		end
	end

	DummyBars.start()
	-- Legend and bench consoles in the armory shed.
	ProximityPromptService.PromptTriggered:Connect(function(prompt, who)
		if who ~= player or not isActive() then
			return
		end
		if prompt.Name == RangeNet.LegendPromptName then
			-- Swapping legend keeps the inventory (AbilityService.setLegend only resets abilities).
			Menu.get():open("Legends")
		elseif prompt.Name == RangeNet.BenchPromptName and bench then
			bench:setOpen(true)
		end
	end)
	RangeTargets.start(gunplay)
	RangeDebug.start()

	local strip = RangeStatsStrip.new(isActive)
	strip:start()

	local remoteSet: RemoteEvent? = nil
	local remoteAction: RemoteEvent? = nil
	task.spawn(function()
		remoteSet = RangeNet.waitForRemote(RangeNet.Remotes.RangeSet, 60)
		remoteAction = RangeNet.waitForRemote(RangeNet.Remotes.RangeAction, 60)
	end)

	-- Infinite ammo is personal but the server owns the ledger: the console's choice goes up
	-- as an action, and the server's attribute (also set on entering) is mirrored back.
	local infiniteKey = RangeSettings.personalAttribute("InfiniteAmmo")
	player:GetAttributeChangedSignal(infiniteKey):Connect(function()
		local wantOn = player:GetAttribute(infiniteKey) ~= "Off"
		if
			remoteAction
			and isActive()
			and wantOn ~= (player:GetAttribute(RangeNet.InfiniteAmmoAttribute) == true)
		then
			remoteAction:FireServer(if wantOn then "InfiniteOn" else "InfiniteOff")
		end
	end)
	player:GetAttributeChangedSignal(RangeNet.InfiniteAmmoAttribute):Connect(function()
		local server = player:GetAttribute(RangeNet.InfiniteAmmoAttribute)
		if type(server) == "boolean" then
			player:SetAttribute(infiniteKey, if server then "On" else "Off")
		end
	end)

	local console = RangeConsole.new({
		isActive = isActive,
		requestSet = function(key: string, value: string)
			if remoteSet then
				remoteSet:FireServer(key, value)
			end
		end,
		requestAction = function(action: string)
			if remoteAction then
				remoteAction:FireServer(action)
			end
		end,
		resetStats = function()
			strip:reset()
		end,
		setInputBlocked = function(blocked: boolean)
			gunplay:setInputBlocked("RangeConsole", blocked)
		end,
	})
	console:start()

	task.spawn(function()
		local event = RangeNet.waitForRemote(RangeNet.Remotes.RangeEvent, 60)
		if not event then
			return
		end
		event.OnClientEvent:Connect(function(payload)
			if type(payload) ~= "table" then
				return
			end
			if payload.kind == "Knock" and type(payload.ttk) == "number" then
				strip:setTtk(payload.ttk)
			elseif payload.kind == "Notice" and type(payload.text) == "string" then
				console:toast(payload.text)
			elseif payload.kind == "LeaderChanged" then
				if payload.userId == player.UserId then
					console:toast("You are the range leader")
				end
				if console:isOpen() then
					console:refresh()
				end
			end
		end)
	end)
end

return RangeClient
