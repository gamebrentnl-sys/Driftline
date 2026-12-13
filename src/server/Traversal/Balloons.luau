--[[
	Balloons (server)

	Meridian Hydraulic Authority storm-watch balloons (full-map §5.5): a tethered
	orange weather balloon with a teal gondola and a winch cable down to a
	yellow ground ring. Grab the cable at the ring and you are pulled up to the
	launch point (ring + TraversalConfig.Balloon.TopHeight), then thrown into a
	skydive (TraversalService + Redeploy).

	The envelope and gondola go into the persistent traversal model, so they
	are visible from far away; the ring and cable stream normally. Clients
	bob the envelope (parts tagged DriftlineBalloonBob).
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local TraversalConfig = require(ReplicatedStorage.Shared.Traversal.TraversalConfig)
local Ziplines = require(script.Parent.Ziplines)

local BALLOON = TraversalConfig.Balloon

local Balloons = {}

export type Balloon = {
	id: string,
	ring: Vector3, -- top of the ground ring (where you stand to grab)
	launch: Vector3, -- where the skydive starts
	cableId: string,
}

local balloons: { [string]: Balloon } = {}

local ENVELOPE_ORANGE = Color3.fromRGB(232, 92, 40)
local TEAL = Color3.fromRGB(40, 150, 150)
local STEEL = Color3.fromRGB(70, 74, 80)
local RING_YELLOW = Color3.fromRGB(236, 190, 40)
local ENVELOPE_SIZE = 28
local BOB_TAG = "DriftlineBalloonBob"
local ZIP_HANG = TraversalConfig.Zipline.HangOffset

local function part(
	parent: Instance,
	name: string,
	shape: Enum.PartType,
	size: Vector3,
	cframe: CFrame,
	color: Color3,
	material: Enum.Material
): Part
	local p = Instance.new("Part")
	p.Name = name
	p.Shape = shape
	p.Anchored = true
	p.Size = size
	p.CFrame = cframe
	p.Color = color
	p.Material = material
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	p.Parent = parent
	return p
end

local function lettering(parent: BasePart, face: Enum.NormalId)
	local gui = Instance.new("SurfaceGui")
	gui.Face = face
	gui.CanvasSize = Vector2.new(400, 60)
	gui.LightInfluence = 1
	gui.Parent = parent
	local label = Instance.new("TextLabel")
	label.BackgroundTransparency = 1
	label.Size = UDim2.fromScale(1, 1)
	label.Font = Enum.Font.GothamBlack
	label.Text = "MHA STORM WATCH"
	label.TextScaled = true
	label.TextColor3 = Color3.fromRGB(240, 236, 226)
	label.Parent = gui
end

--[[
	Builds one balloon. ground is the world position of the ground under it.
	persistent: model for the envelope + gondola; streamed: model for the rest.
]]
function Balloons.buildOne(id: string, ground: Vector3, persistent: Instance, streamed: Instance): Balloon?
	if balloons[id] then
		return balloons[id]
	end
	local model = Instance.new("Model")
	model.Name = "Balloon_" .. id
	model.Parent = streamed
	local silhouette = Instance.new("Model")
	silhouette.Name = "BalloonEnvelope_" .. id
	silhouette.Parent = persistent

	-- Ground ring: a 6-stud steel ring painted yellow, with a short steel post.
	local ringTop = ground + Vector3.new(0, 0.6, 0)
	local ring = part(
		model,
		"Ring",
		Enum.PartType.Cylinder,
		Vector3.new(0.6, 6, 6),
		CFrame.new(ground + Vector3.new(0, 0.3, 0)) * CFrame.Angles(0, 0, math.rad(90)),
		RING_YELLOW,
		Enum.Material.SmoothPlastic
	)
	ring:SetAttribute("DriftlineBalloonRing", id)
	part(
		model,
		"RingHub",
		Enum.PartType.Cylinder,
		Vector3.new(0.8, 2.4, 2.4),
		CFrame.new(ground + Vector3.new(0, 0.4, 0)) * CFrame.Angles(0, 0, math.rad(90)),
		STEEL,
		Enum.Material.Metal
	)

	-- Envelope, band and gondola. The gondola hangs just above the launch point,
	-- so the rider stops under it instead of inside the envelope.
	local launchPoint = ground + Vector3.new(0, BALLOON.TopHeight, 0)
	local gondolaCenter = launchPoint + Vector3.new(0, ZIP_HANG + 4, 0)
	local envelopeCenter = gondolaCenter + Vector3.new(0, 2 + ENVELOPE_SIZE / 2, 0)
	local envelope = part(
		silhouette,
		"Envelope",
		Enum.PartType.Ball,
		Vector3.one * ENVELOPE_SIZE,
		CFrame.new(envelopeCenter),
		ENVELOPE_ORANGE,
		Enum.Material.SmoothPlastic
	)
	envelope.CanCollide = false
	local band = part(
		silhouette,
		"Band",
		Enum.PartType.Cylinder,
		Vector3.new(3, ENVELOPE_SIZE + 0.4, ENVELOPE_SIZE + 0.4),
		CFrame.new(envelopeCenter) * CFrame.Angles(0, 0, math.rad(90)),
		TEAL,
		Enum.Material.SmoothPlastic
	)
	band.CanCollide = false
	-- Flat lettering panels on four sides of the band.
	for side = 0, 3 do
		local yaw = side * math.pi / 2
		local panel = part(
			silhouette,
			"Lettering",
			Enum.PartType.Block,
			Vector3.new(16, 2.6, 0.2),
			CFrame.new(envelopeCenter)
				* CFrame.Angles(0, yaw, 0)
				* CFrame.new(0, 0, -(ENVELOPE_SIZE / 2 + 0.35)),
			TEAL,
			Enum.Material.SmoothPlastic
		)
		panel.CanCollide = false
		lettering(panel, Enum.NormalId.Front)
	end
	local gondola = part(
		silhouette,
		"Gondola",
		Enum.PartType.Block,
		Vector3.new(6, 4, 6),
		CFrame.new(gondolaCenter),
		TEAL,
		Enum.Material.Metal
	)
	gondola.CanCollide = false
	for _, p in { envelope, band, gondola } do
		p:AddTag(BOB_TAG)
	end
	for _, child in silhouette:GetChildren() do
		if child.Name == "Lettering" then
			child:AddTag(BOB_TAG)
		end
	end

	-- The winch cable: grabbable from CableBottom above the ring up to the launch point.
	local bottom = ground + Vector3.new(0, BALLOON.CableBottom, 0)
	local launch = ground + Vector3.new(0, BALLOON.TopHeight, 0)
	local cableTop = launch + Vector3.new(0, TraversalConfig.Zipline.HangOffset, 0)
	local cableId = "Balloon_" .. id
	local entry = Ziplines.register(cableId, bottom, cableTop, 0, { balloon = id, skipChecks = true })
	if entry then
		-- Drawn from the ring hub to the gondola (it bobs with the gondola on clients).
		local hub = model:FindFirstChild("RingHub") :: BasePart
		local beam = Ziplines.drawCable(entry.cable, hub, gondola, model)
		beam.Width0 = 0.3
		beam.Width1 = 0.3
		-- Visually the cable reaches the ground ring and the gondola, not just the grab span.
		local a0 = beam.Attachment0 :: Attachment
		local a1 = beam.Attachment1 :: Attachment
		a0.WorldPosition = ground + Vector3.new(0, 0.8, 0)
		a1.WorldPosition = gondolaCenter - Vector3.new(0, 2, 0)
	end

	local balloon: Balloon = { id = id, ring = ringTop, launch = launch, cableId = cableId }
	balloons[id] = balloon
	return balloon
end

function Balloons.get(id: string): Balloon?
	return balloons[id]
end

function Balloons.all(): { [string]: Balloon }
	return balloons
end

function Balloons.count(): number
	local n = 0
	for _ in balloons do
		n += 1
	end
	return n
end

function Balloons._reset()
	table.clear(balloons)
end

return Balloons
