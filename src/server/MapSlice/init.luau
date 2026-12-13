--[[
	MapSlice

	The first slice of Driftline's map: about 1600 x 1600 studs (~450 m) of
	canyon terrain with two points of interest and a small site between
	them, built by code on every Play (nothing to save in Studio).

	It lives far from the movement course so the two never overlap, centered
	at CENTER below. Step on the glowing teal pad behind the spawn (next to
	the lookdev area) to go there, and on the pad at Relay Post to come back.

	Layout (top view, +X right, +Z down the page):

	           mesa                          mesa
	                     dry wash ~~~~~
	     mesa     ~~~~~                 HOLLOW REST (village)
	          ~~~~       RELAY POST
	   SALTWORKS         (hilltop, mast)      ~~~~~
	    (plant)                                    ~~~~~
	        mesa                              mesa

	Map rules from the research doc that this follows:
	  - Distinct POI themes and a landmark visible from anywhere (smokestack,
	    radio mast, water tower).
	  - Range mix: interiors (close), yards and plaza (mid), mesas, hill and
	    wash (long).
	  - Cover every ~15-25 m in open ground (scattered rocks).
	  - Several ways in and out of every POI; nothing fully fenced.
	  - Verticality: two-floor buildings with roof access, climbable roofs,
	    mesas, water tower, pipe rack.
	The real map will be ~1.2-1.5 km with 10-14 POIs; POIs here are closer
	together (~180 m) than the 300-500 m the doc recommends, so the slice is
	quick to walk around while testing.
]]

local Players = game:GetService("Players")
local Workspace = game:GetService("Workspace")

local Kit = require(script.Kit)
local Pois = require(script.Pois)
local TerrainGen = require(script.TerrainGen)

local MapSlice = {}

local FOLDER_NAME = "DriftlineMapSlice"

MapSlice.CENTER = Vector3.new(2600, 0, 300)

-- Feature positions are local to CENTER (X, Z), heights are world Y.
local SALTWORKS = { position = Vector2.new(-300, -250), height = 10, radius = 230 }
local HOLLOW_REST = { position = Vector2.new(320, 260), height = 28, radius = 140 }
local RELAY_POST = { position = Vector2.new(40, -40), height = 60, radius = 55 }

MapSlice.Layout = {
	center = MapSlice.CENTER,
	halfSize = 800,
	seed = 7.31,
	pads = {
		{
			position = SALTWORKS.position,
			radius = SALTWORKS.radius,
			height = SALTWORKS.height,
			material = Enum.Material.Ground,
		},
		{
			position = HOLLOW_REST.position,
			radius = HOLLOW_REST.radius,
			height = HOLLOW_REST.height,
			material = Enum.Material.Ground,
		},
		{
			position = RELAY_POST.position,
			radius = RELAY_POST.radius,
			height = RELAY_POST.height,
			material = Enum.Material.Ground,
		},
	},
	hills = {
		-- Relay Post's hill: a gentle climb from every side.
		{ position = RELAY_POST.position, radius = 240, height = 44 },
		{ position = Vector2.new(-20, 520), radius = 200, height = 28 },
	},
	mesas = {
		{ position = Vector2.new(-600, -620), radius = 140, height = 95 },
		{ position = Vector2.new(620, -560), radius = 170, height = 110 },
		{ position = Vector2.new(-620, 40), radius = 110, height = 80 },
		{ position = Vector2.new(650, 620), radius = 120, height = 90 },
		{ position = Vector2.new(-150, 640), radius = 100, height = 70 },
	},
	wash = {
		Vector2.new(-820, 520),
		Vector2.new(-380, 160),
		Vector2.new(40, 230),
		Vector2.new(420, -100),
		Vector2.new(820, -420),
	},
} :: TerrainGen.Layout

local function worldOf(localPosition: Vector2, y: number): Vector3
	return Vector3.new(MapSlice.CENTER.X + localPosition.X, y, MapSlice.CENTER.Z + localPosition.Y)
end

