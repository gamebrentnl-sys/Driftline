--[[
	PresentationGate

	One flag that says "a presentation screen owns the camera right now" (main
	menu, legend preview, weapon inspect, victory lineup). Gameplay systems that
	draw in front of the camera or react to input check it:

		if PresentationGate.active then
			-- hide the viewmodel, ignore the trigger
		end

	Only the frontend Stage (src/client/Frontend/Stage.luau) sets it. It is a
	plain client-side value: nothing is sent to the server.
]]

local changed = Instance.new("BindableEvent")

local PresentationGate = {
	active = false,
	Changed = changed.Event,
}

function PresentationGate.set(active: boolean)
	if PresentationGate.active == active then
		return
	end
	PresentationGate.active = active
	changed:Fire(active)
end

return PresentationGate
