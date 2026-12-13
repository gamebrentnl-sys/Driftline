--[[
	CoreUi

	Switches off the Roblox core GUI that collides with Driftline's own
	interface: the player list (Tab is our inventory), default health bar,
	backpack, emotes menu, self view, the floating capture buttons and the
	avatar switcher. Chat stays.

	SetCoreGuiEnabled errors until the core scripts have registered, so it is
	retried (max 10 tries over about 5 seconds), as Roblox requires.
	Spec: docs/specs/hud-interface.md section 5.5.
]]

local StarterGui = game:GetService("StarterGui")

local CoreUi = {}

CoreUi.Disabled =
	{ "PlayerList", "Health", "Backpack", "EmotesMenu", "SelfView", "Captures", "AvatarSwitcher" }
CoreUi.MaxTries = 10
CoreUi.RetryDelay = 0.5

-- Tries to switch every type off; returns the names that are still on.
function CoreUi.apply(): { string }
	local pending = {}
	for _, name in CoreUi.Disabled do
		local enumItem = (Enum.CoreGuiType :: any)[name]
		if enumItem == nil then
			continue -- this engine version has no such type
		end
		local ok = pcall(function()
			StarterGui:SetCoreGuiEnabled(enumItem, false)
		end)
		if not ok then
			table.insert(pending, name)
		end
	end
	return pending
end

local started = false

function CoreUi.start()
	if started then
		return
	end
	started = true
	task.spawn(function()
		for _ = 1, CoreUi.MaxTries do
			local pending = CoreUi.apply()
			-- Some types fail only until the core scripts load; once everything
			-- applied cleanly we are done.
			if #pending == 0 then
				return
			end
			task.wait(CoreUi.RetryDelay)
		end
	end)
end

return CoreUi
