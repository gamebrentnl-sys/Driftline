--[[
	LootScanner

	Picks the floor item to offer, draws the prompt and sends the pickup.

	  Key        F (keyboard), D-pad right (gamepad)
	  Tap        pick up the highlighted item
	  Hold 0.4 s swap armor or a backpack for an equal or worse one (offered when the
	             server answers "better armor equipped")

	Candidates come from the server's LootNear list (nearest 30 items within 40 studs); the
	scanner prefers items close to the middle of the screen. The server still checks the
	distance, so this is only about what to show.

	Also fades the Epic/Legendary light beams with distance (LootConfig.Beams.Distance).
]]

local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")

local ItemCatalog = require(ReplicatedStorage.Shared.Loot.ItemCatalog)
local LootConfig = require(ReplicatedStorage.Shared.Loot.LootConfig)
local HudStyle = require(script.Parent.Parent.Hud.HudStyle)
local UiTheme = require(game:GetService("ReplicatedStorage").Shared.Ui.UiTheme)
local MenuKit = require(script.Parent.Parent.Menu.MenuKit)
local LootClient = require(script.Parent.LootClient)

local COLORS = HudStyle.Colors
local KEY = Enum.KeyCode.F
local PAD_KEY = Enum.KeyCode.DPadRight

local LootScanner = {}

