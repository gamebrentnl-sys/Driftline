--[[
	MovementHandoff

	The small interface between the match loop and the movement controller.

	While a player rides the drop ship or skydives, the match code is in charge
	of their character. The server marks the character with the attribute
	"DriftlineMovementSuspended" (it replicates to the client) and clears it
	once they land. The movement controller should check isSuspended() at the
	start of each frame and do nothing while it is true:

		if MovementHandoff.isSuspended(character) then
			return
		end

	Until that check is wired in, the skydive still works: it drives the root with
	a LinearVelocity constraint that overpowers the Humanoid's walk force.

	onChanged() lets the controller reset its state (for example its own velocity)
	at the moment of landing.
]]

local MovementHandoff = {}

MovementHandoff.ATTRIBUTE = "DriftlineMovementSuspended"
MovementHandoff.REASON_ATTRIBUTE = "DriftlineMovementSuspendedBy" -- "Ship" or "Skydive"

function MovementHandoff.isSuspended(character: Instance?): boolean
	return character ~= nil and character:GetAttribute(MovementHandoff.ATTRIBUTE) == true
end

function MovementHandoff.reason(character: Instance?): string?
	if not MovementHandoff.isSuspended(character) then
		return nil
	end
	return (character :: Instance):GetAttribute(MovementHandoff.REASON_ATTRIBUTE) :: string?
end

-- Server only: hand the character to the match code (reason) or back to movement (nil).
function MovementHandoff.set(character: Instance, reason: string?)
	character:SetAttribute(MovementHandoff.ATTRIBUTE, reason ~= nil)
	character:SetAttribute(MovementHandoff.REASON_ATTRIBUTE, reason)
end

-- Calls callback(suspended) whenever the character is handed over or back.
function MovementHandoff.onChanged(character: Instance, callback: (boolean) -> ()): RBXScriptConnection
	return character:GetAttributeChangedSignal(MovementHandoff.ATTRIBUTE):Connect(function()
		callback(MovementHandoff.isSuspended(character))
	end)
end

return MovementHandoff
