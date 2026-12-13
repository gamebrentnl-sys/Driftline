--[[
	TestMode (Studio only)

	Lets one person test knockdowns, revives, banners and beacons alone. Turn it on
	before pressing Play: select Workspace and set the boolean attribute
	DriftlineDownedTest = true. When the drop is over, two friendly dummy
	squadmates stand next to you. Run an action from the Studio command bar (while
	the game runs, with the Server view selected):

	  workspace:SetAttribute("DriftlineDownTestAction", "down")      -- knock a dummy squadmate
	  workspace:SetAttribute("DriftlineDownTestAction", "kill")      -- kill a dummy (banner drops)
	  workspace:SetAttribute("DriftlineDownTestAction", "revive")    -- instantly revive a downed dummy
	  workspace:SetAttribute("DriftlineDownTestAction", "spawnbeacon") -- extra beacon in front of you
	  workspace:SetAttribute("DriftlineDownTestTarget", "self")      -- act on yourself instead of a dummy
	  workspace:SetAttribute("DriftlineDownedBleedout", 15)          -- bleedout seconds, so tests are short

	Off in live servers: needs RunService:IsStudio() and honours DriftlineDisableCheats.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local DownedConfig = require(ReplicatedStorage.Shared.Downed.DownedConfig)
local MatchShared = require(ReplicatedStorage.Shared.Match.MatchShared)
local Combat = require(script.Parent.Parent.Gunplay.Combat)
local Dummies = require(script.Parent.Parent.Match.Dummies)

local TestMode = {}

local DUMMY_COLOR = Color3.fromRGB(110, 190, 240)

function TestMode.enabled(): boolean
	return RunService:IsStudio()
		and Workspace:GetAttribute(DownedConfig.Debug.TestAttribute) == true
		and Workspace:GetAttribute("DriftlineDisableCheats") ~= true
end

-- The first human combatant, whose squad the test squadmates join.
local function humanCombatant(roster)
	for _, squad in roster.squads do
		for _, member in squad.members do
			if member.player and member.alive then
				return member
			end
		end
	end
	return nil
end

local spawnedFor: { [any]: boolean } = {}

-- Called every service tick: once the drop is over, give the tester their dummy squadmates.
function TestMode.tick(service)
	local match = service.match
	if not TestMode.enabled() or not match.roster or match.state ~= MatchShared.States.Playing then
		return
	end
	local human = humanCombatant(match.roster)
	local root = human and human.model and human.model:FindFirstChild("HumanoidRootPart")
	if not human or spawnedFor[human.squad] or not root or not root:IsA("BasePart") then
		return
	end
	spawnedFor[human.squad] = true
	for _, model in Dummies.spawnNear(root.Position, DownedConfig.Debug.DummySquadmates, DUMMY_COLOR) do
		Combat.setupCharacter(model, 0)
		local combatant = match.roster:addDummyToSquad(human.squad, model)
		match:_watchCombatant(combatant)
	end
	match:_updateCounts()
end

function TestMode.reset()
	spawnedFor = {}
end

local function pick(human, wanted: (any) -> boolean)
	local useSelf = Workspace:GetAttribute(DownedConfig.Debug.TargetAttribute) == "self"
	for _, member in human.squad.members do
		if (member == human) == useSelf and wanted(member) then
			return member
		end
	end
	return nil
end

local function runAction(service, action: string)
	local match = service.match
	local roster = match.roster
	local human = roster and humanCombatant(roster)
	if not roster or not human then
		warn("[Downed test] no match running or no player in it")
		return
	end
	if action == "down" then
		local target = pick(human, function(member)
			return member.alive and not member.downed
		end)
		if target and target.model then
			Combat.applyDamage(target.model, 100000, { source = "Test", bypassShield = true })
		end
	elseif action == "kill" then
		local target = pick(human, function(member)
			return member.alive
		end)
		if target and target.model then
			Combat.applyDamage(target.model, 100000, { source = "TestKill", bypassShield = true })
			if target.downed then
				service:kill(target, "TestKill")
			end
		end
	elseif action == "revive" then
		local target = pick(human, function(member)
			return member.alive and member.downed
		end)
		if target then
			service:standUp(target, DownedConfig.Revive.HealthAfter)
		end
	elseif action == "spawnbeacon" then
		local root = human.model and human.model:FindFirstChild("HumanoidRootPart")
		if root and root:IsA("BasePart") then
			local origin = CFrame.new(root.Position + root.CFrame.LookVector * 14 - Vector3.new(0, 2.5, 0))
			table.insert(service.beacons.list, service.beacons:_build(origin))
		end
	else
		warn("[Downed test] unknown action: " .. action)
	end
end

function TestMode.start(service)
	local attribute = DownedConfig.Debug.ActionAttribute
	Workspace:GetAttributeChangedSignal(attribute):Connect(function()
		local action = Workspace:GetAttribute(attribute)
		if type(action) ~= "string" or action == "" then
			return
		end
		Workspace:SetAttribute(attribute, "")
		if TestMode.enabled() then
			runAction(service, action)
		end
	end)
end

return TestMode