function LootScanner.start(player: Player)
	local loot = LootClient.get()
	local gui = HudStyle.screenGui(player, "LootPrompt", UiTheme.Layer.Prompts, true)
	HudStyle.hideDuringPresentation(gui)

	local panel = HudStyle.panel(gui, {
		Name = "Prompt",
		AnchorPoint = Vector2.new(0, 0.5),
		Position = UDim2.new(0.5, 70, 0.5, 40),
		Size = UDim2.fromOffset(250, 52),
		Visible = false,
	})
	local stripe = HudStyle.frame(panel, { Size = UDim2.new(0, 4, 1, 0), BackgroundColor3 = COLORS.Text })
	local chip = HudStyle.frame(panel, {
		Position = UDim2.fromOffset(14, 12),
		Size = UDim2.fromOffset(28, 28),
		BackgroundColor3 = COLORS.PanelLight,
	})
	local chipText = HudStyle.text(chip, { Size = UDim2.fromScale(1, 1), TextSize = 18, Text = "F" })
	local nameText = HudStyle.text(panel, {
		Position = UDim2.fromOffset(54, 6),
		Size = UDim2.new(1, -62, 0, 22),
		TextSize = 18,
		TextXAlignment = Enum.TextXAlignment.Left,
		Text = "",
	})
	local subText = HudStyle.text(panel, {
		Position = UDim2.fromOffset(54, 28),
		Size = UDim2.new(1, -62, 0, 18),
		TextSize = 14,
		FontFace = HudStyle.font(Enum.FontWeight.SemiBold),
		TextColor3 = COLORS.TextDim,
		TextXAlignment = Enum.TextXAlignment.Left,
		Text = "",
	})
	local holdBack = HudStyle.frame(panel, {
		AnchorPoint = Vector2.new(0, 1),
		Position = UDim2.fromScale(0, 1),
		Size = UDim2.new(1, 0, 0, 3),
		BackgroundColor3 = COLORS.Empty,
		Visible = false,
	})
	local holdFill =
		HudStyle.frame(holdBack, { Size = UDim2.fromScale(0, 1), BackgroundColor3 = COLORS.Amber })

	local candidate: any = nil
	local holding = false
	local holdStart = 0
	local swapOffer: number? = nil -- floor id the server said needs a hold to swap

	local function blocked(): boolean
		return loot.inventoryOpen or player:GetAttribute("DL_MenuOpen") == true
	end

	local function choose(): any
		local character = player.Character
		local root = character and character:FindFirstChild("HumanoidRootPart")
		local camera = Workspace.CurrentCamera
		if not root or not root:IsA("BasePart") or not camera then
			return nil
		end
		local best, bestScore = nil, math.huge
		for _, entry in loot:near() do
			local offset = entry.pos - root.Position
			local distance = offset.Magnitude
			if distance <= LootConfig.Pickup.ScanDistance then
				local look = (entry.pos - camera.CFrame.Position).Unit:Dot(camera.CFrame.LookVector)
				-- near beats far; items you look at beat items behind you
				local score = distance + (1 - look) * 6
				if score < bestScore then
					best, bestScore = entry, score
				end
			end
		end
		return best
	end

	local function show()
		if not candidate or not loot:isActive() or blocked() then
			panel.Visible = false
			return
		end
		if candidate.kind == "Box" then
			panel.Visible = true
			stripe.BackgroundColor3 = ItemCatalog.rarityColor(candidate.rarity)
			nameText.Text = string.upper(tostring(candidate.owner or "Fallen")) .. "'S BOX"
			nameText.TextColor3 = ItemCatalog.rarityColor(candidate.rarity)
			subText.Text = string.format("%d ITEMS  -  OPEN", candidate.count)
			return
		end
		local def = ItemCatalog.get(candidate.itemId)
		if not def then
			panel.Visible = false
			return
		end
		panel.Visible = true
		stripe.BackgroundColor3 = ItemCatalog.rarityColor(def.Rarity)
		nameText.Text = string.upper(def.Name)
		nameText.TextColor3 = ItemCatalog.rarityColor(def.Rarity)
		local rarityName = ItemCatalog.Rarities[def.Rarity].Name
		local sub = rarityName
		if candidate.count > 1 then
			sub = string.format("%s  x%d", rarityName, candidate.count)
		end
		if swapOffer == candidate.id then
			sub = "HOLD TO SWAP"
		end
		subText.Text = sub
		chipText.Text = if UserInputService.GamepadEnabled and not UserInputService.KeyboardEnabled
			then "R"
			else "F"
	end

	-- Choose ten times a second.
	task.spawn(function()
		while true do
			task.wait(0.1)
			if loot:isActive() and not blocked() then
				candidate = choose()
				if candidate == nil or (swapOffer and swapOffer ~= candidate.id) then
					swapOffer = nil
				end
			else
				candidate = nil
				swapOffer = nil
			end
			show()
		end
	end)

	-- Hold-to-swap progress.
	RunService.RenderStepped:Connect(function()
		local showHold = holding and swapOffer ~= nil and candidate ~= nil and candidate.id == swapOffer
		holdBack.Visible = showHold
		if showHold then
			local progress = (os.clock() - holdStart) / LootConfig.Armor.SwapHoldSeconds
			holdFill.Size = UDim2.fromScale(math.clamp(progress, 0, 1), 1)
			if progress >= 1 then
				holding = false
				loot:requestPickup(swapOffer :: number, true)
				swapOffer = nil
			end
		end
	end)

	loot.feedback:Connect(function(kind, a)
		if
			kind == "Rejected"
			and (a == "BetterArmorEquipped" or a == "BetterBackpackEquipped")
			and candidate
		then
			swapOffer = candidate.id
			show()
		elseif kind == "Pickup" then
			swapOffer = nil
			MenuKit.sound("Confirm")
		elseif kind == "Rejected" then
			MenuKit.sound("Back")
		end
	end)

	UserInputService.InputBegan:Connect(function(input, processed)
		if processed or blocked() or not loot:isActive() then
			return
		end
		if input.KeyCode == KEY or input.KeyCode == PAD_KEY then
			holding = true
			holdStart = os.clock()
			if candidate and candidate.kind == "Box" then
				loot:openBox(candidate.id)
			elseif candidate and swapOffer ~= candidate.id then
				loot:requestPickup(candidate.id, false)
			end
		end
	end)
	UserInputService.InputEnded:Connect(function(input)
		if input.KeyCode == KEY or input.KeyCode == PAD_KEY then
			holding = false
		end
	end)

	-- Beams only show within Beams.Distance.
	task.spawn(function()
		while true do
			task.wait(0.25)
			local camera = Workspace.CurrentCamera
			if camera then
				local origin = camera.CFrame.Position
				for _, beam in CollectionService:GetTagged("DriftlineLootBeam") do
					if beam:IsA("BasePart") then
						local near = (beam.Position - origin).Magnitude <= LootConfig.Beams.Distance
						beam.Transparency = if near then 0.55 else 1
					end
				end
			end
		end
	end)
end

return LootScanner
