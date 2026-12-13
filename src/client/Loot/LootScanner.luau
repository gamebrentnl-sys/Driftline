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
local HudRects = require(script.Parent.Parent.Ui.HudRects)
local Icon = require(script.Parent.Parent.Ui.Icon)
local Prompt = require(script.Parent.Parent.Ui.Prompt)
local MenuKit = require(script.Parent.Parent.Menu.MenuKit)
local LootClient = require(script.Parent.LootClient)

local KEY = Enum.KeyCode.F
local PAD_KEY = Enum.KeyCode.DPadRight

local Focus = require(ReplicatedStorage.Shared.Range.PickupFocus)
local LootScanner = {}

local KIND_ICONS = {
	Armor = "armor",
	Backpack = "backpack",
	Grenade = "grenade_frag",
	Attachment = "tier_pip",
}

-- Atlas icon for a catalog item (unknown ids fall back to a neutral glyph).
local function iconFor(def: any): string
	if def.Kind == "Weapon" then
		return Icon.weapon(def.Id)
	elseif def.Kind == "Ammo" then
		return "ammo_" .. string.lower(tostring(def.AmmoType or "light"))
	elseif def.Kind == "Heal" then
		return if def.Id == "Patch" then "heal_patch" else "heal_fieldkit"
	elseif def.Kind == "Shield" then
		return if def.Id == "Cell" then "shield_cell" else "shield_battery"
	end
	return KIND_ICONS[def.Kind] or "ability_unknown"
end

function LootScanner.start(player: Player)
	local loot = LootClient.get()
	local gui = HudStyle.screenGui(player, "LootPrompt", UiTheme.Layer.Prompts, true)
	HudStyle.hideDuringPresentation(gui)

	local view = Prompt.new(gui)
	local panel = view.root
	panel.Visible = false
	local shown = false

	local function place()
		local rect = HudRects.get("Prompt")
		if rect then
			view:setBasePosition(UDim2.fromOffset(rect.x + (rect.w - panel.Size.X.Offset) / 2, rect.y))
		end
	end
	HudRects.Changed:Connect(place)

	local function setVisible(visible: boolean)
		if visible == shown then
			return
		end
		shown = visible
		if visible then
			place()
			view:show()
		else
			view:hide()
		end
	end

	local candidate: any = nil
	local heldId = nil
	local holding = false
	local holdStart = 0
	local swapOffer: number? = nil -- floor id the server said needs a hold to swap

	local function blocked(): boolean
		-- while a heal runs, the use bar owns the centre spot
		return loot.inventoryOpen or player:GetAttribute("DL_MenuOpen") == true or loot:using() ~= nil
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
				local practice = player:GetAttribute("DL_InPractice")
				local score = if practice
					then Focus.score(distance, look, LootConfig.Pickup.MaxDistance)
					else distance + (1 - look) * 6
				if score < bestScore then
					best, bestScore = entry, score
				end
			end
		end
		return best
	end

	local function keyLabel(): string
		return if UserInputService.GamepadEnabled and not UserInputService.KeyboardEnabled then "R" else "F"
	end

	local function show()
		if not candidate or not loot:isActive() or blocked() then
			setVisible(false)
			return
		end
		if candidate.kind == "Box" then
			local color = ItemCatalog.rarityColor(candidate.rarity)
			view:set({
				key = keyLabel(),
				action = "OPEN",
				object = string.format(
					"%s's box - %d items",
					tostring(candidate.owner or "Fallen"),
					candidate.count
				),
				icon = "backpack",
				edge = color,
			})
			setVisible(true)
			return
		end
		local def = ItemCatalog.get(candidate.itemId)
		if not def then
			setVisible(false)
			return
		end
		local color = ItemCatalog.rarityColor(def.Rarity)
		local name = def.Name
		if candidate.count > 1 then
			name = string.format("%s x%d", name, candidate.count)
		end
		view:set({
			key = keyLabel(),
			action = if swapOffer == candidate.id then "HOLD TO SWAP" else "PICK UP",
			object = name,
			icon = iconFor(def),
			edge = color,
			rarity = ItemCatalog.Rarities[def.Rarity].Name,
			rarityColor = color,
		})
		setVisible(true)
	end

	-- Choose ten times a second.
	task.spawn(function()
		while true do
			task.wait(0.1)
			if loot:isActive() and not blocked() then
				candidate = choose()
				if not candidate or candidate.id ~= heldId then
					holding = false
				end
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
		if showHold then
			local progress = (os.clock() - holdStart) / LootConfig.Armor.SwapHoldSeconds
			view:setHold(progress)
			if progress >= 1 then
				holding = false
				loot:requestPickup(swapOffer :: number, true)
				swapOffer = nil
			end
		else
			view:setHold(nil)
		end
	end)

	local receipt = HudStyle.text(gui, {
		Name = "Receipt",
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.fromScale(0.5, 0.71),
		Size = UDim2.fromOffset(248, 30),
		BackgroundColor3 = Color3.fromRGB(24, 28, 30),
		BackgroundTransparency = 0.12,
		Visible = false,
	})
	local serial = 0
	loot.feedback:Connect(function(kind, a, count)
		if player:GetAttribute("DL_InPractice") and kind == "Pickup" and ItemCatalog.Items[a] then
			local item = ItemCatalog.Items[a]
			serial += 1
			local sequence = serial
			receipt.TextColor3 = ItemCatalog.rarityColor(item.Rarity)
			receipt.Text = string.format("+%d    %s", count or 1, string.upper(item.Name))
			receipt.Visible = true
			receipt.Position = UDim2.fromScale(0.5, 0.73)
			game:GetService("TweenService")
				:Create(receipt, TweenInfo.new(0.16), { Position = UDim2.fromScale(0.5, 0.70) })
				:Play()
			task.delay(1.25, function()
				if serial == sequence then
					receipt.Visible = false
				end
			end)
		end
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
			heldId = if candidate then candidate.id else nil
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
						beam.Transparency = if near then 0.78 else 1
					end
				end
			end
		end
	end)
end

return LootScanner
