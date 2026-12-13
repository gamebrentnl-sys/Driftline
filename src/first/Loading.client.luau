--[[
	Loading screen (ReplicatedFirst)

	Shows from the first frame, before the rest of the game has arrived, so it
	can't use the shared Brand module yet: the few brand values it needs are
	repeated here (keep them in step with Shared/Brand/Brand.luau).

	What it shows is real:
	  - a checklist of the steps the client actually waits for (connection,
	    game data, match server, hangar, your character, asset downloads), each
	    ticked when it really happens. No percentage: Roblox gives no honest total.
	  - the number of assets still queued (ContentProvider.RequestQueueSize)
	  - your legend once the server has assigned one, and gameplay tips

	It can't trap anyone: after 25 s it offers "Continue anyway" and "Rejoin",
	and after 60 s it continues by itself. When it is done it sets the player
	attribute DL_LoadingDone and fades out once the frontend reports
	DL_FrontendReady (or after 6 s).
]]

local ContentProvider = game:GetService("ContentProvider")
local GuiService = game:GetService("GuiService")
local Players = game:GetService("Players")
local ReplicatedFirst = game:GetService("ReplicatedFirst")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TeleportService = game:GetService("TeleportService")
local TweenService = game:GetService("TweenService")
local Workspace = game:GetService("Workspace")

local player = Players.LocalPlayer

-- Brand values (mirrors Shared/Brand/Brand.luau).
local INK = Color3.fromRGB(13, 17, 24)
local PANEL = Color3.fromRGB(21, 27, 36)
local LINE = Color3.fromRGB(44, 55, 70)
local MUTED = Color3.fromRGB(138, 151, 168)
local TEXT = Color3.fromRGB(232, 237, 243)
local CYAN = Color3.fromRGB(72, 221, 244)
local AMBER = Color3.fromRGB(255, 192, 74)
local TITILLIUM = "rbxasset://fonts/families/TitilliumWeb.json"
local MICHROMA = "rbxasset://fonts/families/Michroma.json"

local OFFER_ESCAPE_AFTER = 25
local GIVE_UP_AFTER = 60
local ASSET_WAIT = 12 -- seconds to wait for the asset queue before continuing in the background

local reducedMotion = false
pcall(function()
	reducedMotion = (GuiService :: any).ReducedMotionEnabled == true
end)

pcall(function()
	ReplicatedFirst:RemoveDefaultLoadingScreen()
end)

-- ─── Build ──────────────────────────────────────────────────────────────────

local function frame(parent: Instance, props: { [string]: any }): Frame
	local f = Instance.new("Frame")
	f.BorderSizePixel = 0
	for key, value in props do
		(f :: any)[key] = value
	end
	f.Parent = parent
	return f
end

local function text(parent: Instance, props: { [string]: any }): TextLabel
	local t = Instance.new("TextLabel")
	t.BackgroundTransparency = 1
	t.TextXAlignment = Enum.TextXAlignment.Left
	t.TextColor3 = TEXT
	t.FontFace = Font.new(TITILLIUM, Enum.FontWeight.Regular)
	for key, value in props do
		(t :: any)[key] = value
	end
	t.Parent = parent
	return t
end

local gui = Instance.new("ScreenGui")
gui.Name = "DriftlineLoading"
gui.DisplayOrder = 100
gui.IgnoreGuiInset = true
gui.ResetOnSpawn = false

local root = Instance.new("CanvasGroup")
root.Name = "Root"
root.Size = UDim2.fromScale(1, 1)
root.BackgroundColor3 = INK
root.BorderSizePixel = 0
root.Parent = gui

