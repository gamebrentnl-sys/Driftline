--[[
	Holds

	Server-side bookkeeping for hold-to-use ProximityPrompts (revive, take banner,
	use beacon). Roblox fires PromptButtonHoldBegan, then Triggered once the hold
	completes (or PromptButtonHoldEnded if the player lets go early). A modified
	client can fire Triggered without holding, so the server times the hold itself
	and passes how long it really lasted to the handler.

	Handlers (all optional except triggered):
	  began(player)               a hold started
	  ended(player)               the hold ended (completed or cancelled)
	  triggered(player, heldFor)  the prompt fired; heldFor = seconds since HoldBegan on the
	                              server clock, 0 if no hold was seen
]]

local Holds = {}

export type Handlers = {
	began: ((player: Player) -> ())?,
	ended: ((player: Player) -> ())?,
	triggered: (player: Player, heldFor: number) -> (),
}

local FORGET_DELAY = 0.5 -- Triggered may arrive just before or after HoldEnded

function Holds.bind(prompt: ProximityPrompt, handlers: Handlers)
	local startedAt: { [Player]: number } = {}

	prompt.PromptButtonHoldBegan:Connect(function(player)
		startedAt[player] = os.clock()
		if handlers.began then
			handlers.began(player)
		end
	end)
	prompt.PromptButtonHoldEnded:Connect(function(player)
		if handlers.ended then
			handlers.ended(player)
		end
		local started = startedAt[player]
		task.delay(FORGET_DELAY, function()
			if startedAt[player] == started then
				startedAt[player] = nil
			end
		end)
	end)
	prompt.Triggered:Connect(function(player)
		local started = startedAt[player]
		local heldFor = if started then os.clock() - started else 0
		startedAt[player] = nil
		handlers.triggered(player, heldFor)
	end)
end

return Holds
