--[[
	ProgressBar

	The one use bar for heals, revives, being revived and opening things
	(spec 7.9): a verb label and the seconds left above a Track bar.
	Fill colour: Success (heal), Accent (revive), TextPrimary (other).
	cancel() flashes the bar Danger and fades it.

	Usage:
	  local bar = ProgressBar.new(parentGui)   -- parent is a scaled ScreenGui
	  bar:start("HEALING", 5, "heal")           -- label, seconds, kind
	  bar:setProgress(0.4, 3)                    -- optional: drive it by hand
	  bar:finish() / bar:cancel()
]]

local RunService = game:GetService("RunService")

local UiTheme = require(game:GetService("ReplicatedStorage").Shared.Ui.UiTheme)
local Motion = require(script.Parent.Motion)

local ProgressBar = {}
ProgressBar.__index = ProgressBar

ProgressBar.Width = 240
ProgressBar.Height = 6
ProgressBar.YOffset = 160 -- below the screen centre, design px

local FILL = {
	heal = UiTheme.Color.Success,
	revive = UiTheme.Color.Accent,
	other = UiTheme.Color.TextPrimary,
}

function ProgressBar.new(parent: Instance)
	local self = setmetatable({}, ProgressBar)
	local root = Instance.new("Frame")
	root.Name = "UseBar"
	root.BackgroundTransparency = 1
	root.AnchorPoint = Vector2.new(0.5, 0)
	root.Position = UDim2.new(0.5, 0, 0.5, ProgressBar.YOffset - 34)
	root.Size = UDim2.fromOffset(ProgressBar.Width, 40)
	root.Visible = false
	root.Parent = parent
	self.root = root

	local verb = Instance.new("TextLabel")
	verb.Name = "Verb"
	verb.BackgroundTransparency = 1
	verb.Size = UDim2.new(0.6, 0, 0, 24)
	verb.TextXAlignment = Enum.TextXAlignment.Left
	verb.TextColor3 = UiTheme.Color.TextPrimary
	verb.TextStrokeColor3 = UiTheme.Color.Ink
	verb.TextStrokeTransparency = 0.5
	UiTheme.applyType(verb, "Label")
	verb.Parent = root
	self._verb = verb

	local seconds = Instance.new("TextLabel")
	seconds.Name = "Seconds"
	seconds.BackgroundTransparency = 1
	seconds.AnchorPoint = Vector2.new(1, 0)
	seconds.Position = UDim2.fromScale(1, 0)
	seconds.Size = UDim2.new(0.4, 0, 0, 24)
	seconds.TextXAlignment = Enum.TextXAlignment.Right
	seconds.TextColor3 = UiTheme.Color.TextSecondary
	seconds.TextStrokeColor3 = UiTheme.Color.Ink
	seconds.TextStrokeTransparency = 0.5
	UiTheme.applyType(seconds, "NumeralS")
	seconds.Parent = root
	self._seconds = seconds

	local track = Instance.new("Frame")
	track.Name = "Track"
	track.BorderSizePixel = 0
	track.BackgroundColor3 = UiTheme.Color.Track
	track.BackgroundTransparency = 0.35
	track.Position = UDim2.fromOffset(0, 28)
	track.Size = UDim2.new(1, 0, 0, ProgressBar.Height)
	track.Parent = root
	self._track = track

	local fill = Instance.new("Frame")
	fill.Name = "Fill"
	fill.BorderSizePixel = 0
	fill.BackgroundColor3 = FILL.other
	fill.Size = UDim2.fromScale(0, 1)
	fill.Parent = track
	self._fill = fill

	self._token = 0
	self._cancelling = false
	self._connection = nil :: RBXScriptConnection?
	return self
end

function ProgressBar:_stop()
	if self._connection then
		self._connection:Disconnect()
		self._connection = nil
	end
end

function ProgressBar:setProgress(fraction: number, secondsLeft: number?)
	self._fill.Size = UDim2.fromScale(math.clamp(fraction, 0, 1), 1)
	if secondsLeft then
		self._seconds.Text = string.format("%.1f", math.max(secondsLeft, 0))
	end
end

function ProgressBar:start(verb: string, duration: number, kind: string?)
	self:_stop()
	self._token += 1
	self.root.Visible = true
	self._verb.Text = string.upper(verb)
	self._fill.BackgroundColor3 = FILL[kind or "other"] or FILL.other
	self._track.BackgroundColor3 = UiTheme.Color.Track
	self:setProgress(0, duration)
	local started = os.clock()
	self._connection = RunService.RenderStepped:Connect(function()
		local elapsed = os.clock() - started
		self:setProgress(elapsed / math.max(duration, 0.01), duration - elapsed)
		if elapsed >= duration then
			self:_stop()
		end
	end)
end

-- Drive the bar by hand every frame (server-timed uses): shows it and sets verb, colour, fill.
function ProgressBar:set(verb: string, kind: string?, fraction: number, secondsLeft: number?)
	self:_stop()
	if not self.root.Visible or self._cancelling then
		self._token += 1
		self._cancelling = false
		self._fill.BackgroundTransparency = 0
		self.root.Visible = true
	end
	self._verb.Text = string.upper(verb)
	self._fill.BackgroundColor3 = FILL[kind or "other"] or FILL.other
	self:setProgress(fraction, secondsLeft)
end

function ProgressBar:hide()
	if self.root.Visible and not self._cancelling then
		self:finish()
	end
end

function ProgressBar:finish()
	self:_stop()
	self._token += 1
	self._cancelling = false
	self.root.Visible = false
end

function ProgressBar:cancel()
	self:_stop()
	self._token += 1
	local mine = self._token
	self._fill.BackgroundColor3 = UiTheme.Color.Danger
	self._cancelling = true
	task.delay(0.2, function()
		if self._token == mine then
			Motion.tween(self._fill, UiTheme.Motion.Normal, { BackgroundTransparency = 1 })
			task.delay(UiTheme.Motion.Normal.Time, function()
				if self._token == mine then
					self.root.Visible = false
					self._cancelling = false
					self._fill.BackgroundTransparency = 0
				end
			end)
		end
	end)
end

function ProgressBar:destroy()
	self:_stop()
	self.root:Destroy()
end

return ProgressBar