-- Location art, drawn from shapes: the storm coast at dusk seen from the
-- cliffs. A storm band on the horizon, the sea, a headland and the facility.
local art = frame(root, { Name = "Art", BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1) })
local sky = frame(art, { Size = UDim2.fromScale(1, 0.62), BackgroundColor3 = Color3.fromRGB(24, 32, 46) })
local skyGradient = Instance.new("UIGradient")
skyGradient.Rotation = 90
skyGradient.Color = ColorSequence.new({
	ColorSequenceKeypoint.new(0, Color3.fromRGB(14, 18, 28)),
	ColorSequenceKeypoint.new(0.7, Color3.fromRGB(40, 46, 66)),
	ColorSequenceKeypoint.new(1, Color3.fromRGB(92, 78, 96)),
})
skyGradient.Parent = sky
local storm = frame(art, {
	Name = "Storm",
	Position = UDim2.fromScale(-0.1, 0.36),
	Size = UDim2.fromScale(0.75, 0.26),
	BackgroundColor3 = Color3.fromRGB(110, 86, 170),
	BackgroundTransparency = 0.55,
	Rotation = -4,
})
local stormGradient = Instance.new("UIGradient")
stormGradient.Transparency = NumberSequence.new({
	NumberSequenceKeypoint.new(0, 1),
	NumberSequenceKeypoint.new(0.4, 0.2),
	NumberSequenceKeypoint.new(1, 1),
})
stormGradient.Parent = storm
frame(art, {
	Name = "Sea",
	Position = UDim2.fromScale(0, 0.62),
	Size = UDim2.fromScale(1, 0.38),
	BackgroundColor3 = Color3.fromRGB(18, 30, 40),
})
frame(art, {
	Name = "Horizon",
	Position = UDim2.fromScale(0, 0.62),
	Size = UDim2.new(1, 0, 0, 1),
	BackgroundColor3 = Color3.fromRGB(150, 140, 160),
	BackgroundTransparency = 0.5,
})
-- Headland and facility silhouettes on the right.
local rng = Random.new(7)
for i = 0, 13 do
	local w = rng:NextNumber(0.02, 0.05)
	local h = rng:NextNumber(0.04, 0.16)
	local x = 0.52 + i * 0.034
	frame(art, {
		Name = "Building",
		AnchorPoint = Vector2.new(0, 1),
		Position = UDim2.fromScale(x, 0.66),
		Size = UDim2.fromScale(w, h),
		BackgroundColor3 = Color3.fromRGB(12, 16, 22),
	})
	if rng:NextNumber() < 0.6 then
		frame(art, {
			Name = "Lights",
			AnchorPoint = Vector2.new(0, 1),
			Position = UDim2.fromScale(x + w * 0.15, 0.66 - h * 0.55),
			Size = UDim2.new(w * 0.7, 0, 0, 2),
			BackgroundColor3 = if rng:NextNumber() < 0.2 then AMBER else Color3.fromRGB(200, 225, 255),
			BackgroundTransparency = 0.35,
		})
	end
end
frame(art, {
	Name = "Mast",
	AnchorPoint = Vector2.new(0.5, 1),
	Position = UDim2.fromScale(0.83, 0.66),
	Size = UDim2.new(0, 6, 0.3, 0),
	BackgroundColor3 = Color3.fromRGB(12, 16, 22),
})
local beacon = frame(art, {
	Name = "Beacon",
	AnchorPoint = Vector2.new(0.5, 0.5),
	Position = UDim2.fromScale(0.83, 0.36),
	Size = UDim2.fromOffset(6, 6),
	BackgroundColor3 = Color3.fromRGB(237, 69, 69),
})
-- Readability shade on the left and bottom.
local shade = frame(
	root,
	{ Name = "Shade", Size = UDim2.fromScale(1, 1), BackgroundColor3 = INK, BackgroundTransparency = 0.2 }
)
local shadeGradient = Instance.new("UIGradient")
shadeGradient.Transparency = NumberSequence.new({
	NumberSequenceKeypoint.new(0, 0.05),
	NumberSequenceKeypoint.new(0.55, 0.65),
	NumberSequenceKeypoint.new(1, 1),
})
shadeGradient.Parent = shade

