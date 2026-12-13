--[[
	MatchIntro

	A short title card when a match starts and you're in it: the location, your
	squad (name, legend and class of each member) and the objective. It plays
	over the drop ship view while the doors are still closed, so it never
	delays gameplay: input works the whole time, any key or click dismisses
	it, and it removes itself after a few seconds no matter what.

	With reduced cinematics it shows as a compact banner for two seconds; with
	reduced motion nothing slides, it just fades.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")

local Brand = require(ReplicatedStorage.Shared.Brand.Brand)
local Legends = require(ReplicatedStorage.Shared.Abilities.Legends)
local MatchShared = require(ReplicatedStorage.Shared.Match.MatchShared)
local FrontendSettings = require(script.Parent.FrontendSettings)
local UiKit = require(script.Parent.UiKit)

local C = Brand.Colors
local player = Players.LocalPlayer
local FULL_TIME = 5.5
local SHORT_TIME = 2.2

local MatchIntro = {}

local current: ScreenGui? = nil
local token = 0

local function locationName(): string
	local match = ReplicatedStorage:FindFirstChild(MatchShared.FOLDER_NAME)
	local name = match and match:GetAttribute("MapName")
	if type(name) == "string" and name ~= "" then
		return name
	end
	return "Storm Coast"
end

local function squadmates(): { Player }
	local squadId = player:GetAttribute(MatchShared.PlayerAttributes.SquadId) or 0
	local list = {}
	for _, other in Players:GetPlayers() do
		if squadId ~= 0 and other:GetAttribute(MatchShared.PlayerAttributes.SquadId) == squadId then
			table.insert(list, other)
		end
	end
	table.sort(list, function(a, b)
		return (a:GetAttribute(MatchShared.PlayerAttributes.SquadSlot) or 9)
			< (b:GetAttribute(MatchShared.PlayerAttributes.SquadSlot) or 9)
	end)
	return list
end

function MatchIntro.dismiss()
	token += 1
	if current then
		local gui = current
		current = nil
		local root = gui:FindFirstChild("Root") :: CanvasGroup?
		if root and not FrontendSettings.reducedMotion() then
			UiKit.tween(root, Brand.Motion.Normal, { GroupTransparency = 1 })
			task.delay(0.3, function()
				gui:Destroy()
			end)
		else
			gui:Destroy()
		end
	end
end

function MatchIntro.play()
	MatchIntro.dismiss()
	token += 1
	local myToken = token
	local short = FrontendSettings.reducedCinematics()
	local match = ReplicatedStorage:FindFirstChild(MatchShared.FOLDER_NAME)

	local gui = Instance.new("ScreenGui")
	gui.Name = "DriftlineMatchIntro"
	gui.DisplayOrder = 8
	gui.IgnoreGuiInset = true
	gui.ResetOnSpawn = false
	local root = Instance.new("CanvasGroup")
	root.Name = "Root"
	root.BackgroundTransparency = 1
	root.Size = UDim2.fromScale(1, 1)
	root.GroupTransparency = 1
	root.Parent = gui
	FrontendSettings.bindScale(root)

	-- Lower band across the screen (keeps the centre clear for the ship view).
	local band = Brand.frame(root, "Band", {
		AnchorPoint = Vector2.new(0, 1),
		Position = UDim2.new(0, 0, 0.78, 0),
		Size = UDim2.new(1, 0, 0, if short then 90 else 210),
		BackgroundColor3 = C.Ink,
		BackgroundTransparency = 0.25,
	})
	Brand.frame(band, "Top", { Size = UDim2.new(1, 0, 0, 1), BackgroundColor3 = C.Line })
	Brand.frame(
		band,
		"Accent",
		{ Size = UDim2.fromOffset(120, 3), Position = UDim2.fromOffset(80, -1), BackgroundColor3 = C.Amber }
	)

	local left = Brand.frame(band, "Left", {
		BackgroundTransparency = 1,
		Position = UDim2.fromOffset(80, 18),
		Size = UDim2.new(0.45, -80, 1, -36),
	})
	Brand.text(
		left,
		"Kicker",
		"DROP ZONE",
		Brand.Fonts.Heading,
		15,
		C.Amber,
		{ Size = UDim2.new(1, 0, 0, 20) }
	)
	Brand.text(
		left,
		"Location",
		string.upper(locationName()),
		Brand.Fonts.Display,
		if short then 30 else 44,
		C.White,
		{
			Position = UDim2.fromOffset(0, 22),
			Size = UDim2.new(1, 0, 0, if short then 36 else 54),
		}
	)
	if not short then
		local squads = (match and match:GetAttribute("SquadsAtStart")) or 0
		local objective = if squads > 1
			then string.format("%d squads drop. Be the last one standing. Stay ahead of the ring.", squads)
			else "Reach the ground, stay inside the ring and survive."
		Brand.text(left, "Objective", objective, Brand.Fonts.Body, 18, C.Text, {
			Position = UDim2.fromOffset(0, 84),
			Size = UDim2.new(1, 0, 0, 48),
			TextWrapped = true,
			TextYAlignment = Enum.TextYAlignment.Top,
		})
		Brand.text(left, "Skip", "PRESS ANY KEY TO DISMISS", Brand.Fonts.Heading, 12, C.Muted, {
			Position = UDim2.new(0, 0, 1, -16),
			Size = UDim2.new(1, 0, 0, 14),
		})

		-- Squad lineup on the right: one column per member.
		local right = Brand.frame(band, "Squad", {
			BackgroundTransparency = 1,
			AnchorPoint = Vector2.new(1, 0),
			Position = UDim2.new(1, -80, 0, 24),
			Size = UDim2.new(0.5, -80, 1, -48),
		})
		local layout = Brand.list(right, 18, true)
		layout.HorizontalAlignment = Enum.HorizontalAlignment.Right
		for index, mate in squadmates() do
			local legend = Legends.get(mate:GetAttribute("Legend"))
			local card = Brand.frame(right, mate.Name, {
				BackgroundColor3 = C.Panel,
				BackgroundTransparency = 0.1,
				Size = UDim2.new(0, 220, 1, 0),
				LayoutOrder = index,
			})
			local color = if legend then legend.color else C.Muted
			Brand.frame(
				card,
				"Accent",
				{ Size = UDim2.new(0, 3, 1, 0), BackgroundColor3 = if mate == player then C.Cyan else color }
			)
			if legend then
				Brand.roleMark(card, legend.class, 30, color).Position = UDim2.fromOffset(16, 16)
			end
			Brand.text(
				card,
				"Legend",
				if legend then string.upper(legend.displayName) else "—",
				Brand.Fonts.Title,
				24,
				C.White,
				{
					Position = UDim2.fromOffset(58, 12),
					Size = UDim2.new(1, -66, 0, 28),
				}
			)
			Brand.text(
				card,
				"Class",
				if legend then string.upper(legend.class) else "",
				Brand.Fonts.Heading,
				13,
				color,
				{
					Position = UDim2.fromOffset(58, 40),
					Size = UDim2.new(1, -66, 0, 16),
				}
			)
			Brand.text(
				card,
				"Player",
				mate.DisplayName .. (if mate == player then "  (you)" else ""),
				Brand.Fonts.Body,
				15,
				C.Text,
				{
					Position = UDim2.new(0, 16, 1, -30),
					Size = UDim2.new(1, -24, 0, 20),
					TextTruncate = Enum.TextTruncate.AtEnd,
				}
			)
		end
	end

	gui.Parent = player:WaitForChild("PlayerGui")
	current = gui
	UiKit.music("MatchIntro")
	UiKit.sound("MatchStart")

	if FrontendSettings.reducedMotion() then
		root.GroupTransparency = 0
	else
		band.Position = UDim2.new(0, 0, 0.78, 24)
		UiKit.tween(root, Brand.Motion.Slow, { GroupTransparency = 0 })
		UiKit.tween(band, Brand.Motion.Slow, { Position = UDim2.new(0, 0, 0.78, 0) })
	end

	-- Any key/click dismisses (after a short grace so the drop keypress doesn't eat it instantly).
	local shownAt = os.clock()
	local connection
	connection = UserInputService.InputBegan:Connect(function(input)
		if os.clock() - shownAt < 0.6 then
			return
		end
		local kind = input.UserInputType
		if
			kind == Enum.UserInputType.Keyboard
			or kind == Enum.UserInputType.MouseButton1
			or kind == Enum.UserInputType.Touch
			or kind == Enum.UserInputType.Gamepad1
		then
			connection:Disconnect()
			if token == myToken then
				MatchIntro.dismiss()
			end
		end
	end)
	task.delay(if short then SHORT_TIME else FULL_TIME, function()
		connection:Disconnect()
		if token == myToken then
			MatchIntro.dismiss()
		end
	end)
end

return MatchIntro
