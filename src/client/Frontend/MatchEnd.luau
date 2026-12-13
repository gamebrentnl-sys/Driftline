--[[
	MatchEnd

	The end-of-match screen. When the match folder switches to Ending:
	  - your squad lines up on the hangar platform (winner pose for champions,
	    heads down otherwise) using the same hero preview as the menu
	  - a result header: CHAMPIONS, or your squad's placement out of the squads
	    that dropped
	  - your own numbers and your squad's totals, read from the StatKills,
	    StatDamage and StatSurvived attributes the server keeps
	    (server/Match/MatchStats.luau). Nothing is made up: if you weren't in
	    the match there is no personal block, and stats the game doesn't track
	    yet (knockdowns, revives, assists, rewards) are not shown at all.
	  - the real countdown back to the lobby, QUEUE AGAIN (Space / A: you are queued for the next
	    match as soon as the lobby opens) and LOBBY (Backspace / B).

	While it shows, the HUD's own end screen hides (DL_FrontendEndScreen).
	It always closes when the state leaves Ending, so a disconnect, a late
	join or a skipped screen can't leave anyone stuck on it.
]]

local ContextActionService = game:GetService("ContextActionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Brand = require(ReplicatedStorage.Shared.Brand.Brand)
local Legends = require(ReplicatedStorage.Shared.Abilities.Legends)
local MatchShared = require(ReplicatedStorage.Shared.Match.MatchShared)
local FrontendSettings = require(script.Parent.FrontendSettings)
local Stage = require(script.Parent.Stage)
local UiKit = require(script.Parent.UiKit)

local C = Brand.Colors
local player = Players.LocalPlayer
local KEY_ACTION = "DriftlineMatchEndKeys"
local A = MatchShared.PlayerAttributes

local MatchEnd = {}

local gui: ScreenGui? = nil
local countdown: TextLabel? = nil
local loop: thread? = nil

local function clockText(seconds: number): string
	seconds = math.max(math.floor(seconds), 0)
	return string.format("%d:%02d", seconds // 60, seconds % 60)
end

local function squadOf(who: Player): { Player }
	local squadId = who:GetAttribute(A.SquadId) or 0
	local list = {}
	if squadId == 0 then
		return list
	end
	for _, other in Players:GetPlayers() do
		if other:GetAttribute(A.SquadId) == squadId then
			table.insert(list, other)
		end
	end
	table.sort(list, function(a, b)
		if a == who then
			return true
		elseif b == who then
			return false
		end
		return (a:GetAttribute(A.SquadSlot) or 9) < (b:GetAttribute(A.SquadSlot) or 9)
	end)
	return list
end

local function hasStats(who: Player): boolean
	return who:GetAttribute("StatKills") ~= nil
end

local function statBlock(
	parent: Instance,
	title: string,
	kills: number,
	damage: number,
	survived: number?,
	order: number
)
	local block = Brand.frame(parent, title, {
		BackgroundColor3 = C.Panel,
		BackgroundTransparency = 0.1,
		Size = UDim2.fromOffset(300, 150),
		LayoutOrder = order,
	})
	Brand.stroke(block, C.Line, 0.2)
	Brand.padding(block, 18, 14)
	local list = Brand.frame(block, "List", { BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1) })
	Brand.list(list, 4)
	Brand.text(
		list,
		"Title",
		string.upper(title),
		Brand.Fonts.Heading,
		14,
		C.Cyan,
		{ LayoutOrder = 0, Size = UDim2.new(1, 0, 0, 22) }
	)
	UiKit.statRow(list, "Eliminations", tostring(kills), 1)
	UiKit.statRow(list, "Damage dealt", tostring(damage), 2)
	if survived then
		UiKit.statRow(list, "Time survived", clockText(survived), 3)
	end
end

function MatchEnd.isOpen(): boolean
	return gui ~= nil
end

function MatchEnd.close()
	if loop then
		pcall(task.cancel, loop)
		loop = nil
	end
	if gui then
		gui:Destroy()
		gui = nil
	end
	countdown = nil
	ContextActionService:UnbindAction(KEY_ACTION)
	player:SetAttribute("DL_FrontendEndScreen", nil)
	if Stage.current == "Lineup" then
		Stage.release()
	end
end

function MatchEnd.open()
	MatchEnd.close()
	local match = ReplicatedStorage:FindFirstChild(MatchShared.FOLDER_NAME)
	if not match then
		return
	end
	player:SetAttribute("DL_FrontendEndScreen", true)

	local placement = player:GetAttribute(A.Placement) or 0
	local squadsAtStart = match:GetAttribute("SquadsAtStart") or 0
	local champions = match:GetAttribute("ChampionNames") or ""
	local inMatch = hasStats(player) and (player:GetAttribute(A.SquadId) or 0) ~= 0
	local won = inMatch and placement == 1
	local squad = if inMatch then squadOf(player) else {}

	-- 3D lineup (skipped with reduced cinematics; the 2D screen still has everything).
	if inMatch and #squad > 0 and not FrontendSettings.reducedCinematics() then
		Stage.show("Lineup", { players = squad, pose = if won then "Victory" else "Defeat" })
	end
	UiKit.music(if won then "Victory" else "Defeat")

	local screen = Instance.new("ScreenGui")
	screen.Name = "DriftlineMatchEnd"
	screen.DisplayOrder = 9
	screen.IgnoreGuiInset = true
	screen.ResetOnSpawn = false
	screen.ScreenInsets = Enum.ScreenInsets.CoreUISafeInsets
	local root = Brand.frame(screen, "Root", { Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1 })
	FrontendSettings.bindScale(root)
	-- Darken the bottom and top so text reads over the lineup.
	for _, spec in { { 0, 0 }, { 1, 1 } } do
		local band = Brand.frame(root, "Shade", {
			AnchorPoint = Vector2.new(0, spec[1]),
			Position = UDim2.fromScale(0, spec[2]),
			Size = UDim2.fromScale(1, 0.36),
			BackgroundColor3 = C.Ink,
			BackgroundTransparency = if Stage.current == "Lineup" then 0.25 else 0.1,
		})
		local gradient = Instance.new("UIGradient")
		gradient.Rotation = if spec[1] == 0 then 90 else -90
		gradient.Transparency = NumberSequence.new(0, 1)
		gradient.Parent = band
	end
	if Stage.current ~= "Lineup" then
		Brand.frame(root, "Backdrop", {
			Size = UDim2.fromScale(1, 1),
			BackgroundColor3 = C.Ink,
			BackgroundTransparency = 0.3,
			ZIndex = 0,
		})
	end

	-- Header.
	local title: string
	local titleColor = C.White
	local kicker: string
	if won then
		title = "CHAMPIONS"
		titleColor = C.Amber
		kicker = "YOUR SQUAD OUTLASTED EVERYONE"
	elseif inMatch and placement > 1 then
		title = string.format("#%d", placement)
		kicker = if squadsAtStart > 0
			then string.format("SQUAD ELIMINATED  ·  PLACED %d OF %d", placement, squadsAtStart)
			else "SQUAD ELIMINATED"
	else
		title = "MATCH COMPLETE"
		kicker = if champions ~= "" then "CHAMPIONS: " .. string.upper(champions) else "NO SQUAD SURVIVED"
	end
	Brand.text(root, "Kicker", kicker, Brand.Fonts.Heading, 18, if won then C.Amber else C.Muted, {
		Position = UDim2.fromOffset(0, 56),
		Size = UDim2.new(1, 0, 0, 24),
		TextXAlignment = Enum.TextXAlignment.Center,
	})
	local titleLabel = Brand.text(root, "Title", title, Brand.Fonts.Display, 72, titleColor, {
		Position = UDim2.fromOffset(0, 84),
		Size = UDim2.new(1, 0, 0, 86),
		TextXAlignment = Enum.TextXAlignment.Center,
	})
	if won and champions ~= "" then
		Brand.text(root, "Names", string.upper(champions), Brand.Fonts.Heading, 18, C.Text, {
			Position = UDim2.fromOffset(0, 172),
			Size = UDim2.new(1, 0, 0, 22),
			TextXAlignment = Enum.TextXAlignment.Center,
		})
	end

	-- Stats along the bottom.
	if inMatch then
		local row = Brand.frame(root, "Stats", {
			BackgroundTransparency = 1,
			AnchorPoint = Vector2.new(0.5, 1),
			Position = UDim2.new(0.5, 0, 1, -120),
			Size = UDim2.fromOffset(960, 150),
		})
		local layout = Brand.list(row, 20, true)
		layout.HorizontalAlignment = Enum.HorizontalAlignment.Center
		local legend = Legends.get(player:GetAttribute("Legend"))
		statBlock(
			row,
			"You" .. (if legend then "  ·  " .. legend.displayName else ""),
			player:GetAttribute("StatKills") or 0,
			player:GetAttribute("StatDamage") or 0,
			player:GetAttribute("StatSurvived") or 0,
			1
		)
		if #squad > 1 then
			local kills, damage = 0, 0
			for _, mate in squad do
				kills += mate:GetAttribute("StatKills") or 0
				damage += mate:GetAttribute("StatDamage") or 0
			end
			statBlock(row, "Squad total", kills, damage, nil, 2)
			-- Squadmates by name.
			for i, mate in squad do
				if mate ~= player then
					local mateLegend = Legends.get(mate:GetAttribute("Legend"))
					statBlock(
						row,
						mate.DisplayName .. (if mateLegend then "  ·  " .. mateLegend.displayName else ""),
						mate:GetAttribute("StatKills") or 0,
						mate:GetAttribute("StatDamage") or 0,
						mate:GetAttribute("StatSurvived") or 0,
						2 + i
					)
				end
			end
		end
	end

	-- Countdown and the two buttons: QUEUE AGAIN (Space / A) and LOBBY (Backspace / B).
	countdown = Brand.text(root, "Countdown", "", Brand.Fonts.Heading, 16, C.Muted, {
		AnchorPoint = Vector2.new(0.5, 1),
		Position = UDim2.new(0.5, 0, 1, -92),
		Size = UDim2.fromOffset(500, 22),
		TextXAlignment = Enum.TextXAlignment.Center,
	})
	local function sendRequeue()
		local remote = match:FindFirstChild(MatchShared.REMOTE_NAME)
		if remote and remote:IsA("RemoteEvent") then
			remote:FireServer(MatchShared.Requests.Requeue)
		end
	end
	local function queueAgain()
		UiKit.sound("Confirm")
		sendRequeue()
		MatchEnd.close()
	end
	local function toLobby()
		UiKit.sound("Back")
		MatchEnd.close()
	end
	if inMatch then
		local again = UiKit.navButton(root, "Queue again", nil, 0, 220)
		again.AnchorPoint = Vector2.new(1, 1)
		again.Position = UDim2.new(0.5, -10, 1, -36)
		again.Activated:Connect(queueAgain)
	end
	local lobbyButton = UiKit.navButton(root, "Lobby", nil, 0, 180)
	lobbyButton.AnchorPoint = Vector2.new(if inMatch then 0 else 0.5, 1)
	lobbyButton.Position = UDim2.new(0.5, if inMatch then 10 else 0, 1, -36)
	lobbyButton.Activated:Connect(toLobby)
	ContextActionService:BindActionAtPriority(KEY_ACTION, function(_, state, input)
		if state == Enum.UserInputState.Begin then
			local again = input.KeyCode == Enum.KeyCode.Space or input.KeyCode == Enum.KeyCode.ButtonA
			if again and inMatch then
				queueAgain()
			elseif not again then
				toLobby()
			end
		end
		return Enum.ContextActionResult.Sink
	end, false, 3300, Enum.KeyCode.Space, Enum.KeyCode.ButtonA, Enum.KeyCode.Backspace, Enum.KeyCode.ButtonB)

	screen.Parent = player:WaitForChild("PlayerGui")
	gui = screen
	if not FrontendSettings.reducedMotion() then
		titleLabel.TextTransparency = 1
		UiKit.tween(titleLabel, Brand.Motion.Slow, { TextTransparency = 0 })
	end

	loop = task.spawn(function()
		while gui == screen do
			local endsAt = match:GetAttribute("StateEndsAt") or 0
			if countdown then
				countdown.Text = "BACK TO THE LOBBY IN " .. clockText(endsAt - Workspace:GetServerTimeNow())
			end
			task.wait(0.25)
		end
	end)
end

return MatchEnd