-- Logo: the drift-line mark and the wordmark.
local logo = frame(
	root,
	{
		Name = "Logo",
		BackgroundTransparency = 1,
		Position = UDim2.new(0, 72, 0, 64),
		Size = UDim2.fromOffset(600, 70),
	}
)
local markLines = {}
for i, spec in { { 0.95, 0.47, 0.26, CYAN }, { 0.72, 0.55, 0.5, CYAN }, { 0.46, 0.66, 0.74, AMBER } } do
	markLines[i] = frame(logo, {
		AnchorPoint = Vector2.new(0.5, 0.5),
		Size = UDim2.fromOffset(56 * spec[1], 8),
		Position = UDim2.fromOffset(56 * spec[2], 56 * spec[3]),
		BackgroundColor3 = spec[4],
		Rotation = -18,
	})
end
text(logo, {
	Name = "Wordmark",
	Position = UDim2.fromOffset(70, 0),
	Size = UDim2.fromOffset(520, 56),
	Text = "D R I F T L I N E",
	TextSize = 36,
	TextColor3 = Color3.new(1, 1, 1),
	FontFace = Font.new(MICHROMA, Enum.FontWeight.Regular),
})

-- Checklist of real steps.
local list = frame(root, {
	Name = "Steps",
	BackgroundTransparency = 1,
	AnchorPoint = Vector2.new(0, 1),
	Position = UDim2.new(0, 72, 1, -150),
	Size = UDim2.fromOffset(460, 200),
})
local layout = Instance.new("UIListLayout")
layout.Padding = UDim.new(0, 6)
layout.SortOrder = Enum.SortOrder.LayoutOrder
layout.VerticalAlignment = Enum.VerticalAlignment.Bottom
layout.Parent = list

local STEPS = {
	{ id = "Connect", label = "Connecting to the server" },
	{ id = "Data", label = "Game data" },
	{ id = "Match", label = "Match server" },
	{ id = "Hangar", label = "Operations hangar" },
	{ id = "Character", label = "Your character" },
	{ id = "Assets", label = "Downloading assets" },
}
local rows = {}
for i, step in STEPS do
	local row = frame(list, { BackgroundTransparency = 1, Size = UDim2.new(1, 0, 0, 24), LayoutOrder = i })
	local box = frame(row, {
		Name = "Box",
		AnchorPoint = Vector2.new(0, 0.5),
		Position = UDim2.new(0, 0, 0.5, 0),
		Size = UDim2.fromOffset(10, 10),
		BackgroundColor3 = LINE,
	})
	local label = text(row, {
		Position = UDim2.fromOffset(22, 0),
		Size = UDim2.new(1, -22, 1, 0),
		Text = string.upper(step.label),
		TextSize = 15,
		TextColor3 = MUTED,
		FontFace = Font.new(TITILLIUM, Enum.FontWeight.SemiBold),
	})
	rows[step.id] = { box = box, label = label, done = false }
end

local status = text(root, {
	Name = "Status",
	AnchorPoint = Vector2.new(0, 1),
	Position = UDim2.new(0, 72, 1, -112),
	Size = UDim2.fromOffset(600, 22),
	TextSize = 16,
	TextColor3 = TEXT,
	Text = "",
})

-- Indeterminate activity bar (not a progress bar).
local track = frame(root, {
	Name = "Activity",
	AnchorPoint = Vector2.new(0, 1),
	Position = UDim2.new(0, 72, 1, -96),
	Size = UDim2.fromOffset(460, 2),
	BackgroundColor3 = LINE,
	ClipsDescendants = true,
})
local sweep = frame(track, { Size = UDim2.new(0.25, 0, 1, 0), BackgroundColor3 = CYAN })

