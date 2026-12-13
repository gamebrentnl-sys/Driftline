--[[
	PingGesture

	Classifies one ping button: tap, double-tap, or hold (wheel). All times are
	passed in, so tests can drive it without a clock.

	  local g = PingGesture.new({ HoldTime = 0.22, DoubleTapWindow = 0.30 })
	  g:press(t)
	  g:update(t)   -> "OpenWheel" once, when the hold time passes
	  g:release(t)  -> "Tap" | "DoubleTap" | "WheelSelect"

	A tap fires on release at once (it never waits for the double-tap window).
	"DoubleTap" is a second tap that began within DoubleTapWindow of the
	first tap's release. After a DoubleTap, or a wheel, the next tap is a
	fresh first tap.
]]

local PingGesture = {}
PingGesture.__index = PingGesture

export type Config = { HoldTime: number, DoubleTapWindow: number }

function PingGesture.new(config: Config)
	return setmetatable({
		config = config,
		down = false,
		downAt = 0,
		wheelOpen = false,
		secondPress = false,
		lastTapAt = nil :: number?,
	}, PingGesture)
end

-- True if a press at time t would be the second tap of a double-tap.
function PingGesture.isSecondTap(self: any, t: number): boolean
	return self.lastTapAt ~= nil and t - self.lastTapAt <= self.config.DoubleTapWindow
end

function PingGesture.press(self: any, t: number)
	if self.down then
		return
	end
	self.down = true
	self.downAt = t
	self.wheelOpen = false
	self.secondPress = self:isSecondTap(t)
end

function PingGesture.update(self: any, t: number): string?
	if self.down and not self.wheelOpen and t - self.downAt >= self.config.HoldTime then
		self.wheelOpen = true
		return "OpenWheel"
	end
	return nil
end

function PingGesture.release(self: any, t: number): string?
	if not self.down then
		return nil
	end
	self.down = false
	if self.wheelOpen then
		self.wheelOpen = false
		self.lastTapAt = nil
		return "WheelSelect"
	end
	if self.secondPress then
		self.secondPress = false
		self.lastTapAt = nil
		return "DoubleTap"
	end
	self.lastTapAt = t
	return "Tap"
end

function PingGesture.isHeld(self: any): boolean
	return self.down
end

function PingGesture.reset(self: any)
	self.down = false
	self.wheelOpen = false
	self.secondPress = false
	self.lastTapAt = nil
end

return PingGesture
