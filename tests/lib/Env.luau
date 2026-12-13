--[[
	Env: loads Driftline's ModuleScripts outside Roblox, inside Lune.

	The test runner builds the real place with Rojo, so every module sits at the
	same instance path as in Studio. `require(script.Parent.X)` and
	`require(ReplicatedStorage.Shared.X)` resolve through that tree, which also
	proves the require paths are right.

	Lune's Roblox instances only hold data (no physics, events or rendering), so
	only pure logic and data modules can be tested here. A few engine methods
	are stubbed below with deterministic fakes.
]]

local fs = require("@lune/fs")
local luau = require("@lune/luau")
local roblox = require("@lune/roblox")
local task = require("@lune/task")

local FakeRandom = require("./FakeRandom")

local Env = {}

local state = {
	isStudio = true,
	serverTime = 1000,
	warnings = {} :: { string },
}
Env.state = state

-- Engine methods Lune doesn't implement. Each is a deterministic fake.
local stubbed = false
local function installStubs()
	if stubbed then
		return
	end
	stubbed = true
	roblox.implementMethod("RunService", "IsStudio", function()
		return state.isStudio
	end)
	roblox.implementMethod("RunService", "IsServer", function()
		return true
	end)
	roblox.implementMethod("RunService", "IsClient", function()
		return false
	end)
	roblox.implementMethod("Workspace", "GetServerTimeNow", function()
		return state.serverTime
	end)
	roblox.implementMethod("Players", "GetPlayerFromCharacter", function()
		return nil
	end)
	roblox.implementMethod("Humanoid", "GetState", function(self)
		if self.Health <= 0 then
			return roblox.Enum.HumanoidStateType.Dead
		end
		return roblox.Enum.HumanoidStateType.Running
	end)

	-- Minimal signals so modules that connect to events at load time can load.
	-- Lune may hand out a new userdata for the same instance on each access, so
	-- signals are keyed by an id stored in an attribute, not by the userdata.
	local signals = {}
	local nextId = 0
	local function signalFor(instance, name: string)
		local id = instance:GetAttribute("__TestSignalId")
		if id == nil then
			nextId += 1
			id = nextId
			instance:SetAttribute("__TestSignalId", id)
		end
		local key = `{id}:{name}`
		local signal = signals[key]
		if not signal then
			local handlers = {}
			signal = {
				handlers = handlers,
				Connect = function(_, fn)
					table.insert(handlers, fn)
					return {
						Connected = true,
						Disconnect = function()
							local i = table.find(handlers, fn)
							if i then
								table.remove(handlers, i)
							end
						end,
					}
				end,
			}
			signal.Once = signal.Connect
			signals[key] = signal
		end
		return signal
	end
	Env.signalFor = signalFor
	local function stubSignal(className: string, name: string)
		roblox.implementProperty(className, name, function(self)
			return signalFor(self, name)
		end)
	end
	stubSignal("BindableEvent", "Event")
	stubSignal("Players", "PlayerAdded")
	stubSignal("Players", "PlayerRemoving")
	stubSignal("RunService", "Heartbeat")
	stubSignal("RunService", "Stepped")
	stubSignal("RunService", "PostSimulation")
	stubSignal("RemoteEvent", "OnServerEvent")
	stubSignal("RemoteEvent", "OnClientEvent")
	roblox.implementMethod("BindableEvent", "Fire", function(self, ...)
		for _, fn in table.clone(signalFor(self, "Event").handlers) do
			fn(...)
		end
	end)
	roblox.implementMethod("Players", "GetPlayers", function()
		return {}
	end)
	for _, name in { "InputBegan", "InputEnded", "InputChanged", "TouchStarted", "LastInputTypeChanged" } do
		stubSignal("UserInputService", name)
	end
	stubSignal("RunService", "RenderStepped")
	stubSignal("RunService", "PreSimulation")
	stubSignal("RunService", "PreRender")
end

export type Place = {
	game: any,
	require: (instance: any) -> any,
	find: (path: string) -> any,
}

-- Loads a place built by Rojo and returns a fresh module loader for it.
function Env.loadPlace(placePath: string): Place
	installStubs()
	local game = roblox.deserializePlace(fs.readFile(placePath))
	local cache = {}
	local loading = {}

	local function requireModule(instance)
		if typeof(instance) ~= "Instance" then
			error(`require expected a ModuleScript instance, got {typeof(instance)}`, 2)
		end
		if not instance:IsA("ModuleScript") then
			error(`require target {instance:GetFullName()} is a {instance.ClassName}, not a ModuleScript`, 2)
		end
		if cache[instance] ~= nil then
			return cache[instance]
		end
		if loading[instance] then
			error(`circular require of {instance:GetFullName()}`, 2)
		end
		loading[instance] = true
		local env = {
			script = instance,
			game = game,
			workspace = game:GetService("Workspace"),
			require = requireModule,
			task = task,
			warn = function(...)
				local parts = {}
				for i = 1, select("#", ...) do
					table.insert(parts, tostring((select(i, ...))))
				end
				table.insert(state.warnings, table.concat(parts, " "))
			end,
			Random = FakeRandom,
			-- Plain-data stand-ins for engine value types Lune lacks.
			RaycastParams = {
				new = function()
					return { FilterDescendantsInstances = {}, FilterType = nil, CollisionGroup = "Default" }
				end,
			},
			OverlapParams = {
				new = function()
					return { FilterDescendantsInstances = {}, MaxParts = 0 }
				end,
			},
			TweenInfo = {
				new = function(...)
					return { args = { ... } }
				end,
			},
			tick = os.clock,
			time = os.clock,
		}
		for name, value in roblox do
			if type(name) == "string" and string.match(name, "^%u") then
				env[name] = value
			end
		end
		local chunk = luau.load(instance.Source, {
			debugName = instance:GetFullName(),
			environment = env,
		})
		local ok, result = pcall(chunk)
		loading[instance] = nil
		if not ok then
			error(`error while loading {instance:GetFullName()}: {result}`, 2)
		end
		cache[instance] = result
		return result
	end

	-- "ReplicatedStorage.Shared.Gunplay.Ballistics" -> instance
	local function find(path: string)
		local current = game
		for part in string.gmatch(path, "[^%.]+") do
			local nextInstance
			if current == game then
				nextInstance = game:FindFirstChild(part)
			else
				nextInstance = current:FindFirstChild(part)
			end
			if not nextInstance then
				error(`instance path not found: {path} (stopped at {part})`, 2)
			end
			current = nextInstance
		end
		return current
	end

	return {
		game = game,
		require = requireModule,
		find = find,
	}
end

return Env