-- Tip and legend card on the right.
local tipLabel = text(root, {
	Name = "Tip",
	AnchorPoint = Vector2.new(1, 1),
	Position = UDim2.new(1, -72, 1, -72),
	Size = UDim2.fromOffset(520, 60),
	TextSize = 17,
	TextWrapped = true,
	TextXAlignment = Enum.TextXAlignment.Right,
	TextYAlignment = Enum.TextYAlignment.Bottom,
	Text = "",
})
local legendLabel = text(root, {
	Name = "Legend",
	AnchorPoint = Vector2.new(1, 0),
	Position = UDim2.new(1, -72, 0, 72),
	Size = UDim2.fromOffset(520, 80),
	TextSize = 17,
	RichText = true,
	TextWrapped = true,
	TextXAlignment = Enum.TextXAlignment.Right,
	TextYAlignment = Enum.TextYAlignment.Top,
	Text = "",
})

-- Escape hatch (hidden until needed).
local escape = frame(root, {
	Name = "Escape",
	BackgroundColor3 = PANEL,
	AnchorPoint = Vector2.new(0.5, 0.5),
	Position = UDim2.fromScale(0.5, 0.5),
	Size = UDim2.fromOffset(460, 150),
	Visible = false,
})
local escapeStroke = Instance.new("UIStroke")
escapeStroke.Color = LINE
escapeStroke.Parent = escape
local escapeText = text(escape, {
	Position = UDim2.fromOffset(20, 14),
	Size = UDim2.new(1, -40, 0, 56),
	TextSize = 16,
	TextWrapped = true,
	TextYAlignment = Enum.TextYAlignment.Top,
	Text = "This is taking longer than usual. You can keep waiting, continue now (some things may still be loading), or rejoin the game.",
})
local function button(label: string, x: number): TextButton
	local b = Instance.new("TextButton")
	b.Text = label
	b.FontFace = Font.new(TITILLIUM, Enum.FontWeight.Bold)
	b.TextSize = 16
	b.TextColor3 = Color3.new(1, 1, 1)
	b.BackgroundColor3 = Color3.fromRGB(29, 37, 49)
	b.BorderSizePixel = 0
	b.AnchorPoint = Vector2.new(0, 1)
	b.Position = UDim2.new(0, x, 1, -16)
	b.Size = UDim2.fromOffset(200, 40)
	local stroke = Instance.new("UIStroke")
	stroke.Color = CYAN
	stroke.Transparency = 0.4
	stroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	stroke.Parent = b
	b.Parent = escape
	return b
end
local continueButton = button("CONTINUE ANYWAY", 20)
local rejoinButton = button("REJOIN", 240)

gui.Parent = player:WaitForChild("PlayerGui")

-- ─── Animation ──────────────────────────────────────────────────────────────

local started = os.clock()
local finished = false
local heartbeat = RunService.RenderStepped:Connect(function()
	local t = os.clock() - started
	if not reducedMotion then
		sweep.Position = UDim2.fromScale(((t * 0.6) % 1.4) - 0.3, 0)
		storm.Position = UDim2.fromScale(-0.1 + math.sin(t * 0.05) * 0.02, 0.36)
		for i, line in markLines do
			line.BackgroundTransparency = 0.15 * (1 + math.sin(t * 2 - i * 0.7)) / 2
		end
	end
	beacon.BackgroundTransparency = if (t % 1.6) < 0.5 then 0 else 0.85
end)

-- ─── Steps ──────────────────────────────────────────────────────────────────

local function done(id: string, note: string?)
	local row = rows[id]
	if not row or row.done then
		return
	end
	row.done = true
	row.box.BackgroundColor3 = CYAN
	row.label.TextColor3 = TEXT
	if note then
		row.label.Text = row.label.Text .. "  ·  " .. string.upper(note)
	end
end

local function allDone(): boolean
	for _, row in rows do
		if not row.done then
			return false
		end
	end
	return true
end

