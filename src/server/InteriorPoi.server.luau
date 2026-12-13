--[[
	InteriorPoi (server)

	Builds the Coil Station, an interior POI in the sci-fi industrial style
	(see Interior/CoilStation.luau), away from everything else. Step on the
	blue "TO COIL STATION" pad behind the spawn to go there, and on the pad
	in front of the station to come back.
]]

local Players = game:GetService("Players")
local Workspace = game:GetService("Workspace")

local CoilStation = require(script.Parent.Interior.CoilStation)
local SciFiKit = require(script.Parent.Interior.SciFiKit)

local FOLDER_NAME = "DriftlineInterior"
local ORIGIN = CFrame.new(-1500, 40, 200)
local COURSE_RETURN = Vector3.new(0, 4, -10)

local function pad(parent: Instance, name: string, position: Vector3, text: string, destination: Vector3)
	local p = SciFiKit.part(
		parent,
		name,
		Vector3.new(8, 0.4, 8),
		CFrame.new(position),
		SciFiKit.Colors.Glow,
		Enum.Material.Neon
	)
	p.CanCollide = false
	p.CanTouch = true
	p.CastShadow = false

	local billboard = Instance.new("BillboardGui")
	billboard.Size = UDim2.fromOffset(260, 44)
	billboard.StudsOffset = Vector3.new(0, 5, 0)
	billboard.MaxDistance = 150
	billboard.LightInfluence = 0
	billboard.AlwaysOnTop = true
	billboard.Parent = p
	local label = Instance.new("TextLabel")
	label.Size = UDim2.fromScale(1, 1)
	label.BackgroundTransparency = 1
	label.Text = text
	label.TextColor3 = Color3.new(1, 1, 1)
	label.TextStrokeTransparency = 0.3
	label.Font = Enum.Font.GothamBlack
	label.TextScaled = true
	label.Parent = billboard

	local cooldown: { [Player]: number } = {}
	p.Touched:Connect(function(hit)
		local character = hit.Parent
		local player = character and Players:GetPlayerFromCharacter(character)
		if not player then
			return
		end
		local now = os.clock()
		if (cooldown[player] or 0) > now then
			return
		end
		cooldown[player] = now + 3
		pcall(function()
			player:RequestStreamAroundAsync(destination, 5)
		end)
		if character.Parent then
			character:PivotTo(CFrame.new(destination))
		end
	end)
end

local existing = Workspace:FindFirstChild(FOLDER_NAME)
if existing then
	existing:Destroy()
end
local folder = Instance.new("Folder")
folder.Name = FOLDER_NAME

local started = os.clock()
local _, arrival = CoilStation.build(folder, ORIGIN)
-- Gunplay places its training dummies relative to this (FiringRange.buildCoilStation).
folder:SetAttribute("CoilStationOrigin", ORIGIN)
pad(folder, "PadToCoilStation", Vector3.new(-18, 0.2, -24), "TO COIL STATION", arrival)
pad(folder, "PadBackToCourse", arrival + Vector3.new(14, -3.8, 0), "BACK TO COURSE", COURSE_RETURN)
folder.Parent = Workspace
SciFiKit.runDoors(14)
print(string.format("[Interior] Coil Station built in %.2f s", os.clock() - started))