-- Rocks on a jittered grid so open ground has cover every ~15-25 m.
local function scatterRocks(folder: Folder, heightAt: (number, number) -> number)
	local layout = MapSlice.Layout
	local rng = Random.new(1234)
	local spacing = 64
	local half = layout.halfSize
	local rockColors = {
		Color3.fromRGB(170, 116, 82),
		Color3.fromRGB(150, 104, 76),
		Color3.fromRGB(184, 136, 96),
	}
	for x = -half + spacing, half - spacing, spacing do
		for z = -half + spacing, half - spacing, spacing do
			local px = x + rng:NextNumber(-22, 22)
			local pz = z + rng:NextNumber(-22, 22)
			local p = Vector2.new(px, pz)

			local skip = rng:NextNumber() > 0.55 or math.max(math.abs(px), math.abs(pz)) > half - 110
			for _, pad in layout.pads do
				if (p - pad.position).Magnitude < pad.radius * 1.05 then
					skip = true
				end
			end

			if not skip then
				local h = heightAt(px, pz)
				-- Skip steep ground (rocks would float or sink).
				local slope = math.abs(heightAt(px + 4, pz) - heightAt(px - 4, pz))
					+ math.abs(heightAt(px, pz + 4) - heightAt(px, pz - 4))
				if slope < 6 then
					local size =
						Vector3.new(rng:NextNumber(6, 16), rng:NextNumber(4, 10), rng:NextNumber(6, 14))
					local cframe = CFrame.new(worldOf(p, h + size.Y / 2 - 1.5))
						* CFrame.Angles(
							math.rad(rng:NextNumber(-8, 8)),
							math.rad(rng:NextNumber(0, 360)),
							math.rad(rng:NextNumber(-8, 8))
						)
					local rock = Kit.newPart(
						folder,
						"CoverRock",
						size,
						cframe,
						rockColors[rng:NextInteger(1, #rockColors)],
						Enum.Material.Rock
					)
					rock.CanQuery = true
				end
			end
		end
	end
end

local function teleportPad(
	folder: Instance,
	name: string,
	position: Vector3,
	text: string,
	destination: () -> Vector3
)
	local pad = Kit.newPart(
		folder,
		name,
		Vector3.new(8, 0.4, 8),
		CFrame.new(position),
		Color3.fromRGB(40, 200, 210),
		Enum.Material.Neon
	)
	pad.CanTouch = true
	pad.CanCollide = false
	pad.CastShadow = false
	Pois.label(folder, text, position + Vector3.new(0, 5, 0), 150)

	local cooldown: { [Player]: number } = {}
	pad.Touched:Connect(function(hit)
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
		local target = destination()
		-- With streaming on, load the area around the destination first so the
		-- player doesn't land before the ground exists on their screen.
		pcall(function()
			player:RequestStreamAroundAsync(target, 5)
		end)
		if character.Parent then
			character:PivotTo(CFrame.new(target))
		end
	end)
end

function MapSlice.build()
	local existing = Workspace:FindFirstChild(FOLDER_NAME)
	if existing then
		existing:Destroy()
	end

	local layout = MapSlice.Layout
	TerrainGen.applyCanyonColors()
	TerrainGen.build(layout)
	local heightAt = TerrainGen.makeHeightField(layout)

	local folder = Instance.new("Folder")
	folder.Name = FOLDER_NAME

	Pois.saltworks(folder, CFrame.new(worldOf(SALTWORKS.position, SALTWORKS.height)))
	Pois.hollowRest(folder, CFrame.new(worldOf(HOLLOW_REST.position, HOLLOW_REST.height)))
	Pois.relayPost(folder, CFrame.new(worldOf(RELAY_POST.position, RELAY_POST.height)))
	scatterRocks(folder, heightAt)

	folder.Parent = Workspace

	-- Travel pads: one behind the movement-course spawn, one at Relay Post.
	local relayArrival = worldOf(RELAY_POST.position + Vector2.new(-20, 30), RELAY_POST.height + 4)
	teleportPad(folder, "PadToMap", Vector3.new(18, 0.2, -24), "TO MAP SLICE", function()
		return relayArrival
	end)
	teleportPad(
		folder,
		"PadToCourse",
		worldOf(RELAY_POST.position + Vector2.new(0, 36), RELAY_POST.height + 0.2),
		"BACK TO COURSE",
		function()
			return Vector3.new(0, 4, -10)
		end
	)
end

return MapSlice