-- Tips and legend info, once the shared modules have arrived.
task.spawn(function()
	local shared = ReplicatedStorage:WaitForChild("Shared", 60)
	if not shared then
		return
	end
	local tips = {
		"Slide down slopes to build speed.",
		"Ring damage ignores shields.",
	}
	local brandModule = shared:FindFirstChild("Brand") and shared.Brand:FindFirstChild("Brand")
	if brandModule then
		local ok, brand = pcall(require, brandModule)
		if ok and type(brand) == "table" and type(brand.Tips) == "table" then
			tips = brand.Tips
		end
	end
	local legends = nil
	local legendsModule = shared:FindFirstChild("Abilities") and shared.Abilities:FindFirstChild("Legends")
	if legendsModule then
		local ok, result = pcall(require, legendsModule)
		legends = if ok then result else nil
	end
	local index = math.random(1, #tips)
	while not finished do
		tipLabel.Text = "<b>TIP</b>  " .. tips[index]
		tipLabel.RichText = true
		index = index % #tips + 1
		local legend = legends and legends.get(player:GetAttribute("Legend"))
		if legend then
			legendLabel.Text = string.format(
				'<font color="#8A97A8">YOUR LEGEND</font>\n<font size="30"><b>%s</b></font>\n%s  ·  %s',
				string.upper(legend.displayName),
				string.upper(legend.class),
				legend.tagline
			)
		end
		task.wait(6)
	end
end)

task.spawn(function()
	if not game:IsLoaded() then
		game.Loaded:Wait()
	end
	done("Connect")
	ReplicatedStorage:WaitForChild("Shared", 60)
	done("Data")
end)

task.spawn(function()
	ReplicatedStorage:WaitForChild("DriftlineMatch", 60)
	done("Match")
end)

task.spawn(function()
	Workspace:WaitForChild("DriftlineMenuHangar", 60)
	done("Hangar")
end)

task.spawn(function()
	if not player.Character then
		player.CharacterAdded:Wait()
	end
	done("Character")
end)

task.spawn(function()
	local deadline = os.clock() + ASSET_WAIT
	while os.clock() < deadline do
		local queued = ContentProvider.RequestQueueSize
		if queued <= 0 and game:IsLoaded() then
			done("Assets")
			return
		end
		rows.Assets.label.Text = string.format("DOWNLOADING ASSETS  ·  %d QUEUED", queued)
		task.wait(0.2)
	end
	rows.Assets.label.Text = "DOWNLOADING ASSETS"
	done("Assets", "continuing in the background")
end)

-- ─── Finish ─────────────────────────────────────────────────────────────────

local function finish()
	if finished then
		return
	end
	finished = true
	escape.Visible = false
	player:SetAttribute("DL_LoadingDone", true)
	status.Text = "ENTERING THE HANGAR"
	-- Wait for the menu to be ready behind us, but never long.
	local deadline = os.clock() + 6
	while player:GetAttribute("DL_FrontendReady") ~= true and os.clock() < deadline do
		task.wait(0.1)
	end
	local fade = TweenInfo.new(if reducedMotion then 0.15 else 0.8)
	TweenService:Create(root, fade, { GroupTransparency = 1 }):Play()
	task.wait(fade.Time + 0.05)
	heartbeat:Disconnect()
	gui:Destroy()
end

continueButton.Activated:Connect(finish)
rejoinButton.Activated:Connect(function()
	rejoinButton.Text = "REJOINING..."
	local ok, err = pcall(function()
		TeleportService:Teleport(game.PlaceId, player)
	end)
	if not ok then
		rejoinButton.Text = "REJOIN"
		escapeText.Text = "Rejoin isn't available here ("
			.. tostring(err)
			.. "). Continue, or leave and join again."
	end
end)

while not finished do
	local elapsed = os.clock() - started
	if allDone() then
		finish()
		break
	end
	if elapsed > GIVE_UP_AFTER then
		finish()
		break
	end
	if elapsed > OFFER_ESCAPE_AFTER then
		escape.Visible = true
	end
	local waiting = {}
	for _, step in STEPS do
		if not rows[step.id].done then
			table.insert(waiting, string.lower(step.label))
		end
	end
	status.Text = if #waiting > 0 then "WAITING FOR " .. string.upper(waiting[1]) else ""
	task.wait(0.2)
end
